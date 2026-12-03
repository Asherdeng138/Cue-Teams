import AppKit
import SwiftUI
import CaptionCore

@main
struct Launcher {
    static func main() {
        if CommandLine.arguments.contains("--self-test") {
            do { try runSelfTest(); print("Cue Teams macOS self-test passed"); exit(0) }
            catch { fputs("Self-test failed: \(error)\n", stderr); exit(1) }
        }
        CueTeamsApplication.main()
    }
}

struct CueTeamsApplication: App {
    @StateObject private var model = MeetingModel(demo: CommandLine.arguments.contains("--preview"))
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    var body: some Scene {
        WindowGroup("Cue Teams") {
            MainView(model: model)
                .onAppear { delegate.model = model; NSApp.setActivationPolicy(.regular); schedulePreview() }
        }
        .defaultSize(width: 1080, height: 780)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button(model.tr("新建项目", "New Project")) { model.newProject() }.keyboardShortcut("n")
                Button(model.tr("保存并关闭项目", "Save and Close Project")) { _ = model.closeProject() }
                    .keyboardShortcut("w", modifiers: [.command, .shift]).disabled(!model.projectOpen)
            }
            CommandGroup(replacing: .saveItem) {
                Button(model.tr("保存项目", "Save Project")) { model.saveProject() }.keyboardShortcut("s").disabled(!model.projectOpen)
                Button(model.tr("导出 TXT 副本…", "Export TXT Copy…")) { model.exportCopy() }
                    .keyboardShortcut("s", modifiers: [.command, .shift]).disabled(model.transcript.isEmpty)
            }
        }
    }
    private func schedulePreview() {
        guard let flag = CommandLine.arguments.firstIndex(of: "--preview"), CommandLine.arguments.count > flag + 1 else { return }
        let path = CommandLine.arguments[flag + 1]
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            guard let content = NSApp.windows.first(where: { $0.isVisible })?.contentView,
                  let bitmap = content.bitmapImageRepForCachingDisplay(in: content.bounds) else { exit(2) }
            content.cacheDisplay(in: content.bounds, to: bitmap)
            do { try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path)); exit(0) }
            catch { exit(2) }
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    weak var model: MeetingModel?
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        model?.closeProject() == false ? .terminateCancel : .terminateNow
    }
}

struct WindowGuard: NSViewRepresentable {
    let model: MeetingModel
    func makeCoordinator() -> Coordinator { Coordinator(model) }
    func makeNSView(context: Context) -> GuardView {
        let view = GuardView()
        view.coordinator = context.coordinator
        return view
    }
    func updateNSView(_ nsView: GuardView, context: Context) {
        nsView.coordinator = context.coordinator
        nsView.window?.delegate = context.coordinator
    }
    final class GuardView: NSView {
        var coordinator: Coordinator?
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.delegate = coordinator
        }
    }
    final class Coordinator: NSObject, NSWindowDelegate {
        let model: MeetingModel
        init(_ model: MeetingModel) { self.model = model }
        func windowShouldClose(_ sender: NSWindow) -> Bool { model.closeProject() }
    }
}

struct MainView: View {
    @ObservedObject var model: MeetingModel
    var body: some View {
        VStack(spacing: 16) {
            header
            if !model.trusted && !model.demo { permissionCard }
            settingsCard
            transcriptCard
            HStack {
                Text(model.statusText).foregroundStyle(model.statusColor).lineLimit(2)
                Spacer(minLength: 12)
                Text("\(model.captionCount) " + model.tr("条字幕 · 本地保存", "captions · saved locally")).foregroundStyle(.secondary)
            }.font(.caption)
        }
        .padding(24)
        .frame(minWidth: 900, minHeight: 700)
        .background(Color(nsColor: .windowBackgroundColor))
        .background(WindowGuard(model: model))
        .onAppear { if !model.demo { model.refreshWindows() } }
        .alert(model.tr("操作失败", "Operation Failed"), isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button(model.tr("知道了", "OK")) { model.errorMessage = nil }
        } message: { Text(model.errorMessage ?? "") }
    }
    private var header: some View {
        HStack(spacing: 14) {
            Image(systemName: "captions.bubble.fill").font(.system(size: 34)).foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(model.tr("Teams 字幕", "Teams Captions")).font(.system(size: 28, weight: .bold, design: .rounded))
                Text(model.tr("保存 Teams 原生字幕，让对话自然归档。", "Keep Teams' own captions, with speaker labels.")).foregroundStyle(.secondary)
            }
            Spacer()
            Picker("Language", selection: $model.language) { Text("中文").tag("zh"); Text("English").tag("en") }
                .labelsHidden().frame(width: 105)
            Button(model.recording ? model.tr("停止保存字幕", "Stop Saving") : model.tr("开始保存字幕", "Start Saving")) { model.toggleCapture() }
                .buttonStyle(.borderedProminent).controlSize(.large).disabled(!model.projectOpen || model.demo)
        }
    }
    private var permissionCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "hand.raised.fill").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 3) {
                Text(model.tr("首次使用：允许辅助功能访问", "First run: allow Accessibility access")).fontWeight(.semibold)
                Text(model.tr("系统设置 → 隐私与安全性 → 辅助功能，启用 Cue Teams，然后点“重新检查”。", "System Settings → Privacy & Security → Accessibility: enable Cue Teams, then recheck."))
                    .font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            Button(model.tr("申请权限", "Request Access")) { model.requestPermission() }
            Button(model.tr("系统设置", "Open Settings")) { model.openAccessibilitySettings() }
            Button(model.tr("重新检查", "Recheck")) { model.refreshPermission(); model.refreshWindows() }
        }.padding(14).background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 14))
    }
    private var settingsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.tr("保存设置", "Save Settings")).font(.headline)
                Spacer()
                Button(model.tr("打开文件夹", "Open Folder")) { model.openFolder() }
                Button(model.tr("应用更改", "Apply Changes")) { _ = model.applySettings() }.disabled(!model.projectOpen)
            }
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.tr("会议 / 文件名", "Meeting / File Name")).font(.caption).foregroundStyle(.secondary)
                    TextField(model.tr("会议名称", "Meeting name"), text: $model.name).textFieldStyle(.roundedBorder).disabled(!model.projectOpen)
                }.frame(maxWidth: .infinity)
                VStack(alignment: .leading, spacing: 6) {
                    Text(model.tr("保存位置", "Save Folder")).font(.caption).foregroundStyle(.secondary)
                    HStack {
                        TextField("Folder", text: $model.folderPath).textFieldStyle(.roundedBorder).disabled(!model.projectOpen)
                        Button(model.tr("选择…", "Choose…")) { model.chooseFolder() }.disabled(!model.projectOpen)
                    }
                }.frame(maxWidth: .infinity)
            }
            Text(model.outputPreview).font(.caption).foregroundStyle(.secondary).lineLimit(2).textSelection(.enabled)
            Text(model.hasPendingSettings ? model.tr("有未应用的更改。点击“应用更改”后另存到新位置，原文件保留。", "Unapplied changes. Apply to save a copy at the new location; previous files are retained.") :
                    model.tr("自动保存 TXT + JSON；重名时加序号。更改目录后，旧文件保留。", "TXT + JSON autosave; existing names receive a suffix. Previous files stay in place."))
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Text(model.tr("会议窗口", "Meeting Window")).font(.caption).foregroundStyle(.secondary)
                Picker("Window", selection: $model.selectedWindow) {
                    Text(model.tr("自动选择正在开会的窗口", "Automatically select a live meeting")).tag("")
                    ForEach(model.windows) { Text($0.title).tag($0.id) }
                }.labelsHidden().disabled(model.recording)
                Button(model.tr("刷新", "Refresh")) { model.refreshWindows() }
                Button(model.tr("读取诊断", "Diagnostics")) { model.showDiagnostic() }
            }
        }.padding(18).background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 18))
    }
    private var transcriptCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(model.tr("实时字幕", "Live Transcript")).font(.headline)
                Spacer()
                Button(model.tr("新建项目", "New Project")) { model.newProject() }
                Button(model.tr("保存并关闭项目", "Save and Close Project")) { _ = model.closeProject() }.disabled(!model.projectOpen)
                Button(model.tr("导出副本…", "Export Copy…")) { model.exportCopy() }.disabled(model.transcript.isEmpty)
            }
            ZStack {
                TextEditor(text: Binding(get: { model.transcript }, set: { model.editTranscript($0) }))
                    .font(.system(size: 14)).scrollContentBackground(.hidden).disabled(!model.projectOpen || model.demo)
                if model.transcript.isEmpty {
                    VStack(spacing: 9) {
                        Text(model.projectOpen ? model.tr("等待第一条字幕", "Waiting for the first caption") : model.tr("项目已关闭", "Project closed")).font(.title3.weight(.semibold))
                        Text(model.projectOpen ? model.tr("在 Teams 中开启实时字幕，再点击“开始保存字幕”。", "Enable Teams live captions, then click Start Saving.") :
                                model.tr("点击“新建项目”，在同一窗口记录下一场会议。", "Choose New Project to record the next meeting in this window."))
                            .foregroundStyle(.secondary)
                    }.allowsHitTesting(false)
                }
            }.frame(minHeight: 160)
        }.padding(18).background(Color(nsColor: .textBackgroundColor), in: RoundedRectangle(cornerRadius: 18))
    }
}
