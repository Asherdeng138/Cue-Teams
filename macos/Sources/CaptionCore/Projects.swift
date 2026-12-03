import Foundation

public enum ProjectError: LocalizedError {
    case invalidName, invalidDirectory, closedProject
    public var errorDescription: String? {
        switch self {
        case .invalidName: return "文件名不能为空，或包含 / : 及控制字符。 / Enter a valid file name without / : or control characters."
        case .invalidDirectory: return "请选择绝对路径的可写文件夹。 / Choose a writable folder with an absolute path."
        case .closedProject: return "请先新建项目。 / Create a new project first."
        }
    }
}

public enum ProjectFiles {
    public static func cleanName(_ name: String) throws -> String {
        var result = name.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in [".txt", ".json"] where result.lowercased().hasSuffix(suffix) { result = String(result.dropLast(suffix.count)); break }
        guard !result.isEmpty, result != ".", result != "..", !result.contains("/"), !result.contains(":"),
              !result.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) }), result.utf8.count < 220 else {
            throw ProjectError.invalidName
        }
        return result
    }
    public static func file(_ stem: URL, _ suffix: String) -> URL { stem.deletingLastPathComponent().appendingPathComponent(stem.lastPathComponent + suffix) }
    public static func destination(folder: URL, name: String, active: URL? = nil) throws -> URL {
        guard folder.isFileURL, folder.path.hasPrefix("/") else { throw ProjectError.invalidDirectory }
        let name = try cleanName(name)
        var selected = folder.standardizedFileURL.appendingPathComponent(name)
        var number = 2
        while selected != active && [".txt", ".json"].contains(where: { FileManager.default.fileExists(atPath: file(selected, $0).path) }) {
            selected = folder.standardizedFileURL.appendingPathComponent(String(format: "%@_%02d", name, number)); number += 1
        }
        return selected
    }
    public static func checkWritable(_ folder: URL) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let probe = folder.appendingPathComponent(".cue-write-test-" + UUID().uuidString)
        try Data().write(to: probe, options: .withoutOverwriting)
        try FileManager.default.removeItem(at: probe)
    }
}

public struct SavedProject: Codable {
    public var version: String
    public var transcript: String
    public var captions: [Caption]
}

/// All project mutations happen serially on the UI thread; writes must succeed before clearing.
public final class ProjectSession {
    public static let version = "0.1.0-macos-preview.1"
    public private(set) var ledger = CaptionLedger()
    public var transcript = ""
    public var fileName: String
    public var folder: URL
    public private(set) var stem: URL?
    public private(set) var isOpen = true
    public private(set) var isRecording = false
    public private(set) var generation = 0
    public var hasContent: Bool { !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !ledger.entries.isEmpty }
    public init(folder: URL, fileName: String = ProjectSession.defaultName()) { self.folder = folder; self.fileName = fileName }
    public static func defaultName() -> String {
        let format = DateFormatter(); format.locale = Locale(identifier: "en_US_POSIX"); format.dateFormat = "yyyy-MM-dd_HH-mm-ss"
        return "Meeting_" + format.string(from: Date()) + "_" + UUID().uuidString.prefix(4)
    }

    public func apply(folder: URL, name: String) throws {
        guard isOpen else { throw ProjectError.closedProject }
        let next = try ProjectFiles.destination(folder: folder, name: name, active: stem)
        try ProjectFiles.checkWritable(next.deletingLastPathComponent())
        // Save the new copy before changing active settings. Existing files stay intact.
        if hasContent { try write(to: next) }
        self.folder = next.deletingLastPathComponent(); fileName = next.lastPathComponent; stem = next
    }
    public func start() throws {
        guard isOpen else { throw ProjectError.closedProject }
        if isRecording { return }
        if stem == nil { try apply(folder: folder, name: fileName) }
        generation += 1; isRecording = true
    }
    public func stop() throws { generation += 1; isRecording = false; try save() }

    @discardableResult public func accept(_ snapshot: CaptionSnapshot, generation expected: Int) throws -> Bool {
        guard isOpen, isRecording, generation == expected else { return false }
        let renderedBefore = ledger.rendered, previousCount = ledger.entries.count
        let manuallyEdited = transcript != renderedBefore
        let changed = ledger.accept(snapshot)
        if changed {
            if manuallyEdited {
                let added = ledger.entries.dropFirst(previousCount).map { "\($0.displayName): \($0.text)" }.joined(separator: "\n\n")
                if !added.isEmpty { transcript += (transcript.isEmpty ? "" : "\n\n") + added }
            } else { transcript = ledger.rendered }
        }
        // Retry a previous failed save even if this snapshot did not change.
        if hasContent { try save() }
        return changed
    }
    public func save() throws {
        guard hasContent else { return }
        guard isOpen else { throw ProjectError.closedProject }
        if stem == nil { try apply(folder: folder, name: fileName); return }
        try write(to: stem!)
    }
    private func write(to stem: URL) throws {
        try FileManager.default.createDirectory(at: stem.deletingLastPathComponent(), withIntermediateDirectories: true)
        let output = transcript.trimmingCharacters(in: .whitespacesAndNewlines) + "\n"
        let doc = SavedProject(version: Self.version, transcript: output, captions: ledger.entries)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Data(output.utf8).write(to: ProjectFiles.file(stem, ".txt"), options: .atomic)
        try encoder.encode(doc).write(to: ProjectFiles.file(stem, ".json"), options: .atomic)
    }
    public func close() throws {
        if !isOpen { return }
        try stop()
        ledger = CaptionLedger(); transcript = ""; stem = nil; fileName = ""; isOpen = false
    }
    public func newProject() throws {
        try close()
        fileName = Self.defaultName(); isOpen = true
    }
}
