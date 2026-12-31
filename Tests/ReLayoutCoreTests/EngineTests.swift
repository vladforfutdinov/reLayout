import XCTest
@testable import ReLayoutCore

// Cross-platform tests for the shared conversion engine. Hermetic: fixtures, no
// system keyboard. Runs on macOS and Windows CI.
final class EngineTests: XCTestCase {

    struct FakeLayout: AutoLayout {
        var charToStroke: [String: KeyStroke]
        var strokeToChar: [KeyStroke: String]
        var script: Script
        var languageCode: String?
    }

    // Latin and Ukrainian-Cyrillic layouts sharing the same physical keys; the ß/æ
    // rows live on an Option/AltGr layer (mods != 0) to exercise the modifier path
    // (an Option-layer char mapping to a Cyrillic letter, like the real ß/æ overlap),
    // and the ','/'.' rows exercise punctuation that is a letter on the Cyrillic side
    // (б/ю on ЙЦУКЕН).
    func makeLayouts() -> (latin: FakeLayout, cyr: FakeLayout) {
        let rows: [(UInt16, UInt32, String, String)] = [
            (10, 0, "g", "п"), (11, 0, "h", "р"), (12, 0, "b", "и"), (13, 0, "d", "в"),
            (14, 0, "t", "е"), (15, 0, "n", "т"), (16, 0, "e", "у"), (17, 0, "l", "д"),
            (18, 0, "o", "щ"), (19, 0, "q", "й"), (20, 0, "s", "і"), (21, 0, "k", "л"),
            (22, 0, "a", "ф"), (23, 0, "i", "ш"),
            (100, 1, "ß", "є"), (101, 1, "æ", "ї"),
            (43, 0, ",", "б"), (47, 0, ".", "ю"), (33, 0, "[", "х"),
            (42, 0, "\\", "\u{02BC}"),   // Ukrainian apostrophe: no key of its own on Latin
        ]
        var lC2S = [String: KeyStroke](), lS2C = [KeyStroke: String]()
        var cC2S = [String: KeyStroke](), cS2C = [KeyStroke: String]()
        for (kc, m, lat, cyr) in rows {
            let st = KeyStroke(keyCode: kc, mods: m)
            lC2S[lat] = st; lS2C[st] = lat
            cC2S[cyr] = st; cS2C[st] = cyr
        }
        return (FakeLayout(charToStroke: lC2S, strokeToChar: lS2C, script: .latin, languageCode: "en"),
                FakeLayout(charToStroke: cC2S, strokeToChar: cS2C, script: .cyrillic, languageCode: "uk"))
    }

    func testPlanRetypeAndScriptRunsFollowThePressedKeys() {
        // ґ on ` (50) and Option+U (32) in Ukrainian-PC; the reverse map guessed Option+U (¨ on US).
        let plain = KeyStroke(keyCode: 50, mods: 0), opt = KeyStroke(keyCode: 32, mods: 8)
        let g = KeyStroke(keyCode: 5, mods: 0), h = KeyStroke(keyCode: 4, mods: 0), j = KeyStroke(keyCode: 38, mods: 0)
        let uk = FakeLayout(charToStroke: ["ґ": opt, "п": g, "р": h, "о": j],
                            strokeToChar: [plain: "ґ", opt: "ґ", g: "п", h: "р", j: "о"], script: .cyrillic, languageCode: "uk")
        let us = FakeLayout(charToStroke: ["`": plain, "¨": opt, "g": g, "h": h, "j": j],
                            strokeToChar: [plain: "`", opt: "¨", g: "g", h: "h", j: "j"], script: .latin, languageCode: "en")
        let model: (String) -> TrigramModel? = { _ in nil }
        XCTAssertEqual(planRetype("ґґґ", enabled: [us, uk], curIdx: 1, model: model)?.out, "¨¨¨")
        XCTAssertEqual(planRetype("ґґґ", enabled: [us, uk], curIdx: 1, model: model, strokes: [plain, plain, plain])?.out, "```")
        // A mixed word: the Latin run "ghj" was typed on keys that are "про" on uk —
        // here the reverse map says the same, so give the strokes a key the map does not: Option+U for the first letter.
        XCTAssertEqual(convertScriptRuns("ghjсто", src: us, dst: uk, strokes: [opt, h, j, nil, nil, nil]), "ґросто")
    }

    func testTransliterateFollowsThePressedKeyAndKeepsCase() {
        // Ukrainian-PC: ґ on ` (50) and Option+U (32); the reverse map guessed Option+U.
        let plain = KeyStroke(keyCode: 50, mods: 0), opt = KeyStroke(keyCode: 32, mods: 8), a = KeyStroke(keyCode: 0, mods: 0)
        let uk = FakeLayout(charToStroke: ["ґ": opt, "ф": a], strokeToChar: [plain: "ґ", opt: "ґ", a: "ф"],
                            script: .cyrillic, languageCode: "uk")
        let us = FakeLayout(charToStroke: ["`": plain, "¨": opt, "a": a], strokeToChar: [plain: "`", opt: "¨", a: "a"],
                            script: .latin, languageCode: "en")
        XCTAssertEqual(transliterate("ґґ", from: uk, to: us, strokes: [plain, nil]), "`¨")
        XCTAssertEqual(transliterate("ґ", from: uk, to: us), "¨")   // no strokes: the reverse map
        XCTAssertEqual(transliterate("Ф", from: uk, to: us, strokes: [a]), "A")   // Caps Lock: a capital on a plain key
        XCTAssertEqual(convertWrong("ґ фґ", src: uk, dst: us, strokes: [plain, nil, a, plain]), "` a`")
    }

    func testLayoutTablesPreferPlainStrokeThenLowKeyCode() {
        // Ukrainian-PC: ґ on Option+U (key 32), ` (50) and the ISO key (94), sampled key-major.
        let t = layoutTables([
            (KeyStroke(keyCode: 32, mods: 0), "г"), (KeyStroke(keyCode: 32, mods: 8), "ґ"),
            (KeyStroke(keyCode: 94, mods: 0), "ґ"), (KeyStroke(keyCode: 50, mods: 0), "ґ"),
        ])
        XCTAssertEqual(t.charToStroke["ґ"], KeyStroke(keyCode: 50, mods: 0))
        XCTAssertEqual(t.strokeToChar[KeyStroke(keyCode: 32, mods: 8)], "ґ")
        XCTAssertEqual(t.strokeToChar.count, 4)
    }

    func testTransliterate() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(transliterate("ghbdsn", from: latin, to: cyr), "привіт")
        XCTAssertEqual(transliterate("привіт", from: cyr, to: latin), "ghbdsn")
        XCTAssertEqual(transliterate("g!g", from: latin, to: cyr), "п!п")
        XCTAssertEqual(transliterate("ßæ", from: latin, to: cyr), "єї")
    }

    func testConvertWrongLatinSource() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(convertWrong("ghbdsn", src: latin, dst: cyr), "привіт")
        XCTAssertEqual(convertWrong("я сказав ghbdsn", src: latin, dst: cyr), "я сказав привіт")
        XCTAssertEqual(convertWrong("я написав ßæ", src: latin, dst: cyr), "я написав єї")
        XCTAssertNil(convertWrong("привіт світ", src: latin, dst: cyr))
    }

    func testConvertWrongCyrillicSource() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(convertWrong("руддщ", src: cyr, dst: latin), "hello")
        XCTAssertEqual(convertWrong("I said привіт", src: cyr, dst: latin), "I said ghbdsn")
        XCTAssertNil(convertWrong("hello world", src: cyr, dst: latin))
    }

    func testConvertWrongPunctuationAsLetters() {
        let (latin, cyr) = makeLayouts()
        // ',' is б on the Cyrillic side: a leading comma converts with the word.
        XCTAssertEqual(convertWrong(",tkb", src: latin, dst: cyr), "бели")
        // The reported shape: leading mapped punctuation + an Option-layer letter.
        XCTAssertEqual(convertWrong(",ßkb", src: latin, dst: cyr), "бєли")
    }

    func testConvertScriptRuns() {
        let (latin, cyr) = makeLayouts()
        // Mid-word layout switch: "при" typed on Latin, then the layout switched.
        XCTAssertEqual(convertScriptRuns("ghbвіт", src: latin, dst: cyr), "привіт")
        // The other reading of the same word: fix the post-switch run instead.
        XCTAssertEqual(convertScriptRuns("ghbвіт", src: cyr, dst: latin), "ghbdsn")
        // Non-src-script chars (incl. punctuation and digits) stay verbatim.
        XCTAssertEqual(convertScriptRuns("gh-b1", src: latin, dst: cyr), "пр-и1")
        XCTAssertNil(convertScriptRuns("привіт", src: latin, dst: cyr))
    }

    func testConvertWrongMixedToken() {
        let (latin, cyr) = makeLayouts()
        // Mid-word switch: only the src-script run converts, the other half stays.
        XCTAssertEqual(convertWrong("ghbвіт", src: latin, dst: cyr), "привіт")
        XCTAssertEqual(convertWrong("ghbвіт", src: cyr, dst: latin), "ghbdsn")
        XCTAssertEqual(convertWrong("я сказав ghbвіт", src: latin, dst: cyr), "я сказав привіт")
    }

    func testAutoWordCore() {
        let (latin, cyr) = makeLayouts()
        // Leading mapped punctuation strips into the core; the word itself qualifies.
        XCTAssertEqual(autoWordCore(",ghb", src: latin, dst: cyr), "ghb")
        XCTAssertEqual(autoWordCore(",ßhb", src: latin, dst: cyr), "ßhb")
        // Interior mapped punctuation stays in the core.
        XCTAssertEqual(autoWordCore("g,hb", src: latin, dst: cyr), "g,hb")
        // Letters-only word passes through whole.
        XCTAssertEqual(autoWordCore("ghb", src: latin, dst: cyr), "ghb")
        // Trailing mapped chars are word material too; the core drops them.
        XCTAssertEqual(autoWordCore("ghb,", src: latin, dst: cyr), "ghb")
        XCTAssertEqual(autoWordCore("g,h[", src: latin, dst: cyr), "g,h")
        // Fewer than two letters -> nil (floor-difference false fires).
        XCTAssertNil(autoWordCore(",.g", src: latin, dst: cyr))
        XCTAssertNil(autoWordCore(",,,", src: latin, dst: cyr))
        // A char that neither is a letter nor maps to a Cyrillic letter -> nil.
        XCTAssertNil(autoWordCore("g!b", src: latin, dst: cyr))
        XCTAssertNil(autoWordCore("g1b", src: latin, dst: cyr))
        // Cyrillic source: punctuation maps to Latin, never to Cyrillic -> nil.
        XCTAssertNil(autoWordCore(",пр", src: cyr, dst: latin))
    }

    func testWhitespacePreserved() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(convertWrong("ghbdsn\t\nghbdsn", src: latin, dst: cyr), "привіт\t\nпривіт")
        XCTAssertEqual(convertWrong("  ghbdsn  ", src: latin, dst: cyr), "  привіт  ")
    }

    func testScriptDetection() {
        XCTAssertEqual(letterScript("п"), .cyrillic)
        XCTAssertEqual(letterScript("g"), .latin)
        XCTAssertTrue(has("abвc", .cyrillic))
        XCTAssertFalse(has("abc", .cyrillic))
        XCTAssertTrue(has("abc", .latin))
        XCTAssertTrue(has("über", .latin))
    }

    func testTokenizePreservesRuns() {
        XCTAssertEqual(tokenize("a  b\tc").map(String.init), ["a", "  ", "b", "\t", "c"])
    }

    func testDominantScript() {
        XCTAssertEqual(dominantScript("ghbdsn"), .latin)              // all Latin
        XCTAssertEqual(dominantScript("привіт"), .cyrillic)               // all Cyrillic
        XCTAssertEqual(dominantScript("ghbdsn ghbdsn слово"), .latin) // Latin majority
        XCTAssertEqual(dominantScript("привіт привіт hello"), .cyrillic)  // Cyrillic majority
        XCTAssertNil(dominantScript("ghbdsn слово"))                 // 1:1 tie
        XCTAssertNil(dominantScript("123 !!!"))                      // no letters
        XCTAssertNil(dominantScript("   "))
    }

    func testTrigramModel() {
        let m = TrigramModel(text: """
        # tiny model
        floor -10
        ^^a -1
        ^ab -1
        abc -1
        bc$ -1
        """)!
        // "abc" -> ^^abc$ -> ^^a ^ab abc bc$, all -1 -> mean -1
        XCTAssertEqual(m.score("abc"), -1, accuracy: 0.0001)
        // all-unseen trigrams -> floor
        XCTAssertEqual(m.score("xyz"), -10, accuracy: 0.0001)
        // a "real" word scores higher than junk
        XCTAssertGreaterThan(m.score("abc"), m.score("xyz"))
        XCTAssertNil(TrigramModel(text: "no floor here\nabc -1"))   // missing floor
    }

    func testTextHasScript() {
        XCTAssertTrue(textHasScript("ghbdsn слово", .cyrillic))
        XCTAssertTrue(textHasScript("ghbdsn слово", .latin))
        XCTAssertFalse(textHasScript("ghbdsn", .cyrillic))      // no Cyrillic
        XCTAssertFalse(textHasScript("привіт", .latin))     // no Latin
        XCTAssertFalse(textHasScript("123", .cyrillic))
    }

    func testHyphenScoredPerPart() {
        // Every trigram spanning a hyphen is unseen, so a whole-word score is
        // floor-dominated; parts are scored separately and length-weighted.
        let m = TrigramModel(floor: -16, table: ["^^a": -1, "^ab": -1, "abc": -1, "bc$": -1,
                                                 "^^d": -1, "^de": -1, "de$": -1])
        XCTAssertEqual(m.score("abc"), -1, accuracy: 0.001)
        XCTAssertEqual(m.score("abc-de"), -1, accuracy: 0.001)   // not dragged to the floor
        XCTAssertEqual(m.score("-"), -16, accuracy: 0.001)       // nothing but a connector
    }

    func testWordConnector() {
        XCTAssertTrue(isWordConnector("-"))
        XCTAssertTrue(isWordConnector("\u{02BC}"))
        XCTAssertFalse(isWordConnector("'"))   // э on ЙЦУКЕН — real word material
        XCTAssertFalse(isWordConnector("a"))
    }

    func testMapsToConnector() {
        let (latin, cyr) = makeLayouts()
        // "мʼяко" is typed "v\\zrj": the backslash is the apostrophe key, word
        // material — not punctuation that ends the word.
        XCTAssertTrue(mapsToConnector("\\", src: latin, dst: cyr))
        XCTAssertFalse(mapsToConnector(",", src: latin, dst: cyr))   // maps to б, a letter
        XCTAssertFalse(mapsToConnector("g", src: latin, dst: cyr))
        XCTAssertTrue(mapsToWordChar("d\\", src: latin, dst: cyr, connectors: true))
        XCTAssertTrue(autoWordCore("gh\\bd", src: latin, dst: cyr) == "gh\\bd")
    }

    // MARK: - decideAutoTarget (auto-mode decision)

    // A model that knows exactly the given words: their trigrams score -1, anything
    // else falls to the floor. Enough to exercise the gates, which compare scores.
    private func model(knowing words: [String]) -> TrigramModel {
        var lines = ["floor -5.0"]
        for w in words {
            let chars = Array("^^" + w.lowercased() + "$")
            for i in 2..<chars.count { lines.append("\(String(chars[(i - 2)...i])) -1.0") }
        }
        return TrigramModel(text: lines.joined(separator: "\n"))!
    }

    private func decide(_ w: String, cyrKnows: [String], latinKnows: [String]) -> (target: String, out: String)? {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: latinKnows), "uk": model(knowing: cyrKnows)]
        return decideAutoTarget(w, cur: latin, enabled: [latin, cyr], model: { models[$0] })
            .map { (target: $0.target.script == .cyrillic ? "uk" : "en", out: $0.out) }
    }

    func testAutoDecideFiresOnWrongLayoutWord() {
        let r = decide("ghbdtn", cyrKnows: ["привет"], latinKnows: ["hello"])
        XCTAssertEqual(r?.out, "привет")
        XCTAssertEqual(r?.target, "uk")
    }

    func testAutoDecideLeavesPlausibleWord() {
        XCTAssertNil(decide("hello", cyrKnows: ["привет"], latinKnows: ["hello"]))
    }

    func testAutoDecideNeedsTheTargetToBeBetter() {
        // Junk both ways: neither side knows the word, so no target clears the margin.
        XCTAssertNil(decide("ghbdtn", cyrKnows: [], latinKnows: []))
    }

    private func notes(_ w: String, cyrKnows: [String], latinKnows: [String], dictionary: [String]? = nil,
                       learned: LearnedVerdict? = nil) -> [String] {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: latinKnows), "uk": model(knowing: cyrKnows)]
        var out: [String] = []
        _ = autoDecision(w, cur: latin, enabled: [latin, cyr], model: { models[$0] }, learned: { _ in learned },
                         sameScript: false, spell: dictionary.map { d in { word, _ in d.contains(word) } }) { out.append($0) }
        return out
    }

    func testDecisionNotesNameTheGateThatLeftTheWord() {
        XCTAssertEqual(notes("hello", cyrKnows: ["привет"], latinKnows: ["hello"]),
                       ["typed reads fine in en: -1.0, junk is below -2.5"])
        XCTAssertEqual(notes("ghbdtn", cyrKnows: [], latinKnows: []),
                       ["uk: converted reads badly: -5.0, needs above -4.0"])
        XCTAssertEqual(notes("ghbdtn", cyrKnows: ["привет"], latinKnows: []), ["uk: converts, -1.0 against typed -5.0"])
        XCTAssertEqual(notes("IBM", cyrKnows: [], latinKnows: []), ["abbreviation"])
        XCTAssertEqual(notes("ghbdtn", cyrKnows: ["привет"], latinKnows: [], learned: .keep), ["learned: keep"])
    }

    // Russian typed on the Ukrainian layout: junk to uk, a word to ru, the script's common language.
    func testDecisionNotesTellAWordOfTheScriptFromALostMargin() {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: ["ghbdtn"]), "uk": model(knowing: []), "ru": model(knowing: ["привет"])]
        var out: [String] = []
        XCTAssertNil(decideAutoTarget("привет", cur: cyr, enabled: [latin, cyr], model: { models[$0] }) { out.append($0) })
        XCTAssertEqual(out, ["en: typed reads fine in a language of its script: -1.0, junk is below -2.5"])
        let learned = notes("ghbdtn", cyrKnows: [], latinKnows: ["ghbdtn"], learned: .convert)
        XCTAssertEqual(learned, ["uk: learned: convert"])
    }

    func testDecisionNotesCarryTheDictionaryAnswers() {
        XCTAssertEqual(notes("ghbdtn", cyrKnows: ["привет"], latinKnows: [], dictionary: ["ghbdtn"]),
                       ["uk: converts, -1.0 against typed -5.0", "dictionary against: has the typed word, not the converted one"])
        XCTAssertEqual(notes("ghbdtn", cyrKnows: [], latinKnows: [], dictionary: ["привет"]),
                       ["uk: converted reads badly: -5.0, needs above -4.0", "dictionary on the typed word: does not have it",
                        "uk: dictionary on the converted word: has it"])
        XCTAssertEqual(notes("ab", cyrKnows: [], latinKnows: [], dictionary: []).last,
                       "dictionary not asked: under 3 letters, not only letters, an abbreviation or a kept word")
    }

    // The trace is kept on disk: a note may name gates, scores and languages, never the text.
    func testDecisionNotesHoldNoTypedText() {
        for (w, out) in [("ghbdtn", "привет"), ("hello", "руддщ"), ("ghb", "при"), ("2ghbdtn", "привет"), ("ghbdtn2", "привет")] {
            for dictionary in [nil, [], [w], [out]] as [[String]?] {
                for learned in [nil, .keep, .convert] as [LearnedVerdict?] {
                    let all = notes(w, cyrKnows: [out], latinKnows: [], dictionary: dictionary, learned: learned)
                        .joined(separator: " ").lowercased()
                    XCTAssertFalse(all.contains(w.filter(\.isLetter)) || !all.allSatisfy(\.isASCII), "\(w): \(all)")
                }
            }
        }
    }

    func testAutoDecideNeedsALayoutOfTheOtherScript() {
        let (latin, _) = makeLayouts()
        let models = ["en": model(knowing: ["hello"])]
        XCTAssertNil(decideAutoTarget("ghbdtn", cur: latin, enabled: [latin], model: { models[$0] }))
    }

    func testAutoDecideConvertsBetweenSameScriptLanguages() {
        // A fake Russian layout: the "і" key types "ы". "привыт" on it is "привіт".
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        let st = uk.charToStroke["і"]!
        ru.charToStroke["і"] = nil; ru.charToStroke["ы"] = st; ru.strokeToChar[st] = "ы"
        let models = ["ru": model(knowing: ["привет"]), "uk": model(knowing: ["привіт"]), "en": model(knowing: [])]
        let r = decideAutoTarget("привыт", cur: ru, enabled: [latin, ru, uk], model: { models[$0] }, sameScript: true)
        XCTAssertEqual(r?.out, "привіт")
        XCTAssertEqual(r?.target.languageCode, "uk")
        // A plausible Russian word stays, even though uk would read its conversion.
        XCTAssertNil(decideAutoTarget("привет", cur: ru, enabled: [latin, ru, uk], model: { models[$0] }, sameScript: true))
        // No distinctive letter: the word converts to itself, only the layout is wrong.
        let same = decideAutoTarget("мабуть", cur: ru, enabled: [latin, ru, uk],
                                    model: { ["ru": self.model(knowing: []), "uk": self.model(knowing: ["мабуть"]), "en": self.model(knowing: [])][$0] },
                                    sameScript: true)
        XCTAssertEqual(same?.out, "мабуть")
        XCTAssertEqual(same?.target.languageCode, "uk")
        // Off by default: same-script layouts are not candidates.
        XCTAssertNil(decideAutoTarget("привыт", cur: ru, enabled: [latin, ru, uk], model: { models[$0] }))
    }

    // The similar layout the models favour is not enabled: the layout stays, the
    // word is not retyped, and it does not leak into the other script either.
    func testAutoDecideSameScriptNeverTargetsAMissingLayout() {
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        let st = uk.charToStroke["і"]!
        ru.charToStroke["і"] = nil; ru.charToStroke["ы"] = st; ru.strokeToChar[st] = "ы"
        let models = ["ru": model(knowing: ["привет"]), "uk": model(knowing: ["привіт", "лише"]),
                      "en": model(knowing: ["ghbdtn", "kbit"])]
        func decide(_ w: String, _ cur: FakeLayout, _ enabled: [FakeLayout],
                    learned: @escaping (String) -> LearnedVerdict? = { _ in nil }) -> (target: FakeLayout, out: String, ambiguous: Bool)? {
            decideAutoTarget(w, cur: cur, enabled: enabled, model: { models[$0] }, learned: learned, sameScript: true)
        }

        // uk favoured, missing: "привыт" (distinctive letter) and "лише" (no distinctive letter: switch only).
        XCTAssertNil(decide("привыт", ru, [latin, ru]))
        XCTAssertNil(decide("лише", ru, [latin, ru]))
        XCTAssertNil(decide("лише", ru, [ru]))
        XCTAssertNil(decideAutoTarget("лише", cur: ru, enabled: [latin, ru], model: { models[$0] }))   // option off
        // ...present: both fire, into uk.
        XCTAssertEqual(decide("привыт", ru, [latin, ru, uk])?.target.languageCode, "uk")
        XCTAssertEqual(decide("лише", ru, [latin, ru, uk])?.out, "лише")

        // ru favoured, missing: Russian on uk stays, though its Latin reading is English.
        XCTAssertNil(decide("привет", uk, [latin, uk]))
        // ...present: right text, wrong layout -> switch only, into ru.
        let sw = decide("привет", uk, [latin, uk, ru])
        XCTAssertEqual(sw?.out, "привет")
        XCTAssertEqual(sw?.target.languageCode, "ru")

        // A twin of the same language is never similar: nothing to switch to.
        var ruPC = ru; ruPC.languageCode = "ru"
        XCTAssertNil(decide("лише", ru, [latin, ru, ruPC]))
        // Without a uk model nothing reads "лише": its English reading wins.
        XCTAssertEqual(decideAutoTarget("лише", cur: ru, enabled: [latin, ru, uk],
                                        model: { $0 == "uk" ? nil : models[$0] }, sameScript: true)?.out, "kbit")
        // A kept word stays even with the similar layout present.
        XCTAssertNil(decide("лише", ru, [latin, ru, uk], learned: { _ in .keep }))
        // The Settings checkbox follows the same setups.
        XCTAssertFalse(hasSimilarLayouts([latin, ru], model: { models[$0] }))
        XCTAssertFalse(hasSimilarLayouts([latin, ru, ruPC], model: { models[$0] }))
        XCTAssertTrue(hasSimilarLayouts([latin, ru, uk], model: { models[$0] }))
    }

    func testAutoDecideSparesAWordAnotherLayoutOfTheScriptReads() {
        // "еще" on the Ukrainian layout: junk to uk, a word to ru, and its Latin
        // reading "tot" is English. It stays whether or not ru is enabled.
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        let models = ["uk": model(knowing: ["їжа"]), "ru": model(knowing: ["еще"]), "en": model(knowing: ["tot"])]
        XCTAssertNil(decideAutoTarget("еще", cur: uk, enabled: [latin, uk, ru], model: { models[$0] }))
        XCTAssertNil(decideAutoTarget("еще", cur: uk, enabled: [latin, uk], model: { models[$0] }))
    }

    func testAutoDecideSparesEnglishTypedOnAnotherLatinLayout() {
        // "hit" on a German-only Latin side: junk to de, but English, and its
        // Cyrillic reading "рше" is known. en always gates Latin, so it stays.
        var (latin, uk) = makeLayouts()
        latin.languageCode = "de"
        let models = ["de": model(knowing: ["öl"]), "en": model(knowing: ["hit"]), "uk": model(knowing: ["рше"])]
        XCTAssertNil(decideAutoTarget("hit", cur: latin, enabled: [latin, uk], model: { models[$0] }))
        XCTAssertEqual(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk],
                                        model: { ["de": models["de"]!, "uk": model(knowing: ["при"])][$0] })?.out, "при")
    }

    func testAutoDecideReadsAPunctuatedWordInTheScriptsCommonLanguage() {
        // Russian typed for a Ukrainian layout: "," is "б", the uk model does not
        // read the result, ru does. The common language of the target script counts.
        let (latin, uk) = makeLayouts()
        let models = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["їжа"]), "ru": model(knowing: ["пбрит"])]
        let r = decideAutoTarget("g,hbn", cur: latin, enabled: [latin, uk], model: { models[$0] })
        XCTAssertEqual(r?.out, "пбрит")
        XCTAssertEqual(r?.target.script, .cyrillic)
        XCTAssertNil(decideAutoTarget("g,hbn", cur: latin, enabled: [latin, uk],
                                      model: { ["en": models["en"]!, "uk": models["uk"]!][$0] }))
    }

    func testHasSimilarLayouts() {
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        var ruPC = uk; ruPC.languageCode = "ru"
        let m = model(knowing: ["x"])
        let models = ["en": m, "uk": m, "ru": m]
        XCTAssertTrue(hasSimilarLayouts([latin, uk, ru], model: { models[$0] }))
        XCTAssertFalse(hasSimilarLayouts([latin, uk], model: { models[$0] }))
        XCTAssertFalse(hasSimilarLayouts([latin, ru, ruPC], model: { models[$0] }))   // same language
        XCTAssertFalse(hasSimilarLayouts([latin, uk, ru], model: { $0 == "ru" ? nil : models[$0] }))
    }

    func testAutoDecideKeepsJunkFromBecomingLesserJunk() {
        // "ghb" is junk to en (-5.0). "при" reads -4.0 when uk knows only "^^п",
        // -3.0 when it knows "^пр" too: only the latter clears autoPlausible.
        let (latin, uk) = makeLayouts()
        let en = model(knowing: [])
        XCTAssertNil(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk],
                                      model: { ["en": en, "uk": self.model(knowing: ["пюю"])][$0] }))
        XCTAssertEqual(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk],
                                        model: { ["en": en, "uk": self.model(knowing: ["пра"])][$0] })?.out, "при")
        // A learned verdict still converts past it.
        XCTAssertEqual(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk],
                                        model: { ["en": en, "uk": self.model(knowing: ["пюю"])][$0] },
                                        learned: { _ in .convert })?.out, "при")
    }

    func testAutoDecideFlagsAThreeLetterWordThatReadsBothWays() {
        // "ghb" reads -3.0 in en (knows "^^g", "^gh") and "при" -1.0 in uk: ambiguous.
        let (latin, uk) = makeLayouts()
        let both = ["en": model(knowing: ["ghx"]), "uk": model(knowing: ["при"])]
        XCTAssertEqual(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk], model: { both[$0] })?.ambiguous, true)
        // Junk to en: an ordinary conversion.
        let junk = ["en": model(knowing: []), "uk": model(knowing: ["при"])]
        XCTAssertEqual(decideAutoTarget("ghb", cur: latin, enabled: [latin, uk], model: { junk[$0] })?.ambiguous, false)
        // Four letters are never ambiguous.
        let four = ["en": model(knowing: ["ghbx"]), "uk": model(knowing: ["прив"])]
        XCTAssertEqual(decideAutoTarget("ghbd", cur: latin, enabled: [latin, uk], model: { four[$0] })?.ambiguous, false)
    }

    // A spell checker that knows exactly `words`, with dictionaries for `langs` only.
    private func speller(_ words: Set<String>, langs: Set<String> = ["en", "uk", "ru"]) -> SpellCheck {
        { w, l in langs.contains(l) ? words.contains(w) : nil }
    }

    func testSpellDropsAConversionOfARealWordIntoJunk() {
        let (latin, uk) = makeLayouts()
        let d = (target: uk, out: "иду", ambiguous: false)
        XCTAssertNil(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                        model: { _ in nil }, isWord: speller(["bdl"])))
        // Both are words: the trigram decision stands.
        XCTAssertEqual(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                          model: { _ in nil }, isWord: speller(["bdl", "иду"]))?.out, "иду")
        // No dictionary: unchanged.
        XCTAssertEqual(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                          model: { _ in nil }, isWord: speller(["bdl"], langs: []))?.out, "иду")
    }

    func testSpellConvertsJunkWhoseConversionIsAWord() {
        let (latin, uk) = makeLayouts()
        let models = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["привет"])]
        let r = spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                   model: { models[$0] }, isWord: speller(["привет"]))
        XCTAssertEqual(r?.out, "привет")
        XCTAssertEqual(r?.target.script, .cyrillic)
        XCTAssertEqual(r?.ambiguous, false)
        XCTAssertEqual(spellCheckedTarget("ghb", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { models[$0] }, isWord: speller(["при"]))?.out, "при")
        // Typed word is in a dictionary of its script, too short, or learned keep: left alone.
        XCTAssertNil(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { models[$0] }, isWord: speller(["привет", "ghbdtn"])))
        XCTAssertNil(spellCheckedTarget("gh", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { models[$0] }, isWord: speller(["пр"])))
        XCTAssertNil(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { models[$0] }, learned: { _ in .keep }, isWord: speller(["привет"])))
        // Punctuation on either side: no vote ("," is "б" on the Cyrillic layout).
        XCTAssertNil(spellCheckedTarget("ghb,", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { _ in nil }, isWord: speller(["приб"])))
        XCTAssertNil(spellCheckedTarget("приб", cur: uk, enabled: [latin, uk], decided: nil,
                                        model: { _ in nil }, isWord: speller(["ghb,"])))
        // A layout of unknown language: no dictionary can call its word misspelled.
        var unknown = latin
        unknown.languageCode = nil
        XCTAssertNil(spellCheckedTarget("ghbdtn", cur: unknown, enabled: [unknown, uk], decided: nil,
                                        model: { models[$0] }, isWord: speller(["привет"])))
    }

    func testTrigramsVetoADictionaryConversionThatReadsWorse() {
        let (latin, uk) = makeLayouts()
        // "ghbdtn" reads well in en, "привет" only passably in uk: the trigrams are against.
        let against = ["en": model(knowing: ["ghbdtn"]), "uk": model(knowing: ["привем"])]
        XCTAssertNil(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { against[$0] }, isWord: speller(["привет"])))
        let passable = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["привем"])]
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { passable[$0] }, isWord: speller(["привет"]))?.out, "привет")
        // The other way round they are not.
        let with = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["привет"])]
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { with[$0] }, isWord: speller(["привет"]))?.out, "привет")
        // The best model of the typed word's script speaks: Russian reads "привет" on a Ukrainian layout.
        let common = ["en": model(knowing: ["ghbdtm"]), "uk": model(knowing: ["їжа"]), "ru": model(knowing: ["привет"])]
        XCTAssertNil(spellCheckedTarget("привет", cur: uk, enabled: [latin, uk], decided: nil,
                                        model: { common[$0] }, isWord: speller(["ghbdtn"])))
        // Junk to both sides alike (a name): no objection.
        let junk = ["en": model(knowing: []), "uk": model(knowing: ["їжа"])]
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { junk[$0] }, isWord: speller(["привет"]))?.out, "привет")
        // The best model of the conversion's script speaks as well: Russian reads "привет".
        let best = ["en": model(knowing: ["ghbdtm"]), "uk": model(knowing: ["їжа"]), "ru": model(knowing: ["привет"])]
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { best[$0] }, isWord: speller(["привет"]))?.out, "привет")
        // A word the trigrams keep is not taken to the dictionary: it is slow.
        var asked = 0
        XCTAssertNil(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                        model: { against[$0] }, isWord: { _, _ in asked += 1; return false }))
        XCTAssertEqual(asked, 0)
        // No model of the target's script: the trigrams are silent, the dictionary decides.
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: latin, enabled: [latin, uk], decided: nil,
                                          model: { $0 == "en" ? against["en"] : nil }, isWord: speller(["привет"]))?.out, "привет")
    }

    func testSpellAsksTheWordCapitalizedToo() {
        let (latin, uk) = makeLayouts()
        let models = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["привет"])]
        func typed(_ w: String, _ words: Set<String>) -> String? {
            spellCheckedTarget(w, cur: latin, enabled: [latin, uk], decided: nil, model: { models[$0] }, isWord: speller(words))?.out
        }
        // A name typed in lowercase on its own layout is a word: no conversion, by either vote.
        XCTAssertNil(typed("ghbdtn", ["Ghbdtn", "привет"]))
        let d = (target: uk, out: "иду", ambiguous: false)
        XCTAssertNil(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                        model: { _ in nil }, isWord: speller(["Bdl"])))
        XCTAssertEqual(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                          model: { _ in nil }, isWord: speller(["bdl", "Иду"]))?.out, "иду")
        // A name typed in lowercase on the wrong layout converts.
        XCTAssertEqual(typed("ghbdtn", ["Привет"]), "привет")
        // The all-capitals form is not asked: "BDL" in the dictionary does not make "bdl" a word.
        XCTAssertEqual(spellCheckedTarget("bdl", cur: latin, enabled: [latin, uk], decided: d,
                                          model: { _ in nil }, isWord: speller(["BDL"]))?.out, "иду")
        XCTAssertEqual(typed("ghbdtn", ["GHBDTN", "привет"]), "привет")
    }

    func testSpellNeedsADictionaryOfTheLayoutsOwnLanguage() {
        var (cs, uk) = makeLayouts()
        cs.languageCode = "cs"
        let models = ["cs": model(knowing: ["hello"]), "uk": model(knowing: ["їжа", "еувлф", "привет"]), "en": model(knowing: ["hello"])]
        // No Czech dictionary: English cannot call a Czech word misspelled.
        XCTAssertNil(spellCheckedTarget("tedka", cur: cs, enabled: [cs, uk], decided: nil,
                                        model: { models[$0] }, isWord: speller(["еувлф"])))
        let d = (target: cs, out: "tedka", ambiguous: false)
        XCTAssertEqual(spellCheckedTarget("еувлф", cur: uk, enabled: [cs, uk], decided: d,
                                          model: { models[$0] }, isWord: speller(["еувлф"]))?.out, "tedka")
        // With one, the same words are judged.
        let all: Set<String> = ["en", "uk", "ru", "cs"]
        XCTAssertEqual(spellCheckedTarget("tedka", cur: cs, enabled: [cs, uk], decided: nil,
                                          model: { models[$0] }, isWord: speller(["еувлф"], langs: all))?.out, "еувлф")
        XCTAssertNil(spellCheckedTarget("еувлф", cur: uk, enabled: [cs, uk], decided: d, model: { models[$0] },
                                        isWord: speller(["еувлф"], langs: all)))
        // A common language no layout is enabled for may stay silent.
        let (en, _) = makeLayouts()
        XCTAssertEqual(spellCheckedTarget("ghbdtn", cur: en, enabled: [en, uk], decided: nil, model: { models[$0] },
                                          isWord: speller(["привет"], langs: ["en", "uk"]))?.out, "привет")
    }

    func testAutoDecideLeavesAbbreviations() {
        XCTAssertTrue(isAbbreviation("IBM"))
        XCTAssertTrue(isAbbreviation("МФЦ,"))
        XCTAssertFalse(isAbbreviation("Ibm"))
        XCTAssertFalse(isAbbreviation("I"))
        XCTAssertNil(decide("GHBDTN", cyrKnows: ["привет"], latinKnows: ["hello"]))
        XCTAssertEqual(decide("ghbdtn", cyrKnows: ["привет"], latinKnows: ["hello"])?.out, "привет")
    }

    func testEditLearning() {
        let (latin, cyr) = makeLayouts()
        var e = EditLearning<FakeLayout>()
        e.corrected("ghbdtn", into: "привет", from: latin, to: cyr); e.edit()
        XCTAssertEqual(e.boundary("ghbdtn", verdict: nil), [.keep("ghbdtn")])
        _ = e.boundary("ghbdtn", verdict: .keep)                       // left as a keep: watched
        e.edit()
        XCTAssertEqual(e.boundary("ghbdtn", verdict: .keep), [.dropKeep("ghbdtn")])
        e.leftAlone("ghbdtn", cur: latin, enabled: [latin, cyr]); e.edit()
        XCTAssertEqual(e.boundary("привет", verdict: nil), [.convert("ghbdtn", to: "привет")])
        e.leftAlone("ghbdtn", cur: latin, enabled: [latin, cyr])
        XCTAssertEqual(e.boundary("привет", verdict: nil), [])           // no edit: moved on
    }

    func testAppExceptions() {
        var e = AppExceptions(auto: ["term", "figma"], hotkey: ["figma", "sketch"])
        XCTAssertEqual(e.rows, ["term", "figma", "sketch"])
        XCTAssertTrue(e.keysOff("figma"))
        XCTAssertFalse(e.keysOff("sketch"))                      // hotkey only: keys still read
        XCTAssertTrue(e.hotkeyOff("sketch") && !e.autoOff("sketch"))
        e.add("sketch")                                           // auto-correct off too now
        XCTAssertTrue(e.keysOff("sketch"))
        XCTAssertEqual(e.rows, ["term", "figma", "sketch"])
        e.add("code")                                             // a new app: both off
        XCTAssertTrue(e.keysOff("code"))
        e.remove(["code"])
        e.setHotkey("figma", off: false)
        XCTAssertFalse(e.keysOff("figma"))
        e.remove(["figma", "sketch"])
        XCTAssertEqual(e, AppExceptions(auto: ["term"], hotkey: []))
        e.setAuto("term", off: false)
        XCTAssertEqual(e.rows, [])
    }

    func testKeepsOldHotkeyDefaults() {
        let old = ["figma"]
        XCTAssertTrue(keepsOldHotkeyDefaults(seen: ["figma"], oldDefaults: old, ranBefore: true))    // v1.3.16 user
        XCTAssertTrue(keepsOldHotkeyDefaults(seen: nil, oldDefaults: old, ranBefore: true))          // older still
        XCTAssertFalse(keepsOldHotkeyDefaults(seen: nil, oldDefaults: old, ranBefore: false))        // new install
        XCTAssertFalse(keepsOldHotkeyDefaults(seen: ["figma", "term"], oldDefaults: old, ranBefore: true))   // migrated
    }

    func testAutoDecideWithoutAModelDoesNothing() {
        let (latin, cyr) = makeLayouts()
        XCTAssertNil(decideAutoTarget("ghbdtn", cur: latin, enabled: [latin, cyr], model: { _ in nil }))
    }

    // MARK: - learned words (the user's own verdicts)

    func testLearnedConvertOverridesThePlausibilityGates() {
        let (latin, cyr) = makeLayouts()
        // Junk both ways (no model knows it) — only the user's verdict converts it.
        let models = ["en": model(knowing: []), "uk": model(knowing: [])]
        let learned: (String) -> LearnedVerdict? = { $0 == "ghbdtn" ? .convert : nil }
        XCTAssertEqual(decideAutoTarget("ghbdtn", cur: latin, enabled: [latin, cyr],
                                        model: { models[$0] }, learned: learned)?.out, "привет")
        XCTAssertEqual(decideAutoTarget("ghbdtn,", cur: latin, enabled: [latin, cyr],
                                        model: { models[$0] }, learned: learned)?.out, "приветб")
    }

    func testLearnedKeepBlocksAConversion() {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: ["hello"]), "uk": model(knowing: ["привет"])]
        XCTAssertNil(decideAutoTarget("ghbdtn", cur: latin, enabled: [latin, cyr],
                                      model: { models[$0] }, learned: { _ in .keep }))
    }

    func testHotkeyMissesAreTheWordsAutoWouldLeave() {
        let (latin, cyr) = makeLayouts()
        // A phrase still in the wrong layout: every long word escaped auto mode,
        // "ghbdtn" included, though the engine would fix it on its own.
        let models = ["en": model(knowing: ["rfr"]), "uk": model(knowing: ["привет", "как"])]
        let misses = hotkeyMisses(replaced: "Ghbdtn rfr? d", out: "Привет как? в", src: latin, dst: cyr,
                                  enabled: [latin, cyr], model: { models[$0] })
        XCTAssertEqual(misses, ["ghbdtn", "rfr"])
        // A single word the engine would fix is not a miss.
        XCTAssertEqual(hotkeyMisses(replaced: "ghbdtn", out: "привет", src: latin, dst: cyr,
                                    enabled: [latin, cyr], model: { models[$0] }), [])
        // A short candidate auto would only fix next to a neighbour is a miss too.
        XCTAssertEqual(hotkeyMisses(replaced: "jr?", out: "ок,", src: latin, dst: cyr, enabled: [latin, cyr],
                                    model: { ["en": self.model(knowing: []), "uk": self.model(knowing: ["ок"])][$0] }), ["jr"])
        // A deliberate transliteration of correct text reads as junk: not learned;
        // nor is a single letter (no trigram to read).
        XCTAssertEqual(hotkeyMisses(replaced: "привет f", out: "ghbdtn а", src: cyr, dst: latin, enabled: [latin, cyr],
                                    model: { ["en": self.model(knowing: ["hello"]), "uk": self.model(knowing: ["привет"])][$0] }), [])
        XCTAssertEqual(learnedKey("Учше,"), "учше")
    }

    // MARK: - fixMixedWord (mid-word layout switch, hotkey path)

    private func fixMixed(_ w: String, cyrKnows: [String], latinKnows: [String],
                          curIsCyrillic: Bool) -> String? {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: latinKnows), "uk": model(knowing: cyrKnows)]
        return fixMixedWord(w, cur: curIsCyrillic ? cyr : latin, enabled: [latin, cyr],
                            model: { models[$0] })?.out
    }

    func testFixMixedWordFixesTheHeadWhenThatReadsBetter() {
        // "ghbвет": "ghb" typed before switching to Cyrillic -> "привет".
        XCTAssertEqual(fixMixed("ghbвет", cyrKnows: ["привет"], latinKnows: [], curIsCyrillic: true), "привет")
    }

    func testFixMixedWordFixesTheTailWhenThatReadsBetter() {
        // "прbdtn": the Latin tail was typed after forgetting to switch back.
        XCTAssertEqual(fixMixed("прbdtn", cyrKnows: ["привет"], latinKnows: [], curIsCyrillic: false), "привет")
    }

    func testFixMixedWordReadsPunctuationKeysAsLetters() {
        // "хлеб": "[k" typed on Latin ("[" is х), then the switch and "еб".
        XCTAssertEqual(fixMixed("[kеб", cyrKnows: ["хлеб"], latinKnows: [], curIsCyrillic: true), "хлеб")
    }

    func testConvertScriptRunsKeepsPunctuationAwayFromTheRun() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(convertScriptRuns("ghbвет,", src: latin, dst: cyr), "привет,")
        XCTAssertEqual(convertScriptRuns("[kеб", src: latin, dst: cyr), "хлеб")
    }

    func testPlanFixesAMixedWordSelectedWithItsSpace() {
        let (latin, cyr) = makeLayouts()
        let models = ["en": model(knowing: []), "uk": model(knowing: ["привет"])]
        let p = planRetype("ghbвет ", enabled: [latin, cyr], curIdx: 1, model: { models[$0] })
        XCTAssertEqual(p?.out, "привет ")
    }

    func testFixMixedWordIgnoresSingleScriptWords() {
        XCTAssertNil(fixMixed("ghbdtn", cyrKnows: ["привет"], latinKnows: [], curIsCyrillic: false))
    }

    // MARK: - planRetype / pickTarget (hotkey layout choice)

    private func plan(_ text: String, enabled: [FakeLayout], curIdx: Int)
        -> (out: String, dst: FakeLayout, src: FakeLayout)? {
        planRetype(text, enabled: enabled, curIdx: curIdx, model: { _ in nil })
    }

    func testPlanConvertsFromTheActiveLayout() {
        let (latin, cyr) = makeLayouts()
        let p = plan("ghbdtn", enabled: [latin, cyr], curIdx: 0)
        XCTAssertEqual(p?.out, "привет")
        XCTAssertEqual(p?.dst.script, .cyrillic)
    }

    func testPlanDetectsASwitchMadeAfterTyping() {
        // Cyrillic is active, but the text has no Cyrillic: it was typed on Latin,
        // and converts back into the active layout.
        let (latin, cyr) = makeLayouts()
        let p = plan("ghbdtn", enabled: [latin, cyr], curIdx: 1)
        XCTAssertEqual(p?.out, "привет")
        XCTAssertEqual(p?.dst.script, .cyrillic)
        XCTAssertEqual(p?.src.script, .latin)
    }

    func testPlanNeedsTwoLayouts() {
        let (latin, _) = makeLayouts()
        XCTAssertNil(plan("ghbdtn", enabled: [latin], curIdx: 0))
    }

    func testPlanPicksTheSameScriptLayoutWhoseModelReadsTheResult() {
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        let models = ["uk": model(knowing: ["привіт"]), "ru": model(knowing: ["привет"]), "en": model(knowing: [])]
        let plan = { (t: String) in planRetype(t, enabled: [latin, uk, ru], curIdx: 0, model: { models[$0] }) }
        XCTAssertEqual(plan("ghbdtn")?.dst.languageCode, "ru")
        XCTAssertEqual(plan("ghbdsn")?.dst.languageCode, "uk")
        // No models -> the positional rule (the second layout).
        XCTAssertEqual(planRetype("ghbdtn", enabled: [latin, uk, ru], curIdx: 0, model: { _ in nil })?.dst.languageCode, "uk")
    }

    func testPlanFallsBackToTheOtherScriptPastASameScriptTwin() {
        // [en, pl, uk] with Polish (Programmers) = the same keys as US: from pl the
        // positional pick is en, which converts nothing — the Cyrillic layout must win.
        let (latin, cyr) = makeLayouts()
        var pl = latin; pl.languageCode = "pl"
        let p = planRetype("ghbdtn", enabled: [latin, pl, cyr], curIdx: 1, model: { _ in nil })
        XCTAssertEqual(p?.out, "привет")
        XCTAssertEqual(p?.dst.script, .cyrillic)
    }

    func testRetypeAlternativesCycleTheOtherLayouts() {
        let (latin, uk) = makeLayouts()
        var ru = uk; ru.languageCode = "ru"
        let st = uk.charToStroke["і"]!
        ru.charToStroke["і"] = nil; ru.charToStroke["ы"] = st; ru.strokeToChar[st] = "ы"
        let models = ["uk": model(knowing: ["привіт"]), "ru": model(knowing: ["привет"]), "en": model(knowing: [])]
        // Typed "ghbdsn" on Latin; the hotkey chose uk ("привіт"): ru is the one alternative.
        let alts = retypeAlternatives("ghbdsn", enabled: [latin, uk, ru], srcIdx: 0, first: "привіт", model: { models[$0] })
        XCTAssertEqual(alts.map(\.out), ["привыт"])
        XCTAssertEqual(alts.first?.dst.languageCode, "ru")
        // Two layouts: nothing to cycle.
        XCTAssertTrue(retypeAlternatives("ghbdsn", enabled: [latin, uk], srcIdx: 0, first: "привіт", model: { models[$0] }).isEmpty)
        // Same keys (US vs Polish Programmers) give the same text: not an alternative.
        var pl = latin; pl.languageCode = "pl"
        XCTAssertEqual(retypeAlternatives("привіт", enabled: [latin, pl, uk], srcIdx: 2, first: "ghbdsn", model: { models[$0] }).count, 0)
    }

    func testPickTargetWithTwoLayoutsIsTheOther() {
        let (latin, cyr) = makeLayouts()
        XCTAssertEqual(pickTarget("x", enabled: [latin, cyr], curIdx: 0).script, .cyrillic)
        XCTAssertEqual(pickTarget("x", enabled: [latin, cyr], curIdx: 1).script, .latin)
    }

    func testPickTargetWithMoreLayoutsPrefersTheFirst() {
        let (latin, cyr) = makeLayouts()
        var second = cyr; second.languageCode = "ru"
        // Current is not first -> the first.
        XCTAssertEqual(pickTarget("x", enabled: [latin, cyr, second], curIdx: 2).languageCode, "en")
    }

    func testPickTargetFromTheFirstFollowsTheRestOfTheText() {
        let (latin, cyr) = makeLayouts()
        var german = latin; german.languageCode = "de"
        // Current is first (Latin); the text also holds Cyrillic, and exactly one
        // enabled layout is Cyrillic -> that one, not simply the second.
        XCTAssertEqual(pickTarget("ghbdtn привет", enabled: [latin, german, cyr], curIdx: 0).languageCode, "uk")
        // No other-script words -> the second.
        XCTAssertEqual(pickTarget("ghbdtn", enabled: [latin, german, cyr], curIdx: 0).languageCode, "de")
    }
}
