import XCTest
@testable import ReLayoutCore

// The auto mode's typed-word run: what it buffers, when it ends, and which
// corrections the short-word rule lets through. Shared by macOS and Windows.
final class AutoRunTests: XCTestCase {

    private let noCyr: (Character) -> Bool = { _ in false }

    private func type(_ text: String, into run: inout AutoRun,
                      mapsToLetter: (Character) -> Bool = { _ in false }) -> [AutoRun.Event] {
        text.map { run.feed(String($0), mapsToLetter: mapsToLetter) }.filter { $0 != .none }
    }

    func testHotkeyStrokesFollowTheHotkeyTarget() {
        let k: [KeyStroke] = (1...3).map { KeyStroke(keyCode: $0, mods: 0) }
        var run = AutoRun()
        _ = run.feed("a", stroke: k[0], mapsToLetter: noCyr); _ = run.feed("b", stroke: k[1], mapsToLetter: noCyr)
        XCTAssertEqual(run.hotkeyStrokes, [k[0], k[1]])            // the word being typed
        _ = run.feed(" ", stroke: k[2], mapsToLetter: noCyr)
        XCTAssertTrue(run.hotkeyTarget == ("ab", 1))
        XCTAssertEqual(run.hotkeyStrokes, [k[0], k[1]])            // the word before the spaces
        run.remember("xy")
        XCTAssertEqual(run.hotkeyStrokes, [])                     // a remembered text: unknown keys
    }

    func testEndedKeepsTheStrokesOfTheWordThroughEdits() {
        let k: [KeyStroke] = (1...5).map { KeyStroke(keyCode: $0, mods: 0) }
        var run = AutoRun()
        _ = run.feed("a", stroke: k[0], mapsToLetter: noCyr)
        _ = run.feed("b", stroke: k[1], mapsToLetter: noCyr)
        run.backspace(wide: false)
        _ = run.feed("c", stroke: k[2], mapsToLetter: noCyr)
        _ = run.feed(",", stroke: k[3], mapsToLetter: noCyr)
        XCTAssertEqual(run.feed(" ", stroke: k[4], mapsToLetter: noCyr), .boundary(word: "ac", trail: ","))
        XCTAssertEqual(run.ended, [k[0], k[2], k[3]])
        _ = run.feed(" ", stroke: k[4], mapsToLetter: noCyr)   // a second space ends no word
        XCTAssertEqual(run.ended, [k[0], k[2], k[3]])
        run.backspace(wide: false); run.backspace(wide: false)   // rejoined: the strokes come back
        _ = run.feed("\r", mapsToLetter: noCyr)
        XCTAssertEqual(run.ended, [k[0], k[2], k[3]])
        _ = run.feed("x", mapsToLetter: noCyr)   // a key the platform knows no stroke for
        _ = run.feed(" ", mapsToLetter: noCyr)
        XCTAssertEqual(run.ended, [nil])
    }

    func testSpaceEndsAWordAndKeepsThePreviousOne() {
        var run = AutoRun()
        XCTAssertEqual(type("ghbdtn ", into: &run), [.boundary(word: "ghbdtn", trail: "")])
        XCTAssertEqual(run.word, "")
    }

    func testHotkeyTargetSurvivesSpacesUntilTheNextKey() {
        var run = AutoRun()
        _ = type("ghbdtn", into: &run)
        XCTAssertTrue(run.hotkeyTarget == ("ghbdtn", 0))
        _ = type("?  ", into: &run)
        XCTAssertTrue(run.hotkeyTarget == ("ghbdtn?", 2))
        _ = type("v", into: &run)
        XCTAssertTrue(run.hotkeyTarget == ("v", 0))
        _ = type(" \t", into: &run)
        XCTAssertTrue(run.hotkeyTarget == ("", 0))
    }

    func testAnAmbiguousWordWaitsForANeighbour() {
        // "рук" / "her": alone it stays; the next wrong-layout word takes it along.
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "рук", out: "her", script: .latin, ambiguous: true))
        XCTAssertEqual(run.plan(raw: "ыщт", out: "son", script: .latin),
                       AutoRun.Fix(erase: 7, text: "her son", original: "рук ыщт"))
        // After a committed conversion of the same script it is fixed at once.
        XCTAssertEqual(run.plan(raw: "рук", out: "her", script: .latin, ambiguous: true),
                       AutoRun.Fix(erase: 3, text: "her", original: "рук"))
        // A neighbour of the other script does not count.
        run.noCandidate()
        XCTAssertNil(run.plan(raw: "рук", out: "her", script: .latin, ambiguous: true))
        XCTAssertNil(run.plan(raw: "ghb", out: "при", script: .cyrillic, ambiguous: true))
        // A learned verdict converts it alone.
        run.noCandidate()
        XCTAssertNotNil(run.plan(raw: "рук", out: "her", script: .latin, trusted: true, ambiguous: true))
    }

    func testAnOverlongRunIsDroppedWholeNotCut() {
        var run = AutoRun()
        _ = type(String(repeating: "a", count: 70), into: &run)
        XCTAssertEqual(run.word, "")
        XCTAssertEqual(type(" ", into: &run), [.boundary(word: "", trail: "")])
        _ = type("ghbdtn", into: &run)
        XCTAssertEqual(run.word, "ghbdtn")   // the next word is read again
    }

    func testTabBreaksTheShortWordChain() {
        // "d", Tab to the next field, "ljhjut": the fix must not erase across the Tab.
        var run = AutoRun()
        _ = type("d\t", into: &run)
        XCTAssertNil(run.plan(raw: "d", out: "в", script: .cyrillic))
        _ = type("ljhjut ", into: &run)
        XCTAssertEqual(run.plan(raw: "ljhjut", out: "дорогу", script: .cyrillic),
                       AutoRun.Fix(erase: 6, text: "дорогу", original: "ljhjut"))
    }

    func testBackspacingTheSpacesRejoinsTheWord() {
        var run = AutoRun()
        _ = type("ghbdtn  ", into: &run)
        run.backspace(wide: false)
        XCTAssertTrue(run.hotkeyTarget == ("ghbdtn", 1))
        run.backspace(wide: false)
        XCTAssertEqual(run.word, "ghbdtn")
        XCTAssertNil(run.previous)
    }

    func testAFixedWordIsNoLongerTheHotkeyTarget() {
        var run = AutoRun()
        _ = type("ghbdtn ", into: &run)
        XCTAssertNotNil(run.plan(raw: "ghbdtn", out: "привет", script: .cyrillic))
        XCTAssertTrue(run.hotkeyTarget == ("", 0))
    }

    func testPunctuationTrailsTheWord() {
        var run = AutoRun()
        XCTAssertEqual(type("ltkfq? ", into: &run), [.boundary(word: "ltkfq", trail: "?")])
    }

    func testALetterAfterTheTrailStartsANewRun() {
        var run = AutoRun()
        _ = type("a?b", into: &run)
        XCTAssertEqual(run.word, "b")
        XCTAssertEqual(run.trail, "")
    }

    func testMappedPunctuationIsWordMaterial() {
        var run = AutoRun()
        let comma: (Character) -> Bool = { $0 == "," }
        XCTAssertEqual(type(",skj ", into: &run, mapsToLetter: comma), [.boundary(word: ",skj", trail: "")])
    }

    func testDigitEndsTheRun() {
        var run = AutoRun()
        _ = type("abc1", into: &run)
        XCTAssertEqual(run.word, "")
    }

    func testAKeyThatTypesNothingKeepsTheRun() {
        var run = AutoRun()
        _ = type("ghj", into: &run)
        XCTAssertEqual(run.feed("", mapsToLetter: noCyr), .none)
        XCTAssertEqual(run.word, "ghj")
    }

    func testReturnEndsTheRunAndDropsThePreviousWord() {
        var run = AutoRun()
        _ = run.plan(raw: "d", out: "в", script: .cyrillic)
        XCTAssertEqual(type("ghbdtn\r", into: &run), [.enter(word: "ghbdtn", trail: "")])
        XCTAssertNil(run.previous)
    }

    func testBackspaceEditsTheWord() {
        var run = AutoRun()
        _ = type("ghbx", into: &run)
        run.backspace(wide: false)
        XCTAssertEqual(run.word, "ghb")
        _ = type("?", into: &run)
        run.backspace(wide: false)
        XCTAssertEqual(run.trail, "")
        XCTAssertEqual(run.word, "ghb")
    }

    func testWideBackspaceEndsTheRun() {
        var run = AutoRun()
        _ = type("ghb", into: &run)
        run.backspace(wide: true)
        XCTAssertEqual(run.word, "")
    }

    func testRememberedTextIsTheHotkeyTargetUntilAKey() {
        var run = AutoRun()
        run.remember("ghbdtn vbh")
        XCTAssertEqual(run.hotkeyTarget.text, "ghbdtn vbh")
        XCTAssertEqual(run.hotkeyTarget.spaces, 0)
        _ = type(" ", into: &run)
        XCTAssertEqual(run.hotkeyTarget.spaces, 1)
        _ = type("a", into: &run)
        XCTAssertEqual(run.hotkeyTarget.text, "a")
    }

    func testLongWordIsFixedAlone() {
        var run = AutoRun()
        XCTAssertEqual(run.plan(raw: "ghbdtn", out: "привет", script: .cyrillic),
                       AutoRun.Fix(erase: 6, text: "привет", original: "ghbdtn"))
    }

    func testShortWordWaitsThenJoinsTheNextLongOne() {
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "d", out: "в", script: .cyrillic))
        XCTAssertEqual(run.plan(raw: "ljhjut", out: "дороге", script: .cyrillic),
                       AutoRun.Fix(erase: 8, text: "в дороге", original: "d ljhjut"))   // "d " + "ljhjut"
    }

    func testShortWordAfterACommittedOneIsFixed() {
        var run = AutoRun()
        _ = run.plan(raw: "ghbdtn", out: "привет", script: .cyrillic)
        XCTAssertEqual(run.plan(raw: "yf", out: "на", script: .cyrillic), AutoRun.Fix(erase: 2, text: "на", original: "yf"))
    }

    func testTwoShortWordsInARowAreFixedTogether() {
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "пщ", out: "go", script: .latin))
        XCTAssertEqual(run.plan(raw: "ещ", out: "to", script: .latin),
                       AutoRun.Fix(erase: 5, text: "go to", original: "пщ ещ"))
        // the chain continues: a third short word follows a committed one
        XCTAssertEqual(run.plan(raw: "еру", out: "the", script: .latin),
                       AutoRun.Fix(erase: 3, text: "the", original: "еру"))
    }

    func testTrustedShortWordIsFixedAlone() {
        var run = AutoRun()
        XCTAssertEqual(run.plan(raw: "jr?", out: "ок,", script: .cyrillic, trusted: true),
                       AutoRun.Fix(erase: 3, text: "ок,", original: "jr?"))
    }

    func testShortNonCandidateBridgesTheChain() {
        // "nf ot [fktgf": "ot" reads as English, but sits between two chain words.
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "nf", out: "та", script: .cyrillic))
        run.bridge(raw: "ot", out: "ще")
        XCTAssertEqual(run.plan(raw: "[fktgf", out: "халепа", script: .cyrillic),
                       AutoRun.Fix(erase: 12, text: "та ще халепа", original: "nf ot [fktgf"))
        // After a committed word the bridge rides with the next long candidate.
        run.bridge(raw: "ok", out: "щл")
        XCTAssertEqual(run.plan(raw: "ljhjut", out: "дороге", script: .cyrillic),
                       AutoRun.Fix(erase: 9, text: "щл дороге", original: "ok ljhjut"))
        // A long word without a candidate still breaks the chain, bridge included.
        run.bridge(raw: "ot", out: "ще")
        run.noCandidate()
        XCTAssertEqual(run.plan(raw: "ljhjut", out: "дороге", script: .cyrillic),
                       AutoRun.Fix(erase: 6, text: "дороге", original: "ljhjut"))
        // No chain, no bridge.
        var fresh = AutoRun()
        fresh.bridge(raw: "ot", out: "ще")
        XCTAssertEqual(fresh.plan(raw: "ljhjut", out: "дороге", script: .cyrillic),
                       AutoRun.Fix(erase: 6, text: "дороге", original: "ljhjut"))
    }

    func testShortWordOfTheOtherScriptIsNotSwallowed() {
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "d", out: "в", script: .cyrillic))
        XCTAssertEqual(run.plan(raw: "ghbdtn", out: "hello", script: .latin),
                       AutoRun.Fix(erase: 6, text: "hello", original: "ghbdtn"))
    }

    func testTrailingMappedCharDoesNotCountTowardsTrust() {
        XCTAssertEqual(wordBody("vs."), 2)
        var run = AutoRun()
        XCTAssertNil(run.plan(raw: "vs.", out: "мію", script: .cyrillic))
    }

    func testSettledFieldNeedsThreeEqualReads() {
        let before = FieldSnapshot(count: 6, caret: 6, tail: "ghbdtn")
        let after = FieldSnapshot(count: 7, caret: 7, tail: "ghbdtn\n")
        var reads = [before, after, after, after, after][...]
        let settled = awaitSettledField(before: before, read: { reads.popFirst() }, wait: { _ in })
        XCTAssertEqual(settled, after)
    }

    func testFieldThatNeverChangesDoesNotSettle() {
        let before = FieldSnapshot(count: 6, caret: 6, tail: "ghbdtn")
        XCTAssertNil(awaitSettledField(before: before, read: { before }, wait: { _ in }))
    }

    func testNewDefaultExclusionsReachASavedList() {
        let merged = mergeExclusions(saved: ["terminal"], defaults: ["terminal", "editor", "vm"],
                                     seen: ["terminal", "editor"])
        // "editor" was seen and removed by the user; only the new "vm" is added.
        XCTAssertEqual(merged, ["terminal", "vm"])
    }

    func testMergeAddsNothingTwice() {
        XCTAssertEqual(mergeExclusions(saved: ["vm"], defaults: ["vm"], seen: []), ["vm"])
    }

    func testNewerVersion() {
        XCTAssertTrue(isNewerVersion("v1.3.0", than: "1.2.27"))
        XCTAssertTrue(isNewerVersion("v1.2.28", than: "1.2.27"))
        XCTAssertTrue(isNewerVersion("v1.3", than: "1.2.27"))
        XCTAssertFalse(isNewerVersion("v1.2.27", than: "1.2.27"))
        XCTAssertFalse(isNewerVersion("v1.2.9", than: "1.2.27"))      // numeric, not string order
        XCTAssertFalse(isNewerVersion("v2.0.0-beta", than: "1.2.27"))  // pre-release: never offered
        XCTAssertFalse(isNewerVersion("v9.9.9", than: "0.0.0-dev"))    // dev build: never checks
    }

    func testJsonStringField() {
        let reply = #"{"url":"x","tag_name" : "v1.4.0","name":"say \"hi\"","n":3}"#
        XCTAssertEqual(jsonStringField("tag_name", in: reply), "v1.4.0")
        XCTAssertNil(jsonStringField("name", in: reply))     // escaped: not read
        XCTAssertNil(jsonStringField("n", in: reply))        // not a string
        XCTAssertNil(jsonStringField("missing", in: reply))
        XCTAssertNil(jsonStringField("tag_name", in: #"{"tag_name":"v1.4"#))   // cut off
    }

    func testRevertWatch() {
        let back: (String) -> String = { $0.replacingOccurrences(of: "п", with: "g") }
        var w = RevertWatch()
        w.corrected("ghbdtn", into: "привет")
        XCTAssertFalse(w.reverted("ghbdtn", typedBack: back))   // typed again, nothing deleted: moved on
        XCTAssertFalse(w.reverted("ghbdtn", typedBack: back))   // disarmed
        w.corrected("ghbdtn", into: "привет"); w.edit()
        XCTAssertFalse(w.reverted("привет", typedBack: back))   // the correction itself
        w.corrected("ghbdtn", into: "привет"); w.edit()
        XCTAssertTrue(w.reverted("пhbdtn,", typedBack: back))   // retyped, starting in the new layout
        w.corrected("ghbdtn", into: "привет"); w.edit()
        XCTAssertFalse(w.reverted("ghbdtx", typedBack: back))   // another word
    }
}
