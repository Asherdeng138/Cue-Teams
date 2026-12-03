import Foundation

public struct Caption: Codable, Equatable, Identifiable {
    public var id: String
    public var speaker: String?
    public var text: String
    public init(id: String, speaker: String?, text: String) {
        self.id = id; self.speaker = speaker; self.text = text
    }
    public var displayName: String { speaker ?? "未识别发言人 / Unknown speaker" }
}

public struct CaptionSnapshot: Equatable {
    public var window: String
    public var entries: [Caption]
    public init(window: String, entries: [Caption]) { self.window = window; self.entries = entries }
}

public func normalized(_ value: String) -> String {
    let folded = value.precomposedStringWithCompatibilityMapping.lowercased()
    let scalars = folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? String($0) : " " }.joined()
    return scalars.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
}

private func revises(_ old: Caption, _ new: Caption) -> Bool {
    guard old.speaker == new.speaker || (old.speaker == nil && new.speaker != nil) else { return false }
    let a = normalized(old.text), b = normalized(new.text)
    if a == b || a.hasPrefix(b) || b.hasPrefix(a) { return true }
    guard a.count >= 16, b.count >= 16, max(a.count, b.count) <= 512 else { return false }
    let x = Array(a), y = Array(b)
    var previous = Array(0...y.count)
    for (i, lhs) in x.enumerated() {
        var current = [i + 1]
        for (j, rhs) in y.enumerated() {
            current.append(min(current[j] + 1, previous[j + 1] + 1, previous[j] + (lhs == rhs ? 0 : 1)))
        }
        previous = current
    }
    return Double(previous[y.count]) / Double(max(x.count, y.count)) <= 0.18
}

public struct CaptionLedger {
    public private(set) var entries: [Caption] = []
    private var active: [String: Int] = [:]
    private var lastWindow = ""
    public init() {}

    @discardableResult public mutating func accept(_ snapshot: CaptionSnapshot) -> Bool {
        if lastWindow != snapshot.window { active.removeAll(); lastWindow = snapshot.window }
        var changed = false
        for item in snapshot.entries where !item.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            if !item.id.isEmpty, let index = active[item.id], revises(entries[index], item) {
                let old = entries[index]
                if old == item { continue }
                let before = normalized(old.text), after = normalized(item.text)
                if before != after && before.hasPrefix(after) { continue }
                entries[index] = item; changed = true
            } else {
                if !item.id.isEmpty { active[item.id] = entries.count }
                entries.append(item); changed = true
            }
        }
        return changed
    }
    public var rendered: String { entries.map { "\($0.displayName): \($0.text)" }.joined(separator: "\n\n") }
}

/// A platform-neutral representation of a scoped accessibility tree, for regression fixtures.
public struct CaptionNode: Codable, Equatable {
    public var id: String
    public var role: String
    public var label: String
    public var identifier: String
    public var text: String
    public var children: [CaptionNode]
    public init(_ id: String, role: String = "AXGroup", label: String = "", identifier: String = "",
                text: String = "", children: [CaptionNode] = []) {
        self.id = id; self.role = role; self.label = label; self.identifier = identifier
        self.text = text; self.children = children
    }
    public var flattened: [CaptionNode] { [self] + children.flatMap { $0.flattened } }
}

public struct CaptionParseResult {
    public var entries: [Caption]
    public var regionCount: Int
    public var ambiguous: Bool
}

public enum CaptionParser {
    private static let containers: Set<String> = ["AXGroup", "AXScrollArea", "AXList", "AXOutline", "AXWebArea"]
    private static func matches(_ text: String, _ pattern: String) -> Bool {
        text.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }
    public static func isRegion(_ node: CaptionNode) -> Bool {
        guard containers.contains(node.role) else { return false }
        // Only live-caption regions; never treat a transcript/recap or arbitrary chat as captions.
        return matches(node.identifier, "caption") ||
            matches(node.label, "^(live\\s+captions?|closed\\s+captions?|captions?|实时字幕|即時字幕|實時字幕|字幕|sous.titres en direct|subtítulos en directo)$")
    }
    private static func texts(_ node: CaptionNode) -> [CaptionNode] {
        node.flattened.filter {
            $0.role == "AXStaticText" && !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            !matches($0.text, "^\\d{1,2}:\\d{2}(?::\\d{2})?$|^(?:elapsed time|duration|已用时间|已用時間)\\s*\\d")
        }
    }
    private static func isSpeaker(_ node: CaptionNode) -> Bool {
        matches(node.identifier, "speaker.?name|display.?name|author.?name|caption.?name|caption.?speaker")
    }
    private static func isBody(_ node: CaptionNode) -> Bool {
        matches(node.identifier, "caption.?text|caption.?content|caption.?body|utterance.?text")
    }

    public static func parse(_ root: CaptionNode) -> CaptionParseResult {
        let regions = root.flattened.filter(isRegion)
        guard let scope = regions.enumerated().max(by: {
            let a = texts($0.element).count, b = texts($1.element).count
            return a == b ? $0.offset > $1.offset : a < b
        })?.element else { return .init(entries: [], regionCount: 0, ambiguous: false) }
        var entries: [(Int, Caption)] = []
        var used = Set<String>()
        let ordered = texts(scope)
        let order = Dictionary(ordered.enumerated().map { ($0.element.id, $0.offset) }, uniquingKeysWith: { a, _ in a })
        // Deepest structural rows first; one row's name must never spill into another row.
        for row in scope.flattened.reversed() where row.id != scope.id && containers.contains(row.role) {
            let leaves = texts(row)
            guard !leaves.isEmpty, !leaves.contains(where: { used.contains($0.id) }) else { continue }
            let names = row.flattened.filter { isSpeaker($0) && !texts($0).isEmpty }
            let leafNames = leaves.filter(isSpeaker)
            let name: CaptionNode?
            if leafNames.count == 1 { name = leafNames[0] }
            else if names.count == 1 { name = texts(names[0]).first }
            else if leaves.count == 2 && !isBody(leaves[0]) { name = leaves[0] }
            else { name = nil }
            guard let name else { continue }
            let nameIDs = Set(names.flatMap { texts($0).map(\.id) } + [name.id])
            let body = leaves.filter { !nameIDs.contains($0.id) }
            guard !body.isEmpty else { continue }
            entries.append((order[name.id] ?? 0, Caption(id: row.id, speaker: name.text.trimmingCharacters(in: .whitespacesAndNewlines),
                                                      text: body.map(\.text).joined(separator: " "))))
            used.formUnion(leaves.map(\.id))
        }
        // Some Teams versions expose a flat run of (display name, caption) pairs.
        // Only use this within a recognized caption container, and never shift an odd run.
        let remaining = ordered.filter { !used.contains($0.id) }
        var ambiguous = false
        let validPairs = remaining.count.isMultiple(of: 2) && stride(from: 0, to: remaining.count, by: 2).allSatisfy {
            !isBody(remaining[$0]) && !isSpeaker(remaining[$0 + 1])
        }
        if entries.isEmpty && !remaining.isEmpty && validPairs {
            for index in stride(from: 0, to: remaining.count, by: 2) {
                let who = remaining[index], body = remaining[index + 1]
                entries.append((index, Caption(id: who.id, speaker: who.text, text: body.text)))
                used.insert(who.id); used.insert(body.id)
            }
        }
        for leaf in ordered where !used.contains(leaf.id) {
            if isBody(leaf) {
                entries.append((order[leaf.id] ?? 0, Caption(id: leaf.id, speaker: nil, text: leaf.text)))
                used.insert(leaf.id)
            } else { ambiguous = true }
        }
        return .init(entries: entries.sorted { $0.0 < $1.0 }.map(\.1), regionCount: regions.count, ambiguous: ambiguous)
    }
}
