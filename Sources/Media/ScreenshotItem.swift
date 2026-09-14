import Foundation
import AppKit
import CryptoKit
import os.log

// MARK: - Notifications

extension Notification.Name {
    static let screenshotOCRCompleted = Notification.Name("screenshotOCRCompleted")
}

// MARK: - Model

struct ScreenshotItem: Identifiable, Equatable {
    var id: URL { url }
    let url: URL
    let filename: String
    let date: Date
    var extractedText: String?
    var wordCount: Int?
    var isProcessingOCR: Bool

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var dateString: String {
        Self.dateFormatter.string(from: date)
    }

    static func == (lhs: ScreenshotItem, rhs: ScreenshotItem) -> Bool {
        lhs.url == rhs.url
    }
}

// MARK: - Store

class ScreenshotStore: ObservableObject {
    struct LibraryHealth {
        var screenshotCount = 0
        var indexedCount = 0
        var pendingOCRCount = 0
        var databaseBytes: Int64 = 0
        var legacySidecarCount = 0
    }
    /// Shared instance so Gallery and Search use the same store.
    static let shared = ScreenshotStore()
    
    private static let logger = Logger(subsystem: "com.screenshotspace", category: "ScreenshotStore")

    @Published var screenshots: [ScreenshotItem] = []
    /// True while a directory scan / thumbnail pass is in flight. Starts true so the gallery does not flash “empty” on cold launch.
    @Published var isLoading = true
    @Published private(set) var isBackfilling = false
    @Published private(set) var libraryHealth = LibraryHealth()
    @Published private(set) var isRunningMaintenance = false
    @Published private(set) var maintenanceMessage: String?

    private var directory: URL { ScreenshotManager.saveDirectory }
    private var directoryMonitor: DispatchSourceFileSystemObject?
    private var pendingReload: DispatchWorkItem?
    private let reloadDebounceInterval: TimeInterval = 0.3
    private var isFirstLoad = true
    private var didApplyAutomaticCleanup = false

    init() {
        observeOCRCompletion()
        bootstrapDirectory(streaming: true)
    }

    private func bootstrapDirectory(streaming: Bool) {
        isBackfilling = true
        let targetDirectory = directory
        DispatchQueue.global(qos: .utility).async { [weak self] in
            OCRProcessor.migrateLegacySidecars(in: targetDirectory)
            DispatchQueue.main.async {
                guard let self else { return }
                self.isBackfilling = false
                self.loadScreenshots(streaming: streaming)
                self.startWatching()
                self.backfillOCR()
            }
        }
    }
    
    private func observeOCRCompletion() {
        NotificationCenter.default.addObserver(
            forName: .screenshotOCRCompleted,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self = self,
                  let url = notification.userInfo?["url"] as? URL else { return }
            self.updateItemAfterOCR(url: url)
        }
    }
    
    private func updateItemAfterOCR(url: URL) {
        guard let index = screenshots.firstIndex(where: { $0.url == url }) else { return }
        
        let metadata = OCRProcessor.loadMetadata(for: url)
        screenshots[index].extractedText = metadata?.extractedText
        screenshots[index].wordCount = metadata?.wordCount
        screenshots[index].isProcessingOCR = false
        refreshLibraryHealth()
        
        Self.logger.debug("Updated OCR for: \(url.lastPathComponent)")
    }

    deinit {
        stopWatching()
    }

    /// Re-initialize for a new screenshot directory.
    func reloadForNewDirectory() {
        stopWatching()
        bootstrapDirectory(streaming: false)
    }
    
    private func stopWatching() {
        directoryMonitor?.cancel()
        directoryMonitor = nil
        // Don't close fd here — the cancel handler owns it.
    }

    // MARK: - Loading

    /// Load screenshots from the directory.
    /// - Parameter streaming: If true, streams items to UI in batches (for first load). If false, loads all at once.
    func loadScreenshots(streaming: Bool = false) {
        let shouldStream = streaming && isFirstLoad
        
        DispatchQueue.main.async { [weak self] in
            self?.isLoading = true
            if shouldStream {
                self?.screenshots = []
            }
        }
        
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            let fm = FileManager.default

            do {
                try fm.createDirectory(at: self.directory, withIntermediateDirectories: true)
            } catch {
                Self.logger.error("Failed to create directory: \(error.localizedDescription)")
            }

            let files: [URL]
            do {
                files = try fm.contentsOfDirectory(
                    at: self.directory,
                    includingPropertiesForKeys: [.creationDateKey, .fileSizeKey],
                    options: [.skipsHiddenFiles]
                )
            } catch {
                Self.logger.error("Failed to list directory: \(error.localizedDescription)")
                DispatchQueue.main.async { self.isLoading = false }
                return
            }

            // Get file info and sort by date (newest first) BEFORE loading thumbnails
            let sortedFiles: [(url: URL, date: Date)] = files
                .filter { $0.pathExtension.lowercased() == "png" }
                .compactMap { url -> (URL, Date)? in
                    guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey]),
                          let date = values.creationDate else {
                        return nil
                    }
                    if let size = values.fileSize, size == 0 {
                        return nil
                    }
                    return (url, date)
                }
                .sorted { $0.1 > $1.1 }

            let metadataByPath = OCRProcessor.loadAllMetadata(in: self.directory)
            OCRProcessor.removeStaleMetadata(
                validPaths: Set(sortedFiles.map { $0.url.path }),
                in: self.directory
            )
            
            Self.logger.debug("Found \(sortedFiles.count) screenshots to load (streaming: \(shouldStream))")
            
            if shouldStream {
                // Stream items to UI in batches for first load
                let batchSize = 12
                var batch: [ScreenshotItem] = []
                batch.reserveCapacity(batchSize)
                
                for (index, file) in sortedFiles.enumerated() {
                    let metadata = metadataByPath[file.url.standardizedFileURL.resolvingSymlinksInPath().path]
                    let item = ScreenshotItem(
                        url: file.url,
                        filename: file.url.deletingPathExtension().lastPathComponent,
                        date: file.date,
                        extractedText: metadata?.extractedText,
                        wordCount: metadata?.wordCount,
                        isProcessingOCR: metadata == nil
                    )
                    batch.append(item)
                    
                    // Publish batch when full or at end
                    let isLastItem = index == sortedFiles.count - 1
                    if batch.count >= batchSize || isLastItem {
                        let itemsToPublish = batch
                        batch = []
                        batch.reserveCapacity(batchSize)
                        
                        DispatchQueue.main.async { [weak self] in
                            self?.screenshots.append(contentsOf: itemsToPublish)
                        }
                    }
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.isFirstLoad = false
                    self?.isLoading = false
                    self?.refreshLibraryHealth()
                    self?.applyAutomaticCleanupIfNeeded()
                    Self.logger.debug("Finished streaming all screenshots")
                }
            } else {
                // Load all at once for subsequent reloads
                let items: [ScreenshotItem] = sortedFiles.map { file in
                    let metadata = metadataByPath[file.url.standardizedFileURL.resolvingSymlinksInPath().path]
                    return ScreenshotItem(
                        url: file.url,
                        filename: file.url.deletingPathExtension().lastPathComponent,
                        date: file.date,
                        extractedText: metadata?.extractedText,
                        wordCount: metadata?.wordCount,
                        isProcessingOCR: metadata == nil
                    )
                }
                
                DispatchQueue.main.async { [weak self] in
                    self?.screenshots = items
                    self?.isLoading = false
                    self?.refreshLibraryHealth()
                    self?.applyAutomaticCleanupIfNeeded()
                    Self.logger.debug("Finished loading all screenshots")
                }
            }
        }
    }

    // MARK: - Directory Watching

    private func startWatching() {
        let fd = open(directory.path, O_EVTONLY)
        guard fd >= 0 else {
            Self.logger.error("Failed to open directory for watching")
            return
        }
        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .delete, .rename],
            queue: .main
        )

        source.setEventHandler { [weak self] in
            self?.scheduleReload()
        }

        source.setCancelHandler {
            close(fd)
        }

        source.resume()
        directoryMonitor = source
    }
    
    private func scheduleReload() {
        guard !isBackfilling else { return }
        
        pendingReload?.cancel()
        
        let workItem = DispatchWorkItem { [weak self] in
            self?.loadScreenshots(streaming: false)
        }
        pendingReload = workItem
        
        DispatchQueue.main.asyncAfter(deadline: .now() + reloadDebounceInterval, execute: workItem)
    }

    // MARK: - OCR Backfill

    private func backfillOCR() {
        guard !isBackfilling else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }

            DispatchQueue.main.async { self.isBackfilling = true }

            let fm = FileManager.default
            let files: [URL]
            do {
                files = try fm.contentsOfDirectory(
                    at: self.directory,
                    includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles]
                )
            } catch {
                Self.logger.error("Failed to list directory for OCR backfill: \(error.localizedDescription)")
                DispatchQueue.main.async { self.isBackfilling = false }
                return
            }

            let indexedPaths = Set(OCRProcessor.loadAllMetadata(in: self.directory).keys)
            let unprocessed = files
                .filter { $0.pathExtension.lowercased() == "png" }
                .filter {
                    !indexedPaths.contains($0.standardizedFileURL.resolvingSymlinksInPath().path)
                }
            
            Self.logger.info("OCR backfill: \(unprocessed.count) files to process")

            for (index, png) in unprocessed.enumerated() {
                autoreleasepool {
                    OCRProcessor.processSync(url: png)
                }
                
                if index > 0 && index % 10 == 0 {
                    Self.logger.debug("OCR backfill progress: \(index)/\(unprocessed.count)")
                }
            }

            DispatchQueue.main.async {
                self.isBackfilling = false
                self.loadScreenshots(streaming: false)
            }
        }
    }

    // MARK: - Instant Add (for new captures)

    /// Instantly add a newly captured screenshot to the top of the list with OCR processing indicator.
    func addNewScreenshot(url: URL) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let self = self else { return }
            
            // Get file date
            let date: Date
            if let values = try? url.resourceValues(forKeys: [.creationDateKey]),
               let creationDate = values.creationDate {
                date = creationDate
            } else {
                date = Date()
            }
            
            let item = ScreenshotItem(
                url: url,
                filename: url.deletingPathExtension().lastPathComponent,
                date: date,
                extractedText: nil,
                wordCount: nil,
                isProcessingOCR: true
            )
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                // Remove if already exists (shouldn't happen, but just in case)
                self.screenshots.removeAll { $0.url == url }
                // Insert at the beginning (newest first)
                self.screenshots.insert(item, at: 0)
                Self.logger.debug("Instantly added new screenshot: \(url.lastPathComponent)")
            }
        }
    }

    // MARK: - Single-Item Actions

    func deleteScreenshot(_ item: ScreenshotItem) {
        let fm = FileManager.default
        do {
            try fm.removeItem(at: item.url)
            OCRProcessor.deleteMetadata(for: item.url)
            ThumbnailCache.shared.remove(item.url)
            screenshots.removeAll { $0.url == item.url }
        } catch {
            Self.logger.error("Failed to delete screenshot: \(error.localizedDescription)")
        }
    }

    func copyToClipboard(_ item: ScreenshotItem) {
        autoreleasepool {
            guard let image = NSImage(contentsOf: item.url) else {
                Self.logger.warning("Failed to load image for clipboard: \(item.url.lastPathComponent)")
                return
            }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects([image])
        }
    }

    func revealInFinder(_ item: ScreenshotItem) {
        NSWorkspace.shared.activateFileViewerSelecting([item.url])
    }

    func renameScreenshot(_ item: ScreenshotItem, to newName: String) -> Bool {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed != item.filename else { return false }

        let fm = FileManager.default
        let directory = item.url.deletingLastPathComponent()
        let newURL = directory.appendingPathComponent(trimmed + ".png")

        guard !fm.fileExists(atPath: newURL.path) else {
            Self.logger.warning("Rename failed: file already exists at \(newURL.lastPathComponent)")
            return false
        }

        do {
            try fm.moveItem(at: item.url, to: newURL)
            OCRProcessor.moveMetadata(from: item.url, to: newURL)
            ThumbnailCache.shared.remove(item.url)

            return true
        } catch {
            Self.logger.error("Rename failed: \(error.localizedDescription)")
            return false
        }
    }

    // MARK: - Bulk Actions

    func deleteScreenshots(_ items: Set<URL>) {
        let fm = FileManager.default
        var deletedURLs = Set<URL>()
        
        for url in items {
            do {
                try fm.removeItem(at: url)
                OCRProcessor.deleteMetadata(for: url)
                ThumbnailCache.shared.remove(url)
                deletedURLs.insert(url)
            } catch {
                Self.logger.error("Failed to delete: \(url.lastPathComponent) - \(error.localizedDescription)")
            }
        }
        
        screenshots.removeAll { deletedURLs.contains($0.url) }
    }

    func copyToClipboard(_ items: Set<URL>) {
        autoreleasepool {
            let images: [NSImage] = screenshots
                .filter { items.contains($0.url) }
                .sorted { $0.date > $1.date }
                .compactMap { NSImage(contentsOf: $0.url) }
            guard !images.isEmpty else { return }
            let pasteboard = NSPasteboard.general
            pasteboard.clearContents()
            pasteboard.writeObjects(images)
        }
    }

    func revealInFinder(_ items: Set<URL>) {
        let urls = screenshots
            .filter { items.contains($0.url) }
            .map { $0.url }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    // MARK: - Search and diagnostics

    func searchPaths(_ query: String) -> [String] {
        OCRProcessor.search(query, in: directory)
    }

    func databaseStats() -> OCRDatabase.Stats {
        OCRProcessor.databaseStats(in: directory)
    }

    func repairSearchIndex() {
        guard !isBackfilling else { return }
        backfillOCR()
    }

    func refreshLibraryHealth() {
        let screenshotCount = screenshots.count
        let pendingOCRCount = screenshots.lazy.filter(\.isProcessingOCR).count
        let targetDirectory = directory
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let stats = OCRProcessor.databaseStats(in: targetDirectory)
            DispatchQueue.main.async {
                self?.libraryHealth = LibraryHealth(
                    screenshotCount: screenshotCount,
                    indexedCount: stats.indexedCount,
                    pendingOCRCount: pendingOCRCount,
                    databaseBytes: stats.databaseBytes,
                    legacySidecarCount: stats.legacySidecarCount
                )
            }
        }
    }

    func removeExactDuplicates() {
        guard !isRunningMaintenance else { return }
        isRunningMaintenance = true
        maintenanceMessage = "Looking for exact duplicates…"
        let items = screenshots

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let fileManager = FileManager.default
            let bySize = Dictionary(grouping: items) { item -> Int64 in
                Int64((try? item.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1)
            }
            var duplicateURLs: [URL] = []
            for candidates in bySize.values where candidates.count > 1 {
                var byDigest: [String: [ScreenshotItem]] = [:]
                for item in candidates {
                    autoreleasepool {
                        guard let data = try? Data(contentsOf: item.url, options: .mappedIfSafe) else { return }
                        let digest = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
                        byDigest[digest, default: []].append(item)
                    }
                }
                for matches in byDigest.values where matches.count > 1 {
                    let sorted = matches.sorted { $0.date > $1.date }
                    duplicateURLs.append(contentsOf: sorted.dropFirst().map(\.url))
                }
            }

            var removed = 0
            for url in duplicateURLs {
                do {
                    try fileManager.trashItem(at: url, resultingItemURL: nil)
                    OCRProcessor.deleteMetadata(for: url)
                    removed += 1
                } catch {
                    Self.logger.error("Failed to trash duplicate \(url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunningMaintenance = false
                self.maintenanceMessage = removed == 0
                    ? "No exact duplicates found."
                    : "Moved \(removed) exact duplicate\(removed == 1 ? "" : "s") to Trash."
                ThumbnailCache.shared.removeAll()
                self.loadScreenshots(streaming: false)
            }
        }
    }

    func cleanUpScreenshots(olderThanDays days: Int) {
        guard days > 0, !isRunningMaintenance else { return }
        isRunningMaintenance = true
        maintenanceMessage = "Cleaning up old screenshots…"
        let cutoff = Calendar.current.date(byAdding: .day, value: -days, to: Date()) ?? .distantPast
        let targets = screenshots.filter { $0.date < cutoff }

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let fileManager = FileManager.default
            var removed = 0
            for item in targets {
                do {
                    try fileManager.trashItem(at: item.url, resultingItemURL: nil)
                    OCRProcessor.deleteMetadata(for: item.url)
                    removed += 1
                } catch {
                    Self.logger.error("Failed to trash old screenshot \(item.url.lastPathComponent): \(error.localizedDescription)")
                }
            }
            DispatchQueue.main.async {
                guard let self else { return }
                self.isRunningMaintenance = false
                self.maintenanceMessage = "Moved \(removed) old screenshot\(removed == 1 ? "" : "s") to Trash."
                ThumbnailCache.shared.removeAll()
                self.loadScreenshots(streaming: false)
            }
        }
    }

    private func applyAutomaticCleanupIfNeeded() {
        guard !didApplyAutomaticCleanup else { return }
        didApplyAutomaticCleanup = true
        let days = UserDefaults.standard.integer(forKey: "retentionDays")
        if days > 0 { cleanUpScreenshots(olderThanDays: days) }
    }
}
