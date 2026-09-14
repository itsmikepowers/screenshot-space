import Foundation
import AppKit
import CryptoKit
import os.log

// MARK: - Notifications

extension Notification.Name {
    static let screenshotOCRCompleted = Notification.Name("screenshotOCRCompleted")
    static let screenshotFileCreated = Notification.Name("screenshotFileCreated")
}

// MARK: - Model

struct ScreenshotItem: Identifiable, Equatable {
    var id: URL { url }
    let url: URL
    let filename: String
    let date: Date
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

private struct ScreenshotFileRecord {
    let url: URL
    let filename: String
    let date: Date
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
    @Published private(set) var totalScreenshotCount = 0
    @Published private(set) var hasMoreScreenshots = false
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
    private var didApplyAutomaticCleanup = false
    private var allFiles: [ScreenshotFileRecord] = []
    private var filesByPath: [String: ScreenshotFileRecord] = [:]
    private var metadataSummaries: [String: Int] = [:]
    private let pageSize = 120
    private var interfaceIsActive = false
    private var ocrGeneration = 0
    private var needsOCRRescan = false
    private var needsReloadAfterOCR = false

    init() {
        observeOCRCompletion()
        observeNewScreenshots()
    }

    private func bootstrapDirectory(streaming: Bool) {
        isBackfilling = true
        let targetDirectory = directory
        DispatchQueue.global(qos: .utility).async { [weak self] in
            OCRProcessor.migrateLegacySidecars(in: targetDirectory)
            DispatchQueue.main.async {
                guard let self, self.interfaceIsActive else { return }
                self.isBackfilling = false
                self.loadScreenshots(streaming: streaming)
                self.startWatching()
            }
        }
    }

    func setInterfaceActive(_ active: Bool) {
        guard interfaceIsActive != active else { return }
        interfaceIsActive = active
        if active {
            bootstrapDirectory(streaming: false)
        } else {
            ocrGeneration += 1
            pendingReload?.cancel()
            pendingReload = nil
            stopWatching()
            screenshots.removeAll(keepingCapacity: false)
            allFiles.removeAll(keepingCapacity: false)
            filesByPath.removeAll(keepingCapacity: false)
            metadataSummaries.removeAll(keepingCapacity: false)
            totalScreenshotCount = 0
            hasMoreScreenshots = false
            isBackfilling = false
            needsOCRRescan = false
            needsReloadAfterOCR = false
            isLoading = true
            ThumbnailCache.shared.removeAll()
        }
    }

    private func observeNewScreenshots() {
        NotificationCenter.default.addObserver(
            forName: .screenshotFileCreated,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            guard let self,
                  self.interfaceIsActive,
                  let url = notification.userInfo?["url"] as? URL else { return }
            self.addNewScreenshot(url: url)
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
        let metadata = OCRProcessor.loadMetadata(for: url)
        let path = canonicalPath(url)
        if let wordCount = metadata?.wordCount { metadataSummaries[path] = wordCount }
        if let index = screenshots.firstIndex(where: { $0.url == url }) {
            screenshots[index].wordCount = metadata?.wordCount
            screenshots[index].isProcessingOCR = false
        }
        refreshLibraryHealth()
        
        Self.logger.debug("Updated OCR for: \(url.lastPathComponent)")
    }

    deinit {
        stopWatching()
    }

    /// Re-initialize for a new screenshot directory.
    func reloadForNewDirectory() {
        stopWatching()
        allFiles.removeAll()
        filesByPath.removeAll()
        screenshots.removeAll()
        metadataSummaries.removeAll()
        guard interfaceIsActive else { return }
        bootstrapDirectory(streaming: false)
    }
    
    private func stopWatching() {
        directoryMonitor?.cancel()
        directoryMonitor = nil
        // Don't close fd here — the cancel handler owns it.
    }

    // MARK: - Loading

    /// Scan lightweight file records, then materialize only the first gallery page.
    func loadScreenshots(streaming: Bool = false) {
        guard interfaceIsActive else { return }
        DispatchQueue.main.async { [weak self] in
            self?.isLoading = true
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
            let sortedFiles: [ScreenshotFileRecord] = files
                .filter { $0.pathExtension.lowercased() == "png" }
                .compactMap { url -> ScreenshotFileRecord? in
                    guard let values = try? url.resourceValues(forKeys: [.creationDateKey, .fileSizeKey]),
                          let date = values.creationDate else {
                        return nil
                    }
                    if let size = values.fileSize, size == 0 {
                        return nil
                    }
                    return ScreenshotFileRecord(
                        url: url,
                        filename: url.deletingPathExtension().lastPathComponent,
                        date: date
                    )
                }
                .sorted { $0.date > $1.date }

            let summaries = OCRProcessor.metadataSummaries(in: self.directory)
            OCRProcessor.removeStaleMetadata(
                validPaths: Set(sortedFiles.map { $0.url.path }),
                in: self.directory
            )

            DispatchQueue.main.async { [weak self] in
                guard let self, self.interfaceIsActive else { return }
                self.allFiles = sortedFiles
                self.filesByPath = Dictionary(uniqueKeysWithValues: sortedFiles.map {
                    (self.canonicalPath($0.url), $0)
                })
                self.metadataSummaries = summaries
                self.totalScreenshotCount = sortedFiles.count
                self.screenshots = sortedFiles.prefix(self.pageSize).map(self.makeItem)
                self.hasMoreScreenshots = self.screenshots.count < sortedFiles.count
                self.isLoading = false
                self.refreshLibraryHealth()
                self.applyAutomaticCleanupIfNeeded()
                self.backfillOCR()
                Self.logger.debug("Loaded \(self.screenshots.count) of \(sortedFiles.count) screenshots")
            }
        }
    }

    func loadMoreIfNeeded(currentItem: ScreenshotItem) {
        guard interfaceIsActive,
              hasMoreScreenshots,
              currentItem.id == screenshots.last?.id else { return }
        let end = min(screenshots.count + pageSize, allFiles.count)
        guard screenshots.count < end else { return }
        screenshots.append(contentsOf: allFiles[screenshots.count..<end].map(makeItem))
        hasMoreScreenshots = screenshots.count < allFiles.count
    }

    private func makeItem(_ file: ScreenshotFileRecord) -> ScreenshotItem {
        let wordCount = metadataSummaries[canonicalPath(file.url)]
        return ScreenshotItem(
            url: file.url,
            filename: file.filename,
            date: file.date,
            wordCount: wordCount,
            isProcessingOCR: wordCount == nil && isBackfilling
        )
    }

    private func canonicalPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }

    // MARK: - Directory Watching

    private func startWatching() {
        stopWatching()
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
        guard interfaceIsActive else { return }
        if isBackfilling {
            needsReloadAfterOCR = true
            return
        }
        
        pendingReload?.cancel()
        
        let workItem = DispatchWorkItem { [weak self] in
            self?.loadScreenshots(streaming: false)
        }
        pendingReload = workItem
        
        DispatchQueue.main.asyncAfter(deadline: .now() + reloadDebounceInterval, execute: workItem)
    }

    // MARK: - OCR Backfill

    private func backfillOCR() {
        guard interfaceIsActive, !isBackfilling else { return }
        let generation = ocrGeneration
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }

            DispatchQueue.main.async {
                guard self.interfaceIsActive, self.ocrGeneration == generation else { return }
                self.isBackfilling = true
                for index in self.screenshots.indices where self.screenshots[index].wordCount == nil {
                    self.screenshots[index].isProcessingOCR = true
                }
            }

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

            let indexedPaths = OCRProcessor.indexedPaths(in: self.directory)
            let unprocessed = files
                .filter { $0.pathExtension.lowercased() == "png" }
                .filter {
                    !indexedPaths.contains($0.standardizedFileURL.resolvingSymlinksInPath().path)
                }
            
            Self.logger.info("OCR backfill: \(unprocessed.count) files to process")

            for (index, png) in unprocessed.enumerated() {
                let shouldContinue = DispatchQueue.main.sync {
                    self.interfaceIsActive && self.ocrGeneration == generation
                }
                guard shouldContinue else { break }
                autoreleasepool {
                    OCRProcessor.processSync(url: png)
                }
                
                if index > 0 && index % 10 == 0 {
                    Self.logger.debug("OCR backfill progress: \(index)/\(unprocessed.count)")
                }
            }

            DispatchQueue.main.async {
                guard self.ocrGeneration == generation else { return }
                self.isBackfilling = false
                for index in self.screenshots.indices {
                    self.screenshots[index].isProcessingOCR = false
                }
                self.refreshLibraryHealth()
                if self.needsReloadAfterOCR {
                    self.needsReloadAfterOCR = false
                    self.loadScreenshots(streaming: false)
                } else if self.needsOCRRescan {
                    self.needsOCRRescan = false
                    self.backfillOCR()
                }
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
            
            let file = ScreenshotFileRecord(
                url: url,
                filename: url.deletingPathExtension().lastPathComponent,
                date: date
            )
            
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                guard self.interfaceIsActive else { return }
                self.allFiles.removeAll { $0.url == url }
                self.allFiles.insert(file, at: 0)
                self.filesByPath[self.canonicalPath(url)] = file
                self.screenshots.removeAll { $0.url == url }
                self.screenshots.insert(self.makeItem(file), at: 0)
                if self.screenshots.count > self.pageSize {
                    self.screenshots.removeLast()
                }
                self.totalScreenshotCount = self.allFiles.count
                self.hasMoreScreenshots = self.screenshots.count < self.allFiles.count
                self.refreshLibraryHealth()
                if self.isBackfilling {
                    self.needsOCRRescan = true
                } else {
                    self.backfillOCR()
                }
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
            allFiles.removeAll { $0.url == item.url }
            filesByPath.removeValue(forKey: canonicalPath(item.url))
            metadataSummaries.removeValue(forKey: canonicalPath(item.url))
            screenshots.removeAll { $0.url == item.url }
            totalScreenshotCount = allFiles.count
            hasMoreScreenshots = screenshots.count < allFiles.count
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
        allFiles.removeAll { deletedURLs.contains($0.url) }
        deletedURLs.forEach { filesByPath.removeValue(forKey: canonicalPath($0)) }
        deletedURLs.forEach { metadataSummaries.removeValue(forKey: canonicalPath($0)) }
        totalScreenshotCount = allFiles.count
        hasMoreScreenshots = screenshots.count < allFiles.count
    }

    func copyToClipboard(_ items: Set<URL>) {
        autoreleasepool {
            let images: [NSImage] = allFiles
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
        let urls = allFiles
            .filter { items.contains($0.url) }
            .map { $0.url }
        guard !urls.isEmpty else { return }
        NSWorkspace.shared.activateFileViewerSelecting(urls)
    }

    // MARK: - Search and diagnostics

    func searchPaths(_ query: String) -> [String] {
        OCRProcessor.search(query, in: directory)
    }

    func item(forCanonicalPath path: String, wordCount: Int? = nil) -> ScreenshotItem? {
        guard let file = filesByPath[path] else { return nil }
        var item = makeItem(file)
        if let wordCount { item.wordCount = wordCount }
        item.isProcessingOCR = false
        return item
    }

    func filenameMatches(_ query: String, excluding paths: Set<String>) -> [ScreenshotItem] {
        allFiles.compactMap { file in
            let path = canonicalPath(file.url)
            guard !paths.contains(path), file.filename.localizedCaseInsensitiveContains(query) else { return nil }
            return makeItem(file)
        }
    }

    var allScreenshotURLs: Set<URL> {
        Set(allFiles.map(\.url))
    }

    func databaseStats() -> OCRDatabase.Stats {
        OCRProcessor.databaseStats(in: directory)
    }

    func repairSearchIndex() {
        guard !isBackfilling else { return }
        backfillOCR()
    }

    func refreshLibraryHealth() {
        let screenshotCount = totalScreenshotCount
        let targetDirectory = directory
        DispatchQueue.global(qos: .utility).async { [weak self] in
            let stats = OCRProcessor.databaseStats(in: targetDirectory)
            DispatchQueue.main.async {
                self?.libraryHealth = LibraryHealth(
                    screenshotCount: screenshotCount,
                    indexedCount: stats.indexedCount,
                    pendingOCRCount: max(0, screenshotCount - stats.indexedCount),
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
        let items = allFiles

        DispatchQueue.global(qos: .utility).async { [weak self] in
            let fileManager = FileManager.default
            let bySize = Dictionary(grouping: items) { item -> Int64 in
                Int64((try? item.url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? -1)
            }
            var duplicateURLs: [URL] = []
            for candidates in bySize.values where candidates.count > 1 {
                var byDigest: [String: [ScreenshotFileRecord]] = [:]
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
        let targets = allFiles.filter { $0.date < cutoff }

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
