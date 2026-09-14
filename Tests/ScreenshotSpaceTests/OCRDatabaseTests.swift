import XCTest
@testable import ScreenshotSpace

final class OCRDatabaseTests: XCTestCase {
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("ScreenshotSpaceTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    func testSaveLoadSearchMoveAndDelete() throws {
        let first = directory.appendingPathComponent("First capture.png")
        let second = directory.appendingPathComponent("Renamed capture.png")
        try Data([0]).write(to: first)
        let metadata = makeMetadata(text: "A uniquely searchable receipt total")

        XCTAssertTrue(OCRDatabase.shared.save(metadata, for: first))
        XCTAssertEqual(OCRDatabase.shared.metadata(for: first)?.extractedText, metadata.extractedText)
        XCTAssertEqual(
            OCRDatabase.shared.search("unique receipt", in: directory),
            [first.standardizedFileURL.resolvingSymlinksInPath().path]
        )
        XCTAssertEqual(
            OCRDatabase.shared.searchMatches("unique receipt", in: directory).first?.extractedText,
            metadata.extractedText
        )
        XCTAssertEqual(
            OCRDatabase.shared.metadataSummaries(in: directory)[first.standardizedFileURL.resolvingSymlinksInPath().path],
            metadata.wordCount
        )
        XCTAssertTrue(
            OCRDatabase.shared.indexedPaths(in: directory).contains(
                first.standardizedFileURL.resolvingSymlinksInPath().path
            )
        )

        OCRDatabase.shared.moveMetadata(from: first, to: second)
        XCTAssertNil(OCRDatabase.shared.metadata(for: first))
        XCTAssertEqual(OCRDatabase.shared.metadata(for: second)?.wordCount, metadata.wordCount)

        OCRDatabase.shared.deleteMetadata(for: second)
        XCTAssertFalse(OCRDatabase.shared.contains(second))
    }

    func testLegacySidecarMigrationIsTransactionalAndRemovesSidecar() throws {
        let image = directory.appendingPathComponent("Legacy.png")
        let sidecar = directory.appendingPathComponent("Legacy.json")
        try Data([0]).write(to: image)
        let metadata = makeMetadata(text: "legacy migration text")
        try JSONEncoder().encode(metadata).write(to: sidecar)

        OCRDatabase.shared.migrateLegacySidecars(in: directory)

        XCTAssertFalse(FileManager.default.fileExists(atPath: sidecar.path))
        XCTAssertEqual(OCRDatabase.shared.metadata(for: image)?.extractedText, metadata.extractedText)
        XCTAssertEqual(OCRDatabase.shared.stats(in: directory).legacySidecarCount, 0)
    }

    private func makeMetadata(text: String) -> OCRProcessor.ScreenshotMetadata {
        OCRProcessor.ScreenshotMetadata(
            extractedText: text,
            wordCount: text.split(separator: " ").count,
            lineCount: 1,
            characterCount: text.count,
            width: 100,
            height: 80,
            processedAt: "2026-09-13T00:00:00Z"
        )
    }
}

final class SavedCaptureRegionTests: XCTestCase {
    func testRegionResolvesOnItsOriginalDisplay() throws {
        guard let screen = NSScreen.main,
              let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else {
            throw XCTSkip("No display is available in the test environment")
        }
        let bounds = CGDisplayBounds(number.uint32Value)
        let original = CGRect(
            x: bounds.minX + bounds.width * 0.1,
            y: bounds.minY + bounds.height * 0.2,
            width: bounds.width * 0.3,
            height: bounds.height * 0.4
        )
        let saved = try XCTUnwrap(SavedCaptureRegion(globalRect: original))
        let resolved = try XCTUnwrap(saved.resolvedRect())

        XCTAssertEqual(resolved.minX, original.minX, accuracy: 0.5)
        XCTAssertEqual(resolved.minY, original.minY, accuracy: 0.5)
        XCTAssertEqual(resolved.width, original.width, accuracy: 0.5)
        XCTAssertEqual(resolved.height, original.height, accuracy: 0.5)
    }
}
