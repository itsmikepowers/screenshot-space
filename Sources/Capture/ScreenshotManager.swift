import Foundation
import AppKit
import os.log

/// A region anchored to a specific display. Normalized coordinates survive
/// changes in resolution, scaling, display order, and the primary display.
struct SavedCaptureRegion: Codable, Equatable {
    let displayID: UInt32
    let x: Double
    let y: Double
    let width: Double
    let height: Double

    init?(globalRect: CGRect) {
        guard globalRect.width >= 2, globalRect.height >= 2 else { return nil }
        let displays = NSScreen.screens.compactMap { screen -> (UInt32, CGRect)? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return nil
            }
            let id = number.uint32Value
            return (id, CGDisplayBounds(id))
        }
        guard let target = displays.max(by: {
            $0.1.intersection(globalRect).area < $1.1.intersection(globalRect).area
        }) else { return nil }
        let overlap = globalRect.intersection(target.1)
        guard !overlap.isNull, overlap.width >= 2, overlap.height >= 2 else { return nil }
        displayID = target.0
        x = (globalRect.minX - target.1.minX) / target.1.width
        y = (globalRect.minY - target.1.minY) / target.1.height
        width = globalRect.width / target.1.width
        height = globalRect.height / target.1.height
    }

    func resolvedRect() -> CGRect? {
        guard CGDisplayIsOnline(displayID) != 0 else { return nil }
        let bounds = CGDisplayBounds(displayID)
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let rect = CGRect(
            x: bounds.minX + x * bounds.width,
            y: bounds.minY + y * bounds.height,
            width: width * bounds.width,
            height: height * bounds.height
        )
        guard rect.width >= 2, rect.height >= 2 else { return nil }
        let intersectsAnOnlineDisplay = NSScreen.screens.contains { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayBounds(number.uint32Value).intersection(rect).area >= 4
        }
        return intersectsAnOnlineDisplay ? rect : nil
    }
}

private extension CGRect {
    var area: CGFloat { isNull ? 0 : max(width, 0) * max(height, 0) }
}

/// Triggers native macOS screenshot shortcuts via CGEvent (no Screen Recording needed).
/// Screenshots go to the clipboard via the system shortcut, then we also save a copy
/// to the local screenshots folder.
enum ScreenshotManager {
    
    private static let logger = Logger(subsystem: "com.screenshotspace", category: "ScreenshotManager")
    
    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd 'at' h.mm.ss a"
        return formatter
    }()
    
    private static var isCaptureInProgress = false
    private static var isRegionCaptureInProgress = false
    private static let captureQueue = DispatchQueue(label: "com.screenshotspace.capture")

    /// Default screenshot directory path.
    static let defaultDirectoryPath: String = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Pictures")
            .appendingPathComponent("ScreenshotSpace")
            .path
    }()

    /// Directory where screenshots are stored.
    static var saveDirectory: URL = {
        let path = UserDefaults.standard.string(forKey: "screenshotDirectory") ?? defaultDirectoryPath
        let dir = URL(fileURLWithPath: path)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Update the save directory at runtime and ensure it exists.
    static func updateSaveDirectory(to path: String) {
        let url = URL(fileURLWithPath: path)
        do {
            try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        } catch {
            logger.error("Failed to create screenshot directory: \(error.localizedDescription)")
        }
        saveDirectory = url
    }

    // Key codes for the number keys
    private static let kVK_ANSI_3: CGKeyCode = 0x14
    private static let kVK_ANSI_4: CGKeyCode = 0x15

    // MARK: - Public API

    /// Full-screen screenshot to clipboard (Cmd+Shift+Ctrl+3), then save to folder.
    static func captureFullScreen() {
        var shouldProceed = false
        captureQueue.sync {
            // Don't block if only region capture is in progress (it uses different mechanism)
            guard !isCaptureInProgress else {
                logger.debug("Capture already in progress, ignoring full screen request")
                return
            }
            isCaptureInProgress = true
            shouldProceed = true
        }
        
        guard shouldProceed else { return }
        
        logger.info("Starting full screen capture")
        let previousChangeCount = NSPasteboard.general.changeCount

        DispatchQueue.global(qos: .userInteractive).async {
            postKeyStroke(keyCode: kVK_ANSI_3, flags: [.maskCommand, .maskShift, .maskControl])
        }

        pollAndSave(
            previousChangeCount: previousChangeCount,
            attempt: 0,
            maxAttempts: 30,
            interval: 0.1,
            onComplete: { 
                captureQueue.sync { isCaptureInProgress = false }
                logger.debug("Full screen capture complete")
            }
        )
    }

    /// Interactive drag-to-select to clipboard (Cmd+Shift+Ctrl+4), then save to folder.
    static func captureSelection() {
        captureQueue.sync {
            guard !isCaptureInProgress else {
                logger.debug("Capture already in progress, ignoring request")
                return
            }
            isCaptureInProgress = true
        }
        
        let previousChangeCount = NSPasteboard.general.changeCount

        DispatchQueue.global(qos: .userInteractive).async {
            postKeyStroke(keyCode: kVK_ANSI_4, flags: [.maskCommand, .maskShift, .maskControl])
        }

        pollAndSave(
            previousChangeCount: previousChangeCount,
            attempt: 0,
            maxAttempts: 60,
            interval: 0.5,
            onComplete: { captureQueue.sync { isCaptureInProgress = false } }
        )
    }

    /// Capture a specific screen region via CGWindowListCreateImage. Returns PNG data.
    /// Requires Screen Recording permission.
    static func captureRegion(_ rect: CGRect) -> Data? {
        guard let cgImage = CGWindowListCreateImage(
            rect,
            .optionOnScreenOnly,
            kCGNullWindowID,
            .bestResolution
        ) else {
            logger.warning("CGWindowListCreateImage returned nil")
            return nil
        }
        let rep = NSBitmapImageRep(cgImage: cgImage)
        return rep.representation(using: .png, properties: [:])
    }

    /// Capture a specific region directly in global Core Graphics coordinates.
    /// Direct capture avoids incorrect main-screen scale assumptions on mixed-DPI
    /// and multi-monitor setups.
    static func captureAndSaveRegion(_ rect: CGRect) {
        var shouldProceed = false
        captureQueue.sync {
            // Region capture uses its own flag - doesn't block other captures
            guard !isRegionCaptureInProgress else {
                logger.debug("Region capture already in progress, ignoring")
                return
            }
            isRegionCaptureInProgress = true
            shouldProceed = true
        }
        
        guard shouldProceed else { return }
        
        logger.info("Starting region capture")
        
        DispatchQueue.global(qos: .userInteractive).async {
            defer {
                captureQueue.sync {
                    isRegionCaptureInProgress = false
                }
                logger.debug("Region capture complete")
            }
            
            do {
                guard let pngData = captureRegion(rect) else {
                    logger.warning("Failed to capture saved region; verify Screen Recording permission")
                    return
                }
                
                // Save to file
                let fileURL = generateUniqueFileURL()
                try pngData.write(to: fileURL, options: .atomic)
                logger.info("Region screenshot saved: \(fileURL.lastPathComponent)")
                
                // Play screenshot sound
                if let soundURL = URL(string: "/System/Library/Components/CoreAudio.component/Contents/SharedSupport/SystemSounds/system/Screen Capture.aif") {
                    NSSound(contentsOf: soundURL, byReference: true)?.play()
                }
                
                // Copy cropped image to clipboard
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.setData(pngData, forType: .png)
                
                // The lightweight capture path never creates the gallery or OCR
                // engine. An open interface observes this notification instead.
                DispatchQueue.main.async {
                    NotificationCenter.default.post(
                        name: .screenshotFileCreated,
                        object: nil,
                        userInfo: ["url": fileURL]
                    )
                }
            } catch {
                logger.error("Failed region capture: \(error.localizedDescription)")
            }
        }
    }

    /// Check whether a CG-coordinate rect is visible on any connected screen.
    static func isRegionOnScreen(_ rect: CGRect) -> Bool {
        NSScreen.screens.contains { screen in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
                return false
            }
            return CGDisplayBounds(number.uint32Value).intersection(rect).area >= 4
        }
    }

    /// Open the screenshot folder in Finder.
    static func revealInFinder() {
        NSWorkspace.shared.open(saveDirectory)
    }

    // MARK: - Key Event Posting

    private static func postKeyStroke(keyCode: CGKeyCode, flags: CGEventFlags) {
        guard let source = CGEventSource(stateID: .privateState) else {
            logger.error("Failed to create CGEventSource")
            return
        }

        guard let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) else {
            logger.error("Failed to create keyDown event")
            return
        }
        keyDown.flags = flags
        keyDown.post(tap: .cghidEventTap)

        usleep(10_000)

        guard let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            logger.error("Failed to create keyUp event")
            return
        }
        keyUp.flags = flags
        keyUp.post(tap: .cghidEventTap)
    }

    // MARK: - Clipboard Monitoring & File Saving

    private static func pollAndSave(
        previousChangeCount: Int,
        attempt: Int,
        maxAttempts: Int,
        interval: TimeInterval,
        onComplete: @escaping () -> Void
    ) {
        guard attempt < maxAttempts else {
            logger.debug("Polling timed out after \(maxAttempts) attempts")
            onComplete()
            return
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + interval) {
            if NSPasteboard.general.changeCount != previousChangeCount {
                saveClipboardImage(previousChangeCount: previousChangeCount)
                onComplete()
            } else {
                pollAndSave(
                    previousChangeCount: previousChangeCount,
                    attempt: attempt + 1,
                    maxAttempts: maxAttempts,
                    interval: interval,
                    onComplete: onComplete
                )
            }
        }
    }

    private static func saveClipboardImage(previousChangeCount: Int) {
        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != previousChangeCount else { return }

        var pngData: Data?

        if let data = pasteboard.data(forType: .png) {
            pngData = data
        } else if let data = pasteboard.data(forType: .tiff) {
            autoreleasepool {
                if let rep = NSBitmapImageRep(data: data),
                   let converted = rep.representation(using: .png, properties: [:]) {
                    pngData = converted
                }
            }
        }

        guard let data = pngData else {
            logger.warning("No image data found in clipboard")
            return
        }

        let fileURL = generateUniqueFileURL()
        
        do {
            try data.write(to: fileURL, options: .atomic)
            logger.info("Screenshot saved: \(fileURL.lastPathComponent)")
            
            NotificationCenter.default.post(
                name: .screenshotFileCreated,
                object: nil,
                userInfo: ["url": fileURL]
            )
        } catch {
            logger.error("Failed to save screenshot: \(error.localizedDescription)")
        }
    }

    private static func generateUniqueFileURL() -> URL {
        let timestamp = dateFormatter.string(from: Date())
        let baseFilename = "Screenshot \(timestamp)"
        var fileURL = saveDirectory.appendingPathComponent("\(baseFilename).png")
        
        var counter = 1
        let fm = FileManager.default
        while fm.fileExists(atPath: fileURL.path) {
            fileURL = saveDirectory.appendingPathComponent("\(baseFilename) (\(counter)).png")
            counter += 1
            if counter > 100 {
                logger.error("Too many filename collisions")
                break
            }
        }
        
        return fileURL
    }
}
