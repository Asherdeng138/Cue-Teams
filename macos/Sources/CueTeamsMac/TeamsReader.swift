import AppKit
import ApplicationServices
import CaptionCore

struct MeetingWindow: Identifiable, Equatable {
    var id: String
    var title: String
}

enum ReaderFailure: LocalizedError {
    case permission, scanLimit, unresponsive
    var errorDescription: String? {
        switch self {
        case .permission: return "请授权辅助功能，然后重新开始。 / Allow Accessibility access, then start again."
        case .scanLimit: return "Teams 辅助功能树超出扫描限制；请保持会议窗口展开。 / Teams accessibility scan exceeded its limit. Keep the meeting window restored."
        case .unresponsive: return "Teams 暂未响应辅助功能读取；本轮未保存新字幕。 / Teams did not respond to accessibility reading; no new captions saved this scan."
        }
    }
}

enum ReadOutcome {
    case captions(CaptionSnapshot, String)
    case waiting(String)
}

/// Owned by one serial queue. No audio, screenshots, AppleScript, or UI click actions.
final class TeamsReader {
    private var enabledPIDs = Set<pid_t>()
    static var isTrusted: Bool { AXIsProcessTrusted() }
    static func requestPermission() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
    }
    private func attribute(_ element: AXUIElement, _ key: String) throws -> CFTypeRef? {
        var value: CFTypeRef?
        let error = AXUIElementCopyAttributeValue(element, key as CFString, &value)
        if error == .cannotComplete { throw ReaderFailure.unresponsive }
        if error == .apiDisabled { throw ReaderFailure.permission }
        return error == .success ? value : nil
    }
    private func string(_ element: AXUIElement, _ key: String) throws -> String {
        let value = try attribute(element, key)
        if let text = value as? String { return text.trimmingCharacters(in: .whitespacesAndNewlines) }
        if let text = value as? NSAttributedString { return text.string.trimmingCharacters(in: .whitespacesAndNewlines) }
        return ""
    }
    private func childElements(_ element: AXUIElement, key: String = kAXChildrenAttribute) throws -> [AXUIElement] {
        try attribute(element, key) as? [AXUIElement] ?? []
    }
    private func apps() throws -> [(pid_t, AXUIElement)] {
        guard Self.isTrusted else { throw ReaderFailure.permission }
        let running = ["com.microsoft.teams2", "com.microsoft.teams"].flatMap {
            NSRunningApplication.runningApplications(withBundleIdentifier: $0)
        }
        return running.map { app in
            let root = AXUIElementCreateApplication(app.processIdentifier)
            AXUIElementSetMessagingTimeout(root, 0.35)
            if enabledPIDs.insert(app.processIdentifier).inserted {
                // Electron may not populate its accessibility tree until explicitly enabled.
                // This asks for an accessibility tree; it does not change meeting content.
                _ = AXUIElementSetAttributeValue(root, "AXManualAccessibility" as CFString, kCFBooleanTrue)
            }
            return (app.processIdentifier, root)
        }
    }
    private func windows() throws -> [(MeetingWindow, AXUIElement)] {
        var result: [(MeetingWindow, AXUIElement)] = []
        for (pid, app) in try apps() {
            for window in try childElements(app, key: kAXWindowsAttribute) {
                let key = "\(pid):\(CFHash(window))"
                let title = try string(window, kAXTitleAttribute)
                result.append((MeetingWindow(id: key, title: title.isEmpty ? "Teams · \(result.count + 1)" : title), window))
            }
        }
        return result
    }
    func listWindows() throws -> [MeetingWindow] { try windows().map(\.0) }

    private func tree(_ element: AXUIElement, depth: Int, count: inout Int, deadline: Date) throws -> CaptionNode {
        guard depth <= 70, count < 6000, Date() < deadline else { throw ReaderFailure.scanLimit }
        count += 1
        let role = try string(element, kAXRoleAttribute)
        let title = try string(element, kAXTitleAttribute)
        let description = try string(element, kAXDescriptionAttribute)
        let identifier = try string(element, "AXIdentifier") + " " + string(element, "AXDOMIdentifier")
        let value = role == "AXStaticText" ? try string(element, kAXValueAttribute) : ""
        let children = try childElements(element).map { try tree($0, depth: depth + 1, count: &count, deadline: deadline) }
        return CaptionNode("ax:\(CFHash(element))", role: role,
                           label: description.isEmpty ? title : description,
                           identifier: identifier,
                           text: role == "AXStaticText" ? (value.isEmpty ? (title.isEmpty ? description : title) : value) : "",
                           children: children)
    }
    private func liveMeeting(_ root: CaptionNode) -> Bool {
        root.flattened.contains { node in
            guard node.role == "AXButton" else { return false }
            let id = node.identifier.lowercased()
            let label = node.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return ["hangup", "hang-up", "hang.up", "leave-call", "leave-meeting", "call-end"].contains(where: id.contains) ||
                label.range(of: "^(leave|hang up|离开|離開|挂断|掛斷)(?:\\s*\\(|\\s+(?:call|meeting)|$)", options: .regularExpression) != nil
        }
    }
    func read(selectedID: String) throws -> ReadOutcome {
        let candidates = try windows().filter { selectedID.isEmpty || $0.0.id == selectedID }
        var regions = 0, ambiguous = false, scanned = 0, hadLiveWindow = false, failedWindows = 0
        for (window, element) in candidates {
            // Avoid entire chat/list windows when titles identify them explicitly.
            if window.title.range(of: "^(chat|聊天|calendar|日历|activity|活动)\\s*[|｜]", options: [.regularExpression, .caseInsensitive]) != nil { continue }
            var count = 0
            let root: CaptionNode
            do { root = try tree(element, depth: 0, count: &count, deadline: Date().addingTimeInterval(5)) }
            catch { failedWindows += 1; continue }
            scanned += count
            guard liveMeeting(root) else { continue }
            hadLiveWindow = true
            let parsed = CaptionParser.parse(root)
            regions += parsed.regionCount; ambiguous = ambiguous || parsed.ambiguous
            if !parsed.entries.isEmpty {
                return .captions(CaptionSnapshot(window: window.id, entries: parsed.entries),
                                 "Trusted=true; windows=\(candidates.count); nodes=\(scanned); regions=\(regions); rows=\(parsed.entries.count); ambiguous=\(ambiguous). Caption values and names are omitted from diagnostics.")
            }
        }
        return .waiting("Trusted=true; Teams windows=\(candidates.count); live meeting=\(hadLiveWindow); nodes=\(scanned); caption regions=\(regions); ambiguous=\(ambiguous); failed scans=\(failedWindows). Open live captions and keep the meeting window restored. A Teams layout that exposes no supported caption rows needs adaptation. No new captions saved.")
    }
}
