import XCTest
@testable import CaptionCore

final class CaptionTests: XCTestCase {
    func testUnicodeAndPunctuationNamesRemainExact() {
        for name in ["Example, Alice", "Example Bob(Guest)", "示例乙（外部）", "أحمد علي"] {
            var ledger = CaptionLedger()
            ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: name, text: "好的。")]))
            XCTAssertEqual(ledger.entries.first?.speaker, name)
        }
        XCTAssertNotEqual(normalized("好的"), normalized("明白"))
    }
    func testDifferentSpeakersSameReplyAreBothRetained() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Yes"), .init(id: "2", speaker: "B", text: "Yes")]))
        XCTAssertEqual(ledger.entries.count, 2)
    }
    func testSameSpeakerCanRepeatInDistinctRows() {
        var ledger = CaptionLedger()
        let snapshot = CaptionSnapshot(window: "w", entries: [.init(id: "1", speaker: "A", text: "Yes"), .init(id: "2", speaker: "A", text: "Yes")])
        ledger.accept(snapshot); ledger.accept(snapshot)
        XCTAssertEqual(ledger.entries.count, 2)
    }
    func testEvolvingSentenceUpdatesItsOwnRow() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "We will ship"), .init(id: "2", speaker: "B", text: "Yes")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "We will ship on Friday.")]))
        XCTAssertEqual(ledger.entries.count, 2)
        XCTAssertEqual(ledger.entries[0].text, "We will ship on Friday.")
    }
    func testShorterRefreshDoesNotEraseFinishedSentence() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Complete sentence")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Complete")]))
        XCTAssertEqual(ledger.entries[0].text, "Complete sentence")
    }
    func testCorrectionsUpdateRatherThanDuplicate() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "We will deploy on Monday.")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "We will deploy on Sunday.")]))
        XCTAssertEqual(ledger.entries.count, 1)
        XCTAssertTrue(ledger.entries[0].text.contains("Sunday"))
    }
    func testRecycledRowStartsANewTurn() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Yes")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "B", text: "Yes")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "B", text: "No")]))
        XCTAssertEqual(ledger.entries.count, 3)
    }
    func testUnknownDoesNotInheritPreviousName() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Hi"), .init(id: "2", speaker: nil, text: "Hello")]))
        XCTAssertNil(ledger.entries[1].speaker)
    }
    func testLateNameFillsSameRow() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: nil, text: "Hello")]))
        ledger.accept(.init(window: "w", entries: [.init(id: "1", speaker: "A", text: "Hello")]))
        XCTAssertEqual(ledger.entries.count, 1); XCTAssertEqual(ledger.entries[0].speaker, "A")
    }
    func testAnotherWindowCannotReviseOldMeeting() {
        var ledger = CaptionLedger()
        ledger.accept(.init(window: "one", entries: [.init(id: "1", speaker: "A", text: "Hello")]))
        ledger.accept(.init(window: "two", entries: [.init(id: "1", speaker: "A", text: "Hello again")]))
        XCTAssertEqual(ledger.entries.count, 2)
    }
}

final class ParserTests: XCTestCase {
    func leaf(_ id: String, _ text: String, identifier: String = "") -> CaptionNode {
        .init(id, role: "AXStaticText", identifier: identifier, text: text)
    }
    func testStructuredRowsRetainEverySpeaker() {
        let tree = CaptionNode("captions", label: "实时字幕", children: [
            .init("r1", children: [leaf("n1", "Example, Alice"), leaf("t1", "Yes.")]),
            .init("r2", children: [leaf("n2", "示例乙（Guest）"), leaf("t2", "好的。")])])
        let result = CaptionParser.parse(tree)
        XCTAssertEqual(result.entries.map(\.speaker), ["Example, Alice", "示例乙（Guest）"])
        XCTAssertEqual(result.entries.map(\.text), ["Yes.", "好的。"])
    }
    func testFlatMacCaptionPairs() {
        let tree = CaptionNode("captions", label: "Live Captions", children: [leaf("n1", "A"), leaf("t1", "Yes."), leaf("n2", "B"), leaf("t2", "Yes.")])
        XCTAssertEqual(CaptionParser.parse(tree).entries.map(\.speaker), ["A", "B"])
    }
    func testExplicitNameWithSeveralTextSpans() {
        let tree = CaptionNode("captions", identifier: "closed-captions", children: [
            .init("row", children: [leaf("n", "A", identifier: "speaker-name"), leaf("t1", "Hello"), leaf("t2", "everyone")])])
        XCTAssertEqual(CaptionParser.parse(tree).entries.first?.text, "Hello everyone")
    }
    func testChatOutsideCaptionPaneNeverEntersTranscript() {
        let tree = CaptionNode("window", children: [
            .init("chat", label: "Chat", children: [leaf("private", "Synthetic private chat text")]),
            .init("captions", label: "Live Captions", children: [leaf("n", "A"), leaf("t", "Hello")])])
        let parsed = CaptionParser.parse(tree)
        XCTAssertEqual(parsed.entries.count, 1); XCTAssertEqual(parsed.entries[0].text, "Hello")
    }
    func testEnableCaptionButtonIsNotCaptionPane() {
        let tree = CaptionNode("button", role: "AXButton", label: "Live Captions", children: [leaf("1", "A"), leaf("2", "Hello")])
        XCTAssertTrue(CaptionParser.parse(tree).entries.isEmpty)
    }
    func testOddFlatRunDoesNotShiftSpeakerAttribution() {
        let tree = CaptionNode("captions", label: "Live Captions", children: [leaf("1", "A"), leaf("2", "Hello"), leaf("3", "Unlabelled text")])
        XCTAssertTrue(CaptionParser.parse(tree).entries.isEmpty)
        XCTAssertTrue(CaptionParser.parse(tree).ambiguous)
    }
    func testSemanticBodyWithoutNameIsExplicitlyUnknown() {
        let tree = CaptionNode("captions", label: "Live Captions", children: [leaf("1", "Hello", identifier: "caption-text")])
        let result = CaptionParser.parse(tree)
        XCTAssertEqual(result.entries.count, 1); XCTAssertNil(result.entries[0].speaker)
    }
    func testTranscriptRecapIsNotALiveCaptionRegion() {
        let tree = CaptionNode("recap", label: "Transcript", children: [leaf("1", "A"), leaf("2", "Old meeting")])
        XCTAssertTrue(CaptionParser.parse(tree).entries.isEmpty)
    }
    func testTwoUnnamedSemanticBodiesAreNotMistakenForNameAndText() {
        let tree = CaptionNode("captions", label: "Live Captions", children: [
            leaf("1", "Hello", identifier: "caption-text"), leaf("2", "Good morning", identifier: "caption-text")])
        let result = CaptionParser.parse(tree)
        XCTAssertEqual(result.entries.count, 2)
        XCTAssertTrue(result.entries.allSatisfy { $0.speaker == nil })
    }
    func testMetadataDoesNotCreateExtraCaption() {
        let tree = CaptionNode("captions", label: "Live Captions", children: [leaf("clock", "12:34"), leaf("1", "A"), leaf("2", "Hello")])
        XCTAssertEqual(CaptionParser.parse(tree).entries.count, 1)
    }
}
