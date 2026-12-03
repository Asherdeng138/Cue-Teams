import Foundation
import CaptionCore

private struct CheckFailure: Error { let message: String }
private func check(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckFailure(message: message) }
}

func runSelfTest() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("CueTeams-self-test-" + UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let project = ProjectSession(folder: root, fileName: "meeting.v1")
    try project.start()
    let firstGeneration = project.generation
    try project.accept(.init(window: "one", entries: [
        Caption(id: "a", speaker: "Example, Alice", text: "Yes."),
        Caption(id: "b", speaker: "示例乙（Guest）", text: "Yes.")]), generation: firstGeneration)
    guard let first = project.stem else { throw CheckFailure(message: "No output path") }
    try check(project.ledger.entries.count == 2, "Speaker identities lost")
    try project.apply(folder: root.appendingPathComponent("moved"), name: "renamed.v2")
    guard let moved = project.stem else { throw CheckFailure(message: "No moved output path") }
    let originalData = try Data(contentsOf: ProjectFiles.file(first, ".txt"))
    let movedData = try Data(contentsOf: ProjectFiles.file(moved, ".txt"))
    try check(originalData == movedData, "Save migration changed text")
    try project.close()
    try check(!project.isOpen && project.transcript.isEmpty, "Project not closed")
    try project.newProject(); try project.start()
    let stale = try project.accept(.init(window: "one", entries: [Caption(id: "a", speaker: "Old", text: "Stale")]), generation: firstGeneration)
    try check(!stale && project.ledger.entries.isEmpty, "Old generation entered a new project")
    try project.accept(.init(window: "one", entries: [Caption(id: "a", speaker: "Example Bob", text: "Different meeting")]), generation: project.generation)
    try check(project.ledger.entries.count == 1 && project.stem != moved, "Projects mixed")
    let saved = try JSONDecoder().decode(SavedProject.self, from: Data(contentsOf: ProjectFiles.file(project.stem!, ".json")))
    try check(saved.captions.count == 1 && saved.version == ProjectSession.version, "JSON export mismatch")
    try project.close()
    let captionTree = CaptionNode("region", label: "Live Captions", children: [
        CaptionNode("row", children: [CaptionNode("speaker", role: "AXStaticText", text: "Example, Alice"), CaptionNode("body", role: "AXStaticText", text: "Yes.")])])
    try check(CaptionParser.parse(captionTree).entries.first?.speaker == "Example, Alice", "Caption name pairing failed")
    // Exercise the actual GUI model without touching the user's preferences or meeting data.
    let suite = "local.cueteams.selftest." + UUID().uuidString
    let preferences = UserDefaults(suiteName: suite)!
    defer { preferences.removePersistentDomain(forName: suite) }
    let model = MeetingModel(initialFolder: root.appendingPathComponent("model"), preferences: preferences)
    model.name = "Model meeting"
    try check(model.applySettings(), "Model settings failed")
    try model.session.start()
    try model.session.accept(.init(window: "w", entries: [Caption(id: "a", speaker: "A", text: "Model content")]), generation: model.session.generation)
    model.name = "Pending name"
    model.folderPath = root.appendingPathComponent("pending").path
    model.saveProject()
    try check(model.name == "Pending name" && model.folderPath.hasSuffix("pending"), "Caption refresh erased pending settings")
    try check(model.closeProject() && !model.projectOpen && model.transcript.isEmpty, "Model project close failed")
    model.newProject()
    try check(model.projectOpen && !model.name.isEmpty && model.transcript.isEmpty, "Model new project failed")
}
