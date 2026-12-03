import XCTest
@testable import CaptionCore

final class ProjectTests: XCTestCase {
    var root: URL!
    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("CueTeams-test-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }
    override func tearDownWithError() throws { try FileManager.default.removeItem(at: root) }
    func record(_ session: ProjectSession) throws {
        try session.start()
        try session.accept(.init(window: "w", entries: [.init(id: "a", speaker: "Example Alice", text: "First meeting")]), generation: session.generation)
    }
    func testDotsUnicodeAndExtensions() throws {
        XCTAssertEqual(try ProjectFiles.cleanName("示例 v1.2.txt"), "示例 v1.2")
        XCTAssertEqual(ProjectFiles.file(root.appendingPathComponent("meeting.v1.2"), ".txt").lastPathComponent, "meeting.v1.2.txt")
    }
    func testInvalidFileNamesAreRejected() {
        for value in ["", " ", "..", "a/b", "a:b", "bad\nname"] { XCTAssertThrowsError(try ProjectFiles.cleanName(value)) }
    }
    func testNoSilentOverwriteOfExistingTXTOrJSON() throws {
        try Data("Original".utf8).write(to: root.appendingPathComponent("weekly.txt"))
        try Data("Original".utf8).write(to: root.appendingPathComponent("weekly_02.json"))
        XCTAssertEqual(try ProjectFiles.destination(folder: root, name: "weekly").lastPathComponent, "weekly_03")
    }
    func testTXTAndJSONContainExactSpeakerNames() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session)
        let saved = try JSONDecoder().decode(SavedProject.self, from: Data(contentsOf: root.appendingPathComponent("meeting.json")))
        XCTAssertEqual(saved.captions[0].speaker, "Example Alice")
        XCTAssertEqual(saved.transcript, try String(contentsOf: root.appendingPathComponent("meeting.txt"), encoding: .utf8))
    }
    func testSaveLocationMigrationKeepsOriginal() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session)
        let old = session.stem!
        try session.apply(folder: root.appendingPathComponent("new"), name: "meeting.v2")
        XCTAssertEqual(try Data(contentsOf: ProjectFiles.file(old, ".txt")), try Data(contentsOf: ProjectFiles.file(session.stem!, ".txt")))
    }
    func testFailedLocationChangeKeepsActiveProject() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session); let old = session.stem
        let blocked = root.appendingPathComponent("blocked"); try Data("File".utf8).write(to: blocked)
        XCTAssertThrowsError(try session.apply(folder: blocked, name: "new"))
        XCTAssertEqual(session.stem, old); XCTAssertTrue(session.hasContent)
    }
    func testCloseSavesEditsAndClearsOnlyAfterSuccess() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session); session.transcript += "\nManual correction"
        try session.close()
        XCTAssertFalse(session.isOpen); XCTAssertTrue(session.transcript.isEmpty)
        XCTAssertTrue(try String(contentsOf: root.appendingPathComponent("meeting.txt"), encoding: .utf8).contains("Manual correction"))
    }
    func testFailedCloseRetainsTextAndCanBeRescued() throws {
        let folder = root.appendingPathComponent("records")
        let session = ProjectSession(folder: folder, fileName: "meeting")
        try record(session)
        try FileManager.default.moveItem(at: folder, to: root.appendingPathComponent("detached"))
        try Data("Now a file".utf8).write(to: folder)
        XCTAssertThrowsError(try session.close())
        XCTAssertTrue(session.isOpen); XCTAssertTrue(session.hasContent); XCTAssertFalse(session.isRecording)
        try session.apply(folder: root.appendingPathComponent("rescued"), name: "rescued")
        try session.close()
        XCTAssertFalse(session.isOpen)
    }
    func testNewProjectDoesNotMixMeetingsOrLateResults() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session); let old = session.stem!, generation = session.generation
        try session.newProject(); try session.start()
        XCTAssertFalse(try session.accept(.init(window: "w", entries: [.init(id: "a", speaker: "Old", text: "Late")]), generation: generation))
        try session.accept(.init(window: "w", entries: [.init(id: "a", speaker: "B", text: "New meeting")]), generation: session.generation)
        XCTAssertEqual(session.ledger.entries.count, 1)
        XCTAssertFalse(try String(contentsOf: ProjectFiles.file(old, ".txt"), encoding: .utf8).contains("New meeting"))
        XCTAssertFalse(session.transcript.contains("First meeting"))
    }
    func testEmptyCloseCreatesNoFalseRecording() throws {
        let session = ProjectSession(folder: root)
        try session.close(); try session.close()
        XCTAssertTrue(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }
    func testStoppedProjectCanResumeWithoutNewFile() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session); let first = session.stem
        try session.stop(); try session.start()
        XCTAssertEqual(session.stem, first); XCTAssertEqual(session.ledger.entries.count, 1)
    }
    func testManualEditsSurviveNextCaption() throws {
        let session = ProjectSession(folder: root, fileName: "meeting")
        try record(session); session.transcript = "Edited first meeting note"
        try session.accept(.init(window: "w", entries: [.init(id: "b", speaker: "B", text: "New caption")]), generation: session.generation)
        XCTAssertTrue(session.transcript.hasPrefix("Edited first meeting note")); XCTAssertTrue(session.transcript.contains("New caption"))
    }
}
