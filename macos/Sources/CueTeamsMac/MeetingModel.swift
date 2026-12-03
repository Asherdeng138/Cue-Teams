import AppKit
import SwiftUI
import CaptionCore

final class MeetingModel: ObservableObject {
    @Published var name: String
    @Published var folderPath: String
    @Published var transcript = ""
    @Published var selectedWindow = ""
    @Published var windows: [MeetingWindow] = []
    @Published var recording = false
    @Published var projectOpen = true
    @Published var trusted = TeamsReader.isTrusted
    @Published var captionCount = 0
    @Published var peopleCount = 0
    @Published var unknownCount = 0
    @Published var state = "ready"
    @Published var errorMessage: String?
    @Published var diagnostic = "No scan yet. Diagnostics do not contain caption text or participant names."
    @Published var language: String {
        didSet { preferences.set(language, forKey: "interfaceLanguage") }
    }
    private let preferences: UserDefaults
    private(set) var session: ProjectSession
    private let reader = TeamsReader()
    private let queue = DispatchQueue(label: "local.cueteams.mac.caption-reader")
    private var timer: Timer?
    private var busy = false
    private var editSave: DispatchWorkItem?
    private var lastChange = Date.distantPast
    let demo: Bool

    init(demo: Bool = false, initialFolder: URL? = nil, preferences: UserDefaults = .standard) {
        self.demo = demo
        self.preferences = preferences
        language = preferences.string(forKey: "interfaceLanguage") ??
            (Locale.preferredLanguages.first?.hasPrefix("zh") == true ? "zh" : "en")
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let saved = preferences.string(forKey: "saveDirectory")
        let folder = initialFolder ?? (demo ? FileManager.default.temporaryDirectory.appendingPathComponent("CueTeamsDemo") :
            (saved.map { URL(fileURLWithPath: $0, isDirectory: true) } ?? documents.appendingPathComponent("Cue Teams/Recordings")))
        session = ProjectSession(folder: folder)
        name = session.fileName; folderPath = folder.path
        if demo {
            name = "示例会议 · Example meeting"
            transcript = "Example Alice: The implementation is ready for review.\n\n示例乙: 我会确认测试结果，并整理后续行动项。\n\nExample Alice: Let's save this meeting and create the next project."
            state = "demo"
        }
    }
    func tr(_ zh: String, _ en: String) -> String { language == "zh" ? zh : en }
    var outputPreview: String {
        if !projectOpen { return tr("当前没有打开的项目。", "No project is open.") }
        if let stem = session.stem { return ProjectFiles.file(stem, ".txt").path }
        return (try? ProjectFiles.destination(folder: URL(fileURLWithPath: folderPath), name: name)).map { ProjectFiles.file($0, ".txt").path } ?? tr("请检查文件名与保存目录。", "Check the file name and save folder.")
    }
    var hasPendingSettings: Bool { projectOpen && (name != session.fileName || folderPath != session.folder.path) }
    var statusText: String {
        switch state {
        case "closed": return tr("项目已关闭，可新建下一场会议。", "Project closed. Create a new project for the next meeting.")
        case "waiting": return tr("等待字幕：请确认 Teams 已显示实时字幕。", "Waiting for captions. Check that Teams is showing live captions.")
        case "saved": return tr("已保存 \(captionCount) 条字幕 · \(peopleCount) 位发言人 · \(unknownCount) 条姓名未知", "Saved \(captionCount) captions · \(peopleCount) speakers · \(unknownCount) without names")
        case "quiet": return tr("已保存 \(captionCount) 条字幕，等待发言。", "Saved \(captionCount) captions; waiting for speech.")
        case "permission": return tr("需要辅助功能权限。", "Accessibility permission is required.")
        case "error": return tr("操作失败，当前内容已保留。请查看错误详情。", "Operation failed. Current content was retained; see error details.")
        case "stopped": return tr("已停止，字幕已保存。", "Stopped. Transcript saved.")
        case "demo": return tr("界面预览：示例内容，未连接会议。", "UI preview: synthetic content; no meeting is connected.")
        default: return tr("就绪：在 Teams 开启实时字幕后开始保存。", "Ready. Enable Teams live captions, then start saving.")
        }
    }
    var statusColor: Color { state == "error" ? .red : (state == "saved" ? .green : (recording || state == "permission" ? .orange : .secondary)) }
    private func sync(settings: Bool = false) {
        transcript = session.transcript
        if settings { name = session.fileName; folderPath = session.folder.path }
        projectOpen = session.isOpen; recording = session.isRecording; captionCount = session.ledger.entries.count
        peopleCount = Set(session.ledger.entries.compactMap(\.speaker)).count
        unknownCount = session.ledger.entries.filter { $0.speaker == nil }.count
    }
    private func fail(_ error: Error) {
        let changed = state != "error" || diagnostic != error.localizedDescription
        state = error is ReaderFailure && !TeamsReader.isTrusted ? "permission" : "error"
        diagnostic = error.localizedDescription
        if changed { errorMessage = error.localizedDescription }
        recording = session.isRecording
        // Preserve text even if acceptance mutated the ledger before a write failed.
        transcript = session.transcript; captionCount = session.ledger.entries.count
    }
    func refreshPermission() { trusted = TeamsReader.isTrusted }
    func requestPermission() { TeamsReader.requestPermission(); refreshPermission() }
    func openAccessibilitySettings() {
        NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!)
    }
    func refreshWindows() {
        refreshPermission()
        guard trusted else { return }
        queue.async { [weak self] in
            guard let self else { return }
            do {
                let values = try self.reader.listWindows()
                DispatchQueue.main.async {
                    self.windows = values
                    if !self.selectedWindow.isEmpty && !values.contains(where: { $0.id == self.selectedWindow }) { self.selectedWindow = "" }
                }
            } catch { DispatchQueue.main.async { self.diagnostic = error.localizedDescription } }
        }
    }
    func chooseFolder() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = true; panel.canChooseFiles = false
        panel.canCreateDirectories = true; panel.allowsMultipleSelection = false
        panel.directoryURL = URL(fileURLWithPath: folderPath, isDirectory: true)
        if panel.runModal() == .OK, let url = panel.url { folderPath = url.path }
    }
    @discardableResult func applySettings() -> Bool {
        do {
            guard folderPath.hasPrefix("/") else { throw ProjectError.invalidDirectory }
            try session.apply(folder: URL(fileURLWithPath: folderPath, isDirectory: true), name: name)
            if !demo { preferences.set(session.folder.path, forKey: "saveDirectory") }
            sync(settings: true); return true
        } catch { fail(error); return false }
    }
    func toggleCapture() {
        if recording { stopCapture(); return }
        refreshPermission()
        guard trusted else { state = "permission"; requestPermission(); return }
        guard applySettings() else { return }
        do { try session.start() } catch { fail(error); return }
        recording = true; state = "waiting"
        timer?.invalidate(); timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in self?.poll() }
        poll()
    }
    private func poll() {
        guard recording, !busy else { return }
        busy = true
        let generation = session.generation, selected = selectedWindow
        queue.async { [weak self] in
            guard let self else { return }
            let result = Result { try self.reader.read(selectedID: selected) }
            DispatchQueue.main.async {
                self.busy = false
                guard self.session.generation == generation, self.recording else { return }
                switch result {
                case .success(.captions(let snapshot, let diagnostic)):
                    do {
                        let changed = try self.session.accept(snapshot, generation: generation)
                        if changed { self.lastChange = Date() }
                        self.sync(); self.diagnostic = diagnostic
                        self.state = Date().timeIntervalSince(self.lastChange) > 15 ? "quiet" : "saved"
                    } catch { self.fail(error) }
                case .success(.waiting(let detail)): self.diagnostic = detail; self.state = "waiting"
                case .failure(let error):
                    self.diagnostic = error.localizedDescription
                    self.state = TeamsReader.isTrusted ? "error" : "permission"
                    self.trusted = TeamsReader.isTrusted
                }
            }
        }
    }
    func editTranscript(_ value: String) {
        transcript = value; session.transcript = value
        editSave?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.saveProject() }
        editSave = work; DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }
    func saveProject() {
        editSave?.cancel(); editSave = nil
        if demo { return }
        do { try session.save(); sync(); state = recording ? "saved" : "stopped" } catch { fail(error) }
    }
    func stopCapture() {
        timer?.invalidate(); timer = nil; editSave?.cancel(); editSave = nil
        do { try session.stop(); sync(); state = "stopped" } catch { recording = false; fail(error) }
    }
    @discardableResult func closeProject() -> Bool {
        timer?.invalidate(); timer = nil; editSave?.cancel(); editSave = nil
        if demo { return true }
        do { try session.close(); sync(settings: true); state = "closed"; return true }
        catch { recording = false; fail(error); return false }
    }
    func newProject() {
        guard closeProject() else { return }
        do { try session.newProject(); sync(settings: true); state = "ready"; lastChange = .distantPast } catch { fail(error) }
    }
    func openFolder() {
        let url = session.stem?.deletingLastPathComponent() ?? URL(fileURLWithPath: folderPath, isDirectory: true)
        do { try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true); NSWorkspace.shared.open(url) }
        catch { fail(error) }
    }
    func exportCopy() {
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let panel = NSSavePanel(); panel.nameFieldStringValue = (session.stem?.lastPathComponent ?? "Teams-caption") + ".txt"
        panel.directoryURL = session.folder
        if panel.runModal() == .OK, let url = panel.url {
            do { try Data((transcript + "\n").utf8).write(to: url, options: .atomic) } catch { fail(error) }
        }
    }
    func showDiagnostic() {
        let alert = NSAlert(); alert.messageText = tr("读取诊断", "Reader diagnostic"); alert.informativeText = diagnostic; alert.runModal()
    }
}
