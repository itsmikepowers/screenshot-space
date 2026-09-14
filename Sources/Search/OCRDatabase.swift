import Foundation
import SQLite3
import os.log

/// A single, transactional OCR index for each screenshot directory.
///
/// Older releases wrote one JSON file next to every screenshot. Keeping the
/// metadata in SQLite avoids doubling the directory entry count and gives us a
/// real full-text index without loading and transforming every OCR string for
/// every keystroke.
final class OCRDatabase {
    static let shared = OCRDatabase()

    struct Stats {
        let indexedCount: Int
        let databaseBytes: Int64
        let legacySidecarCount: Int
    }

    private static let logger = Logger(subsystem: "com.screenshotspace", category: "OCRDatabase")
    private let queue = DispatchQueue(label: "com.screenshotspace.ocr-database")
    private var connection: OpaquePointer?
    private var openDirectory: URL?

    private init() {}

    deinit {
        if let connection { sqlite3_close(connection) }
    }

    func migrateLegacySidecars(in directory: URL) {
        queue.sync {
            guard let db = openDatabase(in: directory) else { return }
            let fileManager = FileManager.default
            guard let sidecars = try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ).filter({ $0.pathExtension.lowercased() == "json" }) else { return }

            guard !sidecars.isEmpty else { return }
            execute("BEGIN IMMEDIATE TRANSACTION", on: db)
            var migrated: [URL] = []

            for sidecar in sidecars {
                autoreleasepool {
                    guard let data = try? Data(contentsOf: sidecar),
                          let metadata = try? JSONDecoder().decode(OCRProcessor.ScreenshotMetadata.self, from: data) else {
                        return
                    }
                    let imageURL = sidecar.deletingPathExtension().appendingPathExtension("png")
                    guard fileManager.fileExists(atPath: imageURL.path),
                          upsert(metadata, for: imageURL, on: db) else { return }
                    migrated.append(sidecar)
                }
            }

            execute("COMMIT", on: db)

            // Removal is safe only after the transaction commits. OCR is
            // reproducible from the PNGs if the index ever needs rebuilding.
            for sidecar in migrated {
                try? fileManager.removeItem(at: sidecar)
            }
            Self.logger.info("Migrated \(migrated.count) OCR sidecars into SQLite")
        }
    }

    @discardableResult
    func save(_ metadata: OCRProcessor.ScreenshotMetadata, for imageURL: URL) -> Bool {
        queue.sync {
            guard let db = openDatabase(in: imageURL.deletingLastPathComponent()) else { return false }
            return upsert(metadata, for: imageURL, on: db)
        }
    }

    func metadata(for imageURL: URL) -> OCRProcessor.ScreenshotMetadata? {
        queue.sync {
            guard let db = openDatabase(in: imageURL.deletingLastPathComponent()) else { return nil }
            let sql = """
                SELECT extracted_text, word_count, line_count, character_count,
                       width, height, processed_at
                FROM screenshot_metadata WHERE path = ? LIMIT 1
                """
            guard let statement = prepare(sql, on: db) else { return nil }
            defer { sqlite3_finalize(statement) }
            bind(canonicalPath(imageURL), at: 1, to: statement)
            guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
            return decodeMetadata(from: statement)
        }
    }

    /// Lightweight gallery state. OCR text stays inside SQLite until Search is used.
    func metadataSummaries(in directory: URL) -> [String: Int] {
        queue.sync {
            guard let db = openDatabase(in: directory),
                  let statement = prepare("SELECT path, word_count FROM screenshot_metadata", on: db) else {
                return [:]
            }
            defer { sqlite3_finalize(statement) }
            var result: [String: Int] = [:]
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let path = textColumn(statement, 0) else { continue }
                result[path] = Int(sqlite3_column_int64(statement, 1))
            }
            return result
        }
    }

    func indexedPaths(in directory: URL) -> Set<String> {
        Set(metadataSummaries(in: directory).keys)
    }

    func contains(_ imageURL: URL) -> Bool {
        queue.sync {
            guard let db = openDatabase(in: imageURL.deletingLastPathComponent()),
                  let statement = prepare("SELECT 1 FROM screenshot_metadata WHERE path = ? LIMIT 1", on: db) else {
                return false
            }
            defer { sqlite3_finalize(statement) }
            bind(canonicalPath(imageURL), at: 1, to: statement)
            return sqlite3_step(statement) == SQLITE_ROW
        }
    }

    func search(_ query: String, in directory: URL) -> [String] {
        searchMatches(query, in: directory).map(\.path)
    }

    func searchMatches(_ query: String, in directory: URL) -> [OCRProcessor.SearchMatch] {
        queue.sync {
            guard let db = openDatabase(in: directory) else { return [] }
            let tokens = query.split(whereSeparator: { $0.isWhitespace })
            guard !tokens.isEmpty else { return [] }
            let expression = tokens.map { token -> String in
                let escaped = token.replacingOccurrences(of: "\"", with: "\"\"")
                return "\"\(escaped)\"*"
            }.joined(separator: " AND ")

            guard let statement = prepare(
                """
                SELECT m.path, m.extracted_text, m.word_count
                FROM screenshot_metadata_fts AS f
                JOIN screenshot_metadata AS m ON m.path = f.path
                WHERE screenshot_metadata_fts MATCH ?
                ORDER BY rank
                """,
                on: db
            ) else { return [] }
            defer { sqlite3_finalize(statement) }
            bind(expression, at: 1, to: statement)
            var matches: [OCRProcessor.SearchMatch] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                guard let path = textColumn(statement, 0) else { continue }
                matches.append(OCRProcessor.SearchMatch(
                    path: path,
                    extractedText: textColumn(statement, 1) ?? "",
                    wordCount: Int(sqlite3_column_int64(statement, 2))
                ))
            }
            return matches
        }
    }

    func deleteMetadata(for imageURL: URL) {
        queue.sync {
            guard let db = openDatabase(in: imageURL.deletingLastPathComponent()) else { return }
            delete(path: canonicalPath(imageURL), on: db)
        }
    }

    func moveMetadata(from oldURL: URL, to newURL: URL) {
        queue.sync {
            guard let db = openDatabase(in: newURL.deletingLastPathComponent()),
                  let metadata = metadata(path: canonicalPath(oldURL), on: db) else { return }
            execute("BEGIN IMMEDIATE TRANSACTION", on: db)
            delete(path: canonicalPath(oldURL), on: db)
            _ = upsert(metadata, for: newURL, on: db)
            execute("COMMIT", on: db)
        }
    }

    func removeEntriesNotIn(_ validPaths: Set<String>, directory: URL) {
        queue.sync {
            let canonicalValidPaths = Set(validPaths.map { canonicalPath(URL(fileURLWithPath: $0)) })
            guard let db = openDatabase(in: directory),
                  let statement = prepare("SELECT path FROM screenshot_metadata", on: db) else { return }
            var stale: [String] = []
            while sqlite3_step(statement) == SQLITE_ROW {
                if let path = textColumn(statement, 0), !canonicalValidPaths.contains(path) { stale.append(path) }
            }
            sqlite3_finalize(statement)
            guard !stale.isEmpty else { return }
            execute("BEGIN IMMEDIATE TRANSACTION", on: db)
            stale.forEach { delete(path: $0, on: db) }
            execute("COMMIT", on: db)
        }
    }

    func stats(in directory: URL) -> Stats {
        queue.sync {
            let fileManager = FileManager.default
            let legacyCount = (try? fileManager.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            ).filter { $0.pathExtension.lowercased() == "json" }.count) ?? 0
            let databaseURL = Self.databaseURL(in: directory)
            let bytes = (try? databaseURL.resourceValues(forKeys: [.fileSizeKey]).fileSize).map(Int64.init) ?? 0
            guard let db = openDatabase(in: directory),
                  let statement = prepare("SELECT COUNT(*) FROM screenshot_metadata", on: db) else {
                return Stats(indexedCount: 0, databaseBytes: bytes, legacySidecarCount: legacyCount)
            }
            defer { sqlite3_finalize(statement) }
            let count = sqlite3_step(statement) == SQLITE_ROW ? Int(sqlite3_column_int64(statement, 0)) : 0
            return Stats(indexedCount: count, databaseBytes: bytes, legacySidecarCount: legacyCount)
        }
    }

    // MARK: - SQLite

    private static func databaseURL(in directory: URL) -> URL {
        directory.appendingPathComponent(".screenshot-space.sqlite3")
    }

    private func openDatabase(in directory: URL) -> OpaquePointer? {
        if openDirectory?.standardizedFileURL == directory.standardizedFileURL, let connection {
            return connection
        }
        if let connection { sqlite3_close(connection) }
        connection = nil
        openDirectory = nil

        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var db: OpaquePointer?
        guard sqlite3_open_v2(
            Self.databaseURL(in: directory).path,
            &db,
            SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX,
            nil
        ) == SQLITE_OK, let db else {
            Self.logger.error("Unable to open OCR database")
            if let db { sqlite3_close(db) }
            return nil
        }

        sqlite3_busy_timeout(db, 2_000)
        execute("PRAGMA journal_mode=WAL", on: db)
        execute("PRAGMA synchronous=NORMAL", on: db)
        execute("""
            CREATE TABLE IF NOT EXISTS screenshot_metadata (
                path TEXT PRIMARY KEY,
                filename TEXT NOT NULL,
                extracted_text TEXT NOT NULL,
                word_count INTEGER NOT NULL,
                line_count INTEGER NOT NULL,
                character_count INTEGER NOT NULL,
                width INTEGER NOT NULL,
                height INTEGER NOT NULL,
                processed_at TEXT NOT NULL
            )
            """, on: db)
        execute("""
            CREATE VIRTUAL TABLE IF NOT EXISTS screenshot_metadata_fts USING fts5(
                path UNINDEXED,
                filename,
                extracted_text,
                tokenize='unicode61 remove_diacritics 2'
            )
            """, on: db)

        connection = db
        openDirectory = directory
        return db
    }

    @discardableResult
    private func upsert(_ metadata: OCRProcessor.ScreenshotMetadata, for imageURL: URL, on db: OpaquePointer) -> Bool {
        let sql = """
            INSERT INTO screenshot_metadata
                (path, filename, extracted_text, word_count, line_count, character_count, width, height, processed_at)
            VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            ON CONFLICT(path) DO UPDATE SET
                filename=excluded.filename,
                extracted_text=excluded.extracted_text,
                word_count=excluded.word_count,
                line_count=excluded.line_count,
                character_count=excluded.character_count,
                width=excluded.width,
                height=excluded.height,
                processed_at=excluded.processed_at
            """
        guard let statement = prepare(sql, on: db) else { return false }
        defer { sqlite3_finalize(statement) }
        let imagePath = canonicalPath(imageURL)
        bind(imagePath, at: 1, to: statement)
        bind(imageURL.deletingPathExtension().lastPathComponent, at: 2, to: statement)
        bind(metadata.extractedText, at: 3, to: statement)
        sqlite3_bind_int64(statement, 4, Int64(metadata.wordCount))
        sqlite3_bind_int64(statement, 5, Int64(metadata.lineCount))
        sqlite3_bind_int64(statement, 6, Int64(metadata.characterCount))
        sqlite3_bind_int64(statement, 7, Int64(metadata.width))
        sqlite3_bind_int64(statement, 8, Int64(metadata.height))
        bind(metadata.processedAt, at: 9, to: statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { return false }

        deleteFTS(path: imagePath, on: db)
        guard let fts = prepare(
            "INSERT INTO screenshot_metadata_fts(path, filename, extracted_text) VALUES (?, ?, ?)",
            on: db
        ) else { return false }
        defer { sqlite3_finalize(fts) }
        bind(imagePath, at: 1, to: fts)
        bind(imageURL.deletingPathExtension().lastPathComponent, at: 2, to: fts)
        bind(metadata.extractedText, at: 3, to: fts)
        return sqlite3_step(fts) == SQLITE_DONE
    }

    private func metadata(path: String, on db: OpaquePointer) -> OCRProcessor.ScreenshotMetadata? {
        guard let statement = prepare(
            "SELECT extracted_text, word_count, line_count, character_count, width, height, processed_at FROM screenshot_metadata WHERE path = ?",
            on: db
        ) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(path, at: 1, to: statement)
        return sqlite3_step(statement) == SQLITE_ROW ? decodeMetadata(from: statement) : nil
    }

    private func delete(path: String, on db: OpaquePointer) {
        if let statement = prepare("DELETE FROM screenshot_metadata WHERE path = ?", on: db) {
            bind(path, at: 1, to: statement)
            sqlite3_step(statement)
            sqlite3_finalize(statement)
        }
        deleteFTS(path: path, on: db)
    }

    private func deleteFTS(path: String, on db: OpaquePointer) {
        guard let statement = prepare("DELETE FROM screenshot_metadata_fts WHERE path = ?", on: db) else { return }
        bind(path, at: 1, to: statement)
        sqlite3_step(statement)
        sqlite3_finalize(statement)
    }

    private func decodeMetadata(from statement: OpaquePointer, offset: Int32 = 0) -> OCRProcessor.ScreenshotMetadata {
        OCRProcessor.ScreenshotMetadata(
            extractedText: textColumn(statement, offset) ?? "",
            wordCount: Int(sqlite3_column_int64(statement, offset + 1)),
            lineCount: Int(sqlite3_column_int64(statement, offset + 2)),
            characterCount: Int(sqlite3_column_int64(statement, offset + 3)),
            width: Int(sqlite3_column_int64(statement, offset + 4)),
            height: Int(sqlite3_column_int64(statement, offset + 5)),
            processedAt: textColumn(statement, offset + 6) ?? ""
        )
    }

    private func prepare(_ sql: String, on db: OpaquePointer) -> OpaquePointer? {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &statement, nil) == SQLITE_OK else {
            Self.logger.error("SQLite prepare failed: \(String(cString: sqlite3_errmsg(db)))")
            return nil
        }
        return statement
    }

    private func execute(_ sql: String, on db: OpaquePointer) {
        if sqlite3_exec(db, sql, nil, nil, nil) != SQLITE_OK {
            Self.logger.error("SQLite command failed: \(String(cString: sqlite3_errmsg(db)))")
        }
    }

    private func bind(_ value: String, at index: Int32, to statement: OpaquePointer) {
        sqlite3_bind_text(statement, index, value, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
    }

    private func textColumn(_ statement: OpaquePointer, _ index: Int32) -> String? {
        guard let value = sqlite3_column_text(statement, index) else { return nil }
        return String(cString: value)
    }

    private func canonicalPath(_ url: URL) -> String {
        url.standardizedFileURL.resolvingSymlinksInPath().path
    }
}
