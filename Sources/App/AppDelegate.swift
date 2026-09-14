import Cocoa
import SwiftUI
import Combine
import os.log

class AppDelegate: NSObject, NSApplicationDelegate {
    
    private static let logger = Logger(subsystem: "com.screenshotspace", category: "AppDelegate")

    // MARK: - Properties

    private var statusItem: NSStatusItem?
    let appState = AppState()
    private var eventMonitor: EventMonitor?
    private var mainWindow: NSWindow?
    private weak var titlebarLabel: NSTextField?
    private var isMainContentLoaded = false
    private var cancellables = Set<AnyCancellable>()
    private var retryMonitoringWorkItem: DispatchWorkItem?
    private var monitoringRetryCount = 0
    private let shortRetryLimit = 3
    private let recoveryRetryDelay: TimeInterval = 15.0
    private var healthCheckTimer: Timer?
    /// Handles ⌘Q / ⌃Q for any key window (all tabs, sheets, auxiliary windows) while the app is active.
    private var globalQuitKeyMonitor: Any?
    
    private let menuDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    // MARK: - App Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        Self.logger.info("App launched")
        
        setupMainWindow()
        setupGlobalQuitShortcut()

        if appState.showInMenuBar {
            setupStatusItem()
        }

        applyDockVisibility(appState.showInDock)
        observeStateChanges()
        _ = appState.refreshSystemAccess()
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWakeFromSleep),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
        
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleScreensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }
    
    func applicationWillTerminate(_ notification: Notification) {
        Self.logger.info("App terminating")
        ScreenshotStore.shared.setInterfaceActive(false)
        if let monitor = globalQuitKeyMonitor {
            NSEvent.removeMonitor(monitor)
            globalQuitKeyMonitor = nil
        }
        stopHealthCheck()
        stopMonitoring()
        retryMonitoringWorkItem?.cancel()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showMainWindow()
        return true
    }
    
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        return false
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
        true
    }
    
    // MARK: - System Event Handlers
    
    @objc private func handleWakeFromSleep() {
        Self.logger.debug("System woke from sleep")
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            _ = self?.appState.refreshSystemAccess()
        }
    }
    
    @objc private func handleScreensChanged() {
        Self.logger.debug("Screen parameters changed")
        if appState.savedCaptureRegion != nil && appState.lastCapturedRegion == nil {
            Self.logger.info("Saved capture display is temporarily unavailable; preserving region")
        }
    }

    // MARK: - Main Window

    private func setupMainWindow() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 850, height: 560),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.title = "Screenshot Space"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        // Only the titlebar should move the window. Enabling background dragging
        // steals file-drag gestures from screenshot cards in the gallery.
        window.isMovableByWindowBackground = false
        window.toolbarStyle = .unified
        
        // Create an empty toolbar to prevent the sidebar toggle from appearing
        let toolbar = NSToolbar(identifier: "MainToolbar")
        toolbar.displayMode = .iconOnly
        toolbar.showsBaselineSeparator = false
        window.toolbar = toolbar
        
        // Hide the toolbar completely - this removes the sidebar toggle button
        window.toolbar?.isVisible = false
        
        window.delegate = self
        window.center()
        window.isRestorable = false
        window.isReleasedWhenClosed = false
        window.setFrameAutosaveName("MainWindow")
        installSplitTitle(in: window)
        mainWindow = window
        installMainContent(in: window)
        window.makeKeyAndOrderFront(nil)
    }

    private func installMainContent(in window: NSWindow) {
        guard !isMainContentLoaded else { return }
        let view = MainWindowView().environmentObject(appState)
        window.contentView = NSHostingView(rootView: view)
        isMainContentLoaded = true
        ScreenshotStore.shared.setInterfaceActive(true)
    }

    private func unloadMainContent() {
        ScreenshotStore.shared.setInterfaceActive(false)
        ThumbnailCache.shared.removeAll()
        mainWindow?.contentView = NSView()
        isMainContentLoaded = false
    }

    /// Keep the native traffic-light controls over the sidebar while placing
    /// the window title over the beginning of the detail pane.
    private func installSplitTitle(in window: NSWindow) {
        guard let titlebarView = window.standardWindowButton(.closeButton)?.superview,
              let closeButton = window.standardWindowButton(.closeButton) else { return }

        let label = NSTextField(labelWithString: "Screenshot Space")
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textColor = .labelColor
        label.lineBreakMode = .byTruncatingTail
        label.translatesAutoresizingMaskIntoConstraints = false
        label.setContentHuggingPriority(.defaultHigh, for: .horizontal)
        titlebarView.addSubview(label)

        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: titlebarView.leadingAnchor, constant: 180),
            label.centerYAnchor.constraint(equalTo: closeButton.centerYAnchor),
            label.trailingAnchor.constraint(lessThanOrEqualTo: titlebarView.trailingAnchor, constant: -16)
        ])
        titlebarLabel = label
    }

    private func setupGlobalQuitShortcut() {
        globalQuitKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let modifiers = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
            let isQuitCombo =
                (modifiers == .command || modifiers == .control)
                && event.charactersIgnoringModifiers == "q"
            guard isQuitCombo, NSApp.isActive else { return event }
            NSApp.terminate(nil)
            return nil
        }
    }

    @objc func showMainWindow() {
        guard let mainWindow else { return }
        installMainContent(in: mainWindow)
        mainWindow.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    // MARK: - Status Bar

    /// Tag used to identify dynamic screenshot menu items so we can remove them on refresh.
    private let recentScreenshotTag = 999

    private func setupStatusItem() {
        guard statusItem == nil else { return }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem?.button {
            button.image = NSImage(
                systemSymbolName: "camera.viewfinder",
                accessibilityDescription: "Screenshot Space"
            )
        }

        let menu = NSMenu()
        menu.delegate = self

        // Static items — recent screenshots are inserted above these dynamically
        let showItem = NSMenuItem(
            title: "Show Screenshot Space",
            action: #selector(showMainWindow),
            keyEquivalent: ""
        )
        showItem.target = self
        menu.addItem(showItem)

        menu.addItem(NSMenuItem.separator())

        let folderItem = NSMenuItem(
            title: "Open Screenshots Folder",
            action: #selector(openScreenshotsFolder),
            keyEquivalent: ""
        )
        folderItem.target = self
        menu.addItem(folderItem)

        menu.addItem(NSMenuItem.separator())

        let quitItem = NSMenuItem(
            title: "Quit Screenshot Space",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
    }

    // MARK: - Recent Screenshots in Menu

    private func refreshRecentScreenshots(in menu: NSMenu) {
        // Remove old screenshot items
        menu.items.filter { $0.tag == recentScreenshotTag }.forEach { menu.removeItem($0) }

        let recent = loadRecentScreenshots(count: 5)
        guard !recent.isEmpty else { return }

        // Insert at the very top: screenshots then a separator
        var insertIndex = 0

        // Header
        let header = NSMenuItem()
        header.tag = recentScreenshotTag
        header.attributedTitle = NSAttributedString(
            string: "Recent Screenshots",
            attributes: [
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold),
                .foregroundColor: NSColor.secondaryLabelColor
            ]
        )
        header.isEnabled = false
        menu.insertItem(header, at: insertIndex)
        insertIndex += 1

        for (url, thumbnail, name, dateString) in recent {
            let item = NSMenuItem(
                title: name,
                action: #selector(menuScreenshotClicked(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.tag = recentScreenshotTag
            item.representedObject = url

            // Thumbnail scaled to menu size
            let scaledThumb = resizeImage(thumbnail, to: NSSize(width: 32, height: 32))
            item.image = scaledThumb

            // Styled title: name on top, date below
            let titlePara = NSMutableParagraphStyle()
            titlePara.lineBreakMode = .byTruncatingMiddle

            let attributed = NSMutableAttributedString()
            attributed.append(NSAttributedString(
                string: name + "\n",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 12, weight: .medium),
                    .paragraphStyle: titlePara
                ]
            ))
            attributed.append(NSAttributedString(
                string: dateString,
                attributes: [
                    .font: NSFont.systemFont(ofSize: 10),
                    .foregroundColor: NSColor.secondaryLabelColor
                ]
            ))
            item.attributedTitle = attributed

            menu.insertItem(item, at: insertIndex)
            insertIndex += 1
        }

        let sep = NSMenuItem.separator()
        sep.tag = recentScreenshotTag
        menu.insertItem(sep, at: insertIndex)
    }

    @objc private func menuScreenshotClicked(_ sender: NSMenuItem) {
        guard let url = sender.representedObject as? URL else { return }
        guard let image = NSImage(contentsOf: url) else { return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects([image])
    }

    private func loadRecentScreenshots(count: Int) -> [(URL, NSImage, String, String)] {
        let dir = ScreenshotManager.saveDirectory
        let fm = FileManager.default

        guard let files = try? fm.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.creationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }

        return files
            .filter { $0.pathExtension.lowercased() == "png" }
            .compactMap { url -> (URL, Date)? in
                guard let values = try? url.resourceValues(forKeys: [.creationDateKey]),
                      let date = values.creationDate else { return nil }
                return (url, date)
            }
            .sorted { $0.1 > $1.1 }
            .prefix(count)
            .compactMap { [weak self] (url, date) -> (URL, NSImage, String, String)? in
                guard let self = self,
                      let thumb = self.loadMenuThumbnail(from: url) else { return nil }
                let name = url.deletingPathExtension().lastPathComponent
                let dateStr = self.menuDateFormatter.string(from: date)
                return (url, thumb, name, dateStr)
            }
    }

    private func loadMenuThumbnail(from url: URL, maxSize: CGFloat = 72) -> NSImage? {
        let options: [CFString: Any] = [
            kCGImageSourceThumbnailMaxPixelSize: maxSize,
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCache: false
        ]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, options as CFDictionary),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) else {
            return nil
        }
        return NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
    }

    private func resizeImage(_ image: NSImage, to targetSize: NSSize) -> NSImage {
        let newImage = NSImage(size: targetSize)
        newImage.lockFocus()
        NSGraphicsContext.current?.imageInterpolation = .high
        image.draw(
            in: NSRect(origin: .zero, size: targetSize),
            from: NSRect(origin: .zero, size: image.size),
            operation: .copy,
            fraction: 1.0
        )
        newImage.unlockFocus()
        return newImage
    }

    // MARK: - State Observation

    private func observeStateChanges() {
        appState.$fullScreenMode
            .dropFirst()
            .sink { [weak self] config in
                self?.updateEventMonitorConfig()
                self?.reconcileMonitoring(reason: "fullScreen mode changed")
            }
            .store(in: &cancellables)
        
        appState.$dragMode
            .dropFirst()
            .sink { [weak self] config in
                self?.updateEventMonitorConfig()
                self?.reconcileMonitoring(reason: "drag mode changed")
            }
            .store(in: &cancellables)
        
        appState.$regionMode
            .dropFirst()
            .sink { [weak self] config in
                self?.updateEventMonitorConfig()
                self?.reconcileMonitoring(reason: "region mode changed")
            }
            .store(in: &cancellables)

        appState.$screenshotDirectory
            .removeDuplicates()
            .dropFirst()
            .sink { path in
                ScreenshotManager.updateSaveDirectory(to: path)
                ScreenshotStore.shared.reloadForNewDirectory()
            }
            .store(in: &cancellables)

        appState.$systemAccessRefreshID
            .dropFirst()
            .sink { [weak self] _ in
                self?.reconcileMonitoring(reason: "system access refreshed")
            }
            .store(in: &cancellables)

        appState.$showInMenuBar
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] show in
                guard let self = self else { return }
                if show {
                    self.setupStatusItem()
                } else {
                    self.removeStatusItem()
                }
            }
            .store(in: &cancellables)

        appState.$showInDock
            .removeDuplicates()
            .dropFirst()
            .sink { [weak self] show in
                guard let self = self else { return }
                self.applyDockVisibility(show)
            }
            .store(in: &cancellables)
    }

    // MARK: - Dock Visibility

    private func applyDockVisibility(_ show: Bool) {
        NSApp.setActivationPolicy(show ? .regular : .accessory)
        // If hiding from dock, make sure the window stays visible
        if !show {
            NSApp.activate(ignoringOtherApps: true)
            mainWindow?.makeKeyAndOrderFront(nil)
        }
    }

    // MARK: - Menu Bar Visibility

    private func removeStatusItem() {
        if let item = statusItem {
            NSStatusBar.system.removeStatusItem(item)
            statusItem = nil
        }
    }

    // MARK: - Event Monitoring

    private func reconcileMonitoring(reason: String) {
        Self.logger.debug("Reconciling monitoring: \(reason, privacy: .public)")

        // Check if any mode is enabled
        let anyModeEnabled = appState.fullScreenMode.isEnabled || appState.dragMode.isEnabled || appState.regionMode.isEnabled
        
        guard anyModeEnabled else {
            cancelMonitoringRetry()
            stopMonitoring()
            monitoringRetryCount = 0
            appState.updateMonitorStatus(.inactive)
            return
        }

        guard appState.hasPermission else {
            stopMonitoring()
            appState.updateMonitorStatus(.inactive)
            scheduleMonitoringRetry()
            return
        }

        guard eventMonitor == nil else {
            cancelMonitoringRetry()
            monitoringRetryCount = 0
            appState.updateMonitorStatus(.active)
            return
        }

        startMonitoring()
    }

    private func updateEventMonitorConfig() {
        guard let monitor = eventMonitor else { return }
        
        Self.logger.debug("Updating event monitor config...")
        Self.logger.debug("FullScreen: enabled=\(self.appState.fullScreenMode.isEnabled), mods=\(self.appState.fullScreenMode.modifiers), tapAndHold=\(self.appState.fullScreenMode.triggerType == .tapAndHold)")
        Self.logger.debug("Drag: enabled=\(self.appState.dragMode.isEnabled), mods=\(self.appState.dragMode.modifiers), tapAndHold=\(self.appState.dragMode.triggerType == .tapAndHold)")
        Self.logger.debug("Region: enabled=\(self.appState.regionMode.isEnabled), mods=\(self.appState.regionMode.modifiers), tapAndHold=\(self.appState.regionMode.triggerType == .tapAndHold)")
        
        monitor.fullScreenConfig = HotkeyConfig(
            isEnabled: appState.fullScreenMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.fullScreenMode.modifiers),
            keyCode: appState.fullScreenMode.keyCode,
            isTapAndHold: appState.fullScreenMode.triggerType == .tapAndHold,
            holdThreshold: appState.fullScreenMode.holdThreshold,
            action: monitor.fullScreenConfig.action
        )
        
        monitor.dragConfig = HotkeyConfig(
            isEnabled: appState.dragMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.dragMode.modifiers),
            keyCode: appState.dragMode.keyCode,
            isTapAndHold: appState.dragMode.triggerType == .tapAndHold,
            holdThreshold: appState.dragMode.holdThreshold,
            action: monitor.dragConfig.action
        )
        
        monitor.regionConfig = HotkeyConfig(
            isEnabled: appState.regionMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.regionMode.modifiers),
            keyCode: appState.regionMode.keyCode,
            isTapAndHold: appState.regionMode.triggerType == .tapAndHold,
            holdThreshold: appState.regionMode.holdThreshold,
            action: monitor.regionConfig.action
        )
    }
    
    private func startMonitoring() {
        guard eventMonitor == nil else {
            Self.logger.debug("Event monitor already running")
            appState.updateMonitorStatus(.active)
            return
        }

        cancelMonitoringRetry()

        let monitor = EventMonitor()
        
        // Configure full screen mode
        monitor.fullScreenConfig = HotkeyConfig(
            isEnabled: appState.fullScreenMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.fullScreenMode.modifiers),
            keyCode: appState.fullScreenMode.keyCode,
            isTapAndHold: appState.fullScreenMode.triggerType == .tapAndHold,
            holdThreshold: appState.fullScreenMode.holdThreshold,
            action: { [weak self] in
                self?.statusItem?.menu?.cancelTracking()
                ScreenshotManager.captureFullScreen()
            }
        )
        
        // Configure drag mode
        monitor.dragConfig = HotkeyConfig(
            isEnabled: appState.dragMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.dragMode.modifiers),
            keyCode: appState.dragMode.keyCode,
            isTapAndHold: appState.dragMode.triggerType == .tapAndHold,
            holdThreshold: appState.dragMode.holdThreshold,
            action: { [weak self] in
                self?.statusItem?.menu?.cancelTracking()
                ScreenshotManager.captureSelection()
            }
        )
        
        // Configure region mode
        monitor.regionConfig = HotkeyConfig(
            isEnabled: appState.regionMode.isEnabled,
            modifiers: CGEventFlags(rawValue: appState.regionMode.modifiers),
            keyCode: appState.regionMode.keyCode,
            isTapAndHold: appState.regionMode.triggerType == .tapAndHold,
            holdThreshold: appState.regionMode.holdThreshold,
            action: { [weak self] in
                guard let self = self, let rect = self.appState.lastCapturedRegion else {
                    NSSound.beep()
                    return
                }
                guard ScreenshotManager.isRegionOnScreen(rect) else {
                    NSSound.beep()
                    return
                }
                self.statusItem?.menu?.cancelTracking()
                ScreenshotManager.captureAndSaveRegion(rect)
            }
        )
        
        monitor.onTapDisabled = {
            Self.logger.warning("Event tap was disabled by system, re-enabling...")
        }

        switch monitor.start() {
        case .started, .alreadyRunning:
            eventMonitor = monitor
            monitoringRetryCount = 0
            appState.updateMonitorStatus(.active)
            startHealthCheck()
            Self.logger.info("Event monitoring started successfully")
        case .permissionDenied:
            Self.logger.warning("Event monitoring blocked by missing Accessibility permission")
            appState.applyAccessibilityTrust(false)
            appState.updateMonitorStatus(.inactive)
            scheduleMonitoringRetry()
        case .failedToCreateTap:
            let message = "macOS could not start the global hotkey listener. Keep the app installed in /Applications, then click Check Again."
            Self.logger.error("Failed to create event tap")
            appState.updateMonitorStatus(.failedToStart(message))
            scheduleMonitoringRetry()
        }
    }

    private func stopMonitoring() {
        stopHealthCheck()
        eventMonitor?.stop()
        eventMonitor = nil
        Self.logger.info("Event monitoring stopped")
    }
    
    // MARK: - Health Check
    
    /// Periodically verify the event tap is still running and re-enable if needed
    private func startHealthCheck() {
        stopHealthCheck()
        
        healthCheckTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self = self,
                  let monitor = self.eventMonitor else { return }
            
            if !monitor.isRunning {
                Self.logger.warning("Health check: event tap not running, attempting to reactivate")
                monitor.reactivate()
                
                // If still not running after reactivate, try full restart
                if !monitor.isRunning {
                    Self.logger.warning("Health check: reactivate failed, attempting full restart")
                    self.stopMonitoring()
                    self.reconcileMonitoring(reason: "health check recovery")
                }
            }
        }
    }
    
    private func stopHealthCheck() {
        healthCheckTimer?.invalidate()
        healthCheckTimer = nil
    }
    
    private var anyModeEnabled: Bool {
        appState.fullScreenMode.isEnabled || appState.dragMode.isEnabled || appState.regionMode.isEnabled
    }
    
    private func scheduleMonitoringRetry() {
        guard anyModeEnabled, eventMonitor == nil else {
            return
        }

        cancelMonitoringRetry()
        monitoringRetryCount += 1
        let delay = monitoringRetryCount <= shortRetryLimit
            ? Double(monitoringRetryCount) * 2.0
            : recoveryRetryDelay

        Self.logger.debug("Scheduling monitoring retry \(self.monitoringRetryCount) in \(delay)s")

        let workItem = DispatchWorkItem { [weak self] in
            guard let self = self, self.anyModeEnabled, self.eventMonitor == nil else { return }
            self.retryMonitoringWorkItem = nil
            _ = self.appState.refreshSystemAccess()
        }
        retryMonitoringWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func cancelMonitoringRetry() {
        retryMonitoringWorkItem?.cancel()
        retryMonitoringWorkItem = nil
    }

    // MARK: - Menu Actions

    @objc private func openScreenshotsFolder() {
        ScreenshotManager.revealInFinder()
    }

    @objc private func quitApp() {
        cancelMonitoringRetry()
        stopMonitoring()
        NSApp.terminate(nil)
    }
}

// MARK: - NSMenuDelegate

extension AppDelegate: NSMenuDelegate {
    func menuWillOpen(_ menu: NSMenu) {
        refreshRecentScreenshots(in: menu)
    }
}

extension AppDelegate: NSWindowDelegate {
    func windowWillClose(_ notification: Notification) {
        guard (notification.object as? NSWindow) === mainWindow else { return }
        DispatchQueue.main.async { [weak self] in
            self?.unloadMainContent()
        }
    }
}
