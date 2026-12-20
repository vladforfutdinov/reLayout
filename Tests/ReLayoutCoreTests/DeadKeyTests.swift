import XCTest
@testable import ReLayoutCore

// Letters typed with two keys: a dead key (´ ¨ ΄), then the letter. Key codes and what
// the keys type are those of the macOS layouts US, Spanish-ISO, Russian-PC and Greek.
final class DeadKeyTests: XCTestCase {

    struct L: AutoLayout {
        var charToStroke: [String: KeyStroke]
        var strokeToChar: [KeyStroke: String]
        var script: Script
        var languageCode: String?
    }

    private static let codes: [UInt16] = [12, 13, 14, 15, 17, 16, 32, 34, 31, 35, 33, 0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39, 6, 7, 8, 9, 11, 45, 46, 43]
    private static let shift: UInt32 = 2, option: UInt32 = 8

    private func layout(_ lang: String, _ plain: String, dead: [(KeyStroke, String)] = [], extra: [(KeyStroke, String)] = []) -> L {
        var samples: [(stroke: KeyStroke, text: String)] = [(KeyStroke(keyCode: 49, mods: 0), " ")]
        for (code, ch) in zip(Self.codes, plain) {
            samples.append((KeyStroke(keyCode: code, mods: 0), String(ch)))
            if ch.isLetter { samples.append((KeyStroke(keyCode: code, mods: Self.shift), ch.uppercased())) }
        }
        samples += extra.map { (stroke: $0.0, text: $0.1) }
        // "ó" pairs as the system composes them: base letters after the accent's key.
        var pairs: [(stroke: KeyStroke, text: String)] = []
        for (key, composed) in dead {
            for pair in composed.split(separator: " ") {
                let base = String(pair.first!), out = String(pair.last!)
                let stroke = samples.first { $0.text == base }!.stroke
                pairs.append((stroke.after(key), out))
            }
            let accent = samples.first { $0.stroke == key }!.text
            pairs.append((KeyStroke(keyCode: 49, mods: 0).after(key), accent))        // the accent alone
            pairs.append((KeyStroke(keyCode: 7, mods: 0).after(key), accent + "x"))   // nothing to compose
        }
        let t = layoutTables(samples, pairs: pairs)
        return L(charToStroke: t.charToStroke, strokeToChar: t.strokeToChar, script: layoutScript(t.strokeToChar), languageCode: lang)
    }

    private func key(_ code: UInt16, _ mods: UInt32 = 0) -> KeyStroke { KeyStroke(keyCode: code, mods: mods) }
    private var us: L { layout("en", "qwertyuiop[asdfghjkl;'zxcvbnm,") }
    private var ru: L { layout("ru", "йцукенгшщзхфывапролджэячсмитьб") }
    private var es: L {
        layout("es", "qwertyuiop`asdfghjklñ´zxcvbnm,",
               dead: [(key(39), "aá eé ií oó uú AÁ OÓ"), (key(33), "aà eè"), (key(39, Self.shift), "uü UÜ")],
               extra: [(key(39, Self.shift), "¨")])
    }
    private var el: L {
        layout("el", ";ςερτυθιοπ[ασδφγηξκλ΄'ζχψωβνμ,", dead: [(key(41), "αά εέ ηή ιί οό υύ ωώ")],
               extra: [(key(14, Self.option), "έ")])
    }

    /// Types `keys` (key codes; negative = with Shift) on `l`, as the platforms feed them.
    private func type(_ codes: [Int], on l: L, _ run: inout AutoRun, enabled: [L]) -> AutoRun.Event {
        var last = AutoRun.Event.none
        for c in codes {
            let stroke = key(UInt16(abs(c)), c < 0 ? Self.shift : 0)
            last = run.feed(l.strokeToChar[stroke] ?? "", stroke: stroke, layout: l,
                            mapsToLetter: { mapsToOtherScript($0, cur: l, enabled: enabled) })
        }
        return last
    }

    private let habitacion = [4, 0, 11, 34, 17, 0, 8, 34, 39, 31, 45]

    func testWrongLayoutTextBecomesAccentedLetters() {
        XCTAssertEqual(transliterate("рфишефсшэщт", from: ru, to: es), "habitación")
        XCTAssertEqual(transliterate("kalhm;era", from: us, to: el), "καλημέρα")
        XCTAssertEqual(convertWrong("рфишефсшэщт куфд", src: ru, dst: es), "habitación real")
    }

    func testAccentedLettersGoBackThroughBothKeys() {
        XCTAssertEqual(transliterate("habitación", from: es, to: ru), "рфишефсшэщт")
        XCTAssertEqual(transliterate("καλημέρα", from: el, to: us), "kalhm;era")
    }

    func testCapitalsAndTheShiftedAccent() {
        XCTAssertEqual(transliterate("эЩ", from: ru, to: es), "Ó")
        XCTAssertEqual(transliterate("pingüino", from: es, to: ru), "зштпЭгштщ")
        XCTAssertEqual(transliterate("зштпЭгштщ", from: ru, to: es), "pingüino")
    }

    func testAnAccentWithNothingToJoinStaysAsTyped() {
        XCTAssertEqual(transliterate("чэ", from: ru, to: es), "x´")
        XCTAssertEqual(transliterate("эч", from: ru, to: es), "´x")
    }

    func testPairsComposeOnlySingleCharacters() {
        XCTAssertEqual(es.charToStroke["´"], key(39))          // not ´ then Space
        XCTAssertNil(es.strokeToChar[key(7).after(key(39))])   // "´x" is two characters
        XCTAssertEqual(es.deadKeys, [key(39), key(33), key(39, Self.shift)])
        XCTAssertEqual(ru.deadKeys, [])
    }

    // Greek έ is also on Option+ε; the two plain keys are how it is typed.
    func testAPairOfPlainKeysWinsOverAnOptionKey() {
        XCTAssertEqual(el.charToStroke["έ"], key(14).after(key(41)))
        XCTAssertEqual(es.charToStroke["ñ"], key(41))
        // US: Í is Shift+Option+S (Ы on Ukrainian) and also Option+E, Shift+I.
        let i = key(34, Self.shift).after(key(14, Self.option)), single = key(1, Self.shift | Self.option)
        XCTAssertEqual(layoutTables([(single, "Í"), (key(14, Self.option), "´")], pairs: [(i, "Í")]).charToStroke["Í"], single)
    }

    func testTheTypedWordHoldsOneCharacterPerLetterOnScreen() {
        var run = AutoRun()
        XCTAssertEqual(type(habitacion, on: es, &run, enabled: [es, ru]), .none)
        XCTAssertEqual(run.hotkeyTarget.text, "habitación")
        XCTAssertEqual(typedUnits(run.hotkeyTarget.text).count, 10)   // 11 keys
        XCTAssertEqual(transliterate(run.hotkeyTarget.text, from: es, to: ru, strokes: run.hotkeyStrokes), "рфишефсшэщт")
        XCTAssertEqual(type([49], on: es, &run, enabled: [es, ru]), .boundary(word: "habitación", trail: ""))
    }

    func testBackspaceTakesAPendingAccentBackAndAnAccentedLetterWhole() {
        var run = AutoRun()
        _ = type([4, 39], on: es, &run, enabled: [es, ru])
        run.backspace(wide: false)
        _ = type([31], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.word, "ho")
        _ = type([39, 31], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.word, "hoó")
        run.backspace(wide: false)
        XCTAssertEqual(run.word, "ho")
    }

    // "каноэ" typed on Spanish: r f y j ´, the last one still waiting for its letter.
    func testAWordMayEndInAWaitingAccent() {
        var run = AutoRun()
        XCTAssertEqual(type([15, 3, 16, 38, 39], on: es, &run, enabled: [es, ru]), .none)
        XCTAssertEqual(run.hotkeyTarget.text, "rfyj´")
        XCTAssertEqual(transliterate(run.hotkeyTarget.text, from: es, to: ru, strokes: run.hotkeyStrokes), "каноэ")
        XCTAssertEqual(type([49], on: es, &run, enabled: [es, ru]), .boundary(word: "rfyj´", trail: ""))
        XCTAssertEqual(run.ended.count, 5)
        // The space may only have released the accent: nothing is erased across it.
        XCTAssertEqual(run.hotkeyTarget.text, "")
    }

    func testAShortWordBeforeAReleasedAccentJoinsNoLaterFix() {
        var run = AutoRun()
        _ = type([38, 39, 49], on: es, &run, enabled: [es, ru])   // "j´": a short candidate
        XCTAssertNil(run.plan(raw: "j´", out: "оэ", script: .cyrillic))
        _ = type([15, 3, 16, 49], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.plan(raw: "rfy", out: "кан", script: .cyrillic)?.original, "rfy")
    }

    // "hola ´": the accent is between the word and the caret.
    func testAnAccentAfterASpacedWordEndsItsTurnAsTheHotkeyTarget() {
        var run = AutoRun()
        _ = type([4, 31, 37, 0, 49], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.hotkeyTarget.text, "hola")
        _ = type([39], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.hotkeyTarget.text, "")
    }

    func testAKeyOfAnUnknownLayoutAfterAnAccentDropsTheWord() {
        var run = AutoRun()
        _ = type([4, 31, 39], on: es, &run, enabled: [es, ru])
        _ = run.feed("n", stroke: key(45), layout: nil, mapsToLetter: { _ in false })
        XCTAssertEqual(run.hotkeyTarget.text, "n")
    }

    func testTwoAccentsInARowDropTheWord() {
        var run = AutoRun()
        _ = type([0, 39, 39, 31], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.hotkeyTarget.text, "")
        _ = type([49, 4, 31], on: es, &run, enabled: [es, ru])
        XCTAssertEqual(run.word, "ho")
    }

    func testALayoutSwitchedUnderAWaitingAccentComposesNothing() {
        var run = AutoRun()
        _ = type([4, 31, 39], on: es, &run, enabled: [es, ru])
        _ = type([31], on: ru, &run, enabled: [es, ru])
        // ´ is punctuation on Russian: the word starts over after it, as after "ho?".
        XCTAssertEqual(run.hotkeyTarget.text, "щ")

        // Portuguese has another accent, ~, on that key.
        let pt = layout("pt", "qwertyuiop+asdfghjklç~zxcvbnm,", dead: [(key(39), "aã oõ")])
        run = AutoRun()
        _ = type([4, 31, 39], on: es, &run, enabled: [es, pt])
        _ = type([31], on: pt, &run, enabled: [es, pt])
        XCTAssertEqual(run.hotkeyTarget.text, "o")
    }

    func testCapsLockLetterAfterAnAccent() {
        var run = AutoRun()
        _ = run.feed("´", stroke: key(39), layout: es, mapsToLetter: { _ in false })
        _ = run.feed("O", stroke: key(31), layout: es, mapsToLetter: { _ in false })
        XCTAssertEqual(run.word, "Ó")
    }

    // ";" is the accent key of Greek: inside a word it is a letter's first half.
    func testADeadKeyOfAnotherLayoutDoesNotEndTheWord() {
        var run = AutoRun()
        _ = type([40, 0, 37, 4, 46, 41, 14, 15, 0], on: us, &run, enabled: [us, el])
        XCTAssertEqual(run.word, "kalhm;era")
        XCTAssertEqual(transliterate(run.word, from: us, to: el, strokes: run.hotkeyStrokes), "καλημέρα")
    }

    func testAutoCorrectFixesAnAccentedWord() {
        let ru = self.ru, es = self.es
        var tri: [String: Float] = [:]
        let padded = Array("^^habitación$")
        for i in 0...(padded.count - 3) { tri[String(padded[i...i + 2])] = -1 }
        let known = TrigramModel(floor: -5, table: tri), none = TrigramModel(floor: -5, table: [:])
        let d = decideAutoTarget("рфишефсшэщт", cur: ru, enabled: [ru, es], model: { $0 == "es" ? known : none })
        XCTAssertEqual(d?.out, "habitación")
        XCTAssertEqual(d?.target.languageCode, "es")
    }
}
