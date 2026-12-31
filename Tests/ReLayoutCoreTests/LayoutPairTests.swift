import XCTest
@testable import ReLayoutCore

// Engine over real macOS layout tables beyond ABC <-> ЙЦУКЕН. Rows are the
// UCKeyTranslate output of the four ANSI letter/digit rows (no dead keys), copied
// verbatim; "·" marks a key that types nothing.
final class LayoutPairTests: XCTestCase {

    struct Table: AutoLayout {
        var charToStroke: [String: KeyStroke] = [:]
        var strokeToChar: [KeyStroke: String] = [:]
        var script = Script.common
        var languageCode: String?

        /// - Parameters: `base`/`shift` are " | "-joined physical rows; unicode scalars,
        ///   not Characters, so a Hebrew combining mark keeps its own key.
        init(_ base: String, shift: String = "") {
            for (mods, layer) in [(UInt32(2), shift), (UInt32(0), base)] where !layer.isEmpty {
                for (r, row) in layer.components(separatedBy: " | ").enumerated() {
                    for (c, u) in row.unicodeScalars.enumerated() where u != "·" {
                        let st = KeyStroke(keyCode: UInt16(r * 20 + c), mods: mods)
                        strokeToChar[st] = String(u)
                        charToStroke[String(u)] = st   // base written last: it wins
                    }
                }
            }
            script = layoutScript(strokeToChar)
        }
    }

    let abc = Table("`1234567890-= | qwertyuiop[]\\ | asdfghjkl;' | zxcvbnm,./",
                    shift: "~!@#$%^&*()_+ | QWERTYUIOP{}| | ASDFGHJKL:\" | ZXCVBNM<>?")
    let german = Table("<1234567890ß´ | qwertzuiopü+# | asdfghjklöä | yxcvbnm,.-",
                       shift: ">!\"§$%&/()=?` | QWERTZUIOPÜ*' | ASDFGHJKLÖÄ | YXCVBNM;:_")
    let french = Table("<&é\"'(§è!çà)- | azertyuiop^$` | qsdfghjklmù | wxcvbn,;:=",
                       shift: ">1234567890°_ | AZERTYUIOP¨*£ | QSDFGHJKLM% | WXCVBN?./+")
    let dvorak = Table("`1234567890[] | ',.pyfgcrl/=\\ | aoeuidhtns- | ;qjkxbmwvz")
    let czech = Table("\\+ěščřžýáíé=' | qwertyuiopú)¨ | asdfghjklů§ | zxcvbnm,.-")
    let polish = Table("<1234567890ż[ | qwertzuiopó(; | asdfghjklłą | yxcvbnm.,-")
    let turkish = Table("<1234567890*- | qwertyuıopğü, | asdfghjklşi | zxcvbnmöç.")
    let russianMac = Table("]1234567890-= | йцукенгшщзхъё | фывапролджэ | ячсмитьбю/",
                           shift: "[!\"№%:,.;()_+ | ЙЦУКЕНГШЩЗХЪЁ | ФЫВАПРОЛДЖЭ | ЯЧСМИТЬБЮ?")
    let russianPC = Table("ё1234567890-= | йцукенгшщзхъ\\ | фывапролджэ | ячсмитьбю.",
                          shift: "Ë!\"№;%:?*()_+ | ЙЦУКЕНГШЩЗХЪ/ | ФЫВАПРОЛДЖЭ | ЯЧСМИТЬБЮ,")
    let ukrainianPC = Table("ґ1234567890-= | йцукенгшщзхїʼ | фівапролджє | ячсмитьбю.",
                            shift: "Ґ!\"№;%:?*()_+ | ЙЦУКЕНГШЩЗХЇ₴ | ФІВАПРОЛДЖЄ | ЯЧСМИТЬБЮ,")
    let belarusian = Table("“1234567890-= | йцукенгшўзх'ё | фывапролджэ | ячсмітьбю/")
    let kazakh = Table("[\"әіңғ,.үұқөһ | йцукенгшщзхъё | фывапролджэ | ячсмитьбю/")
    let serbianLatin = Table("<1234567890/+ | qwertyuiopšđž | asdfghjklčć | zxcvbnm,.-")
    let serbian = Table("<1234567890’+ | љњертзуиопшђж | асдфгхјклчћ | ѕџцвбнм,.-")
    let georgian = Table("„1234567890-= | ქწერტყუიოპ[]\\ | ასდფგჰჯკლ;' | ზხცვბნმ,./",
                         shift: "“!@#$%^&*()_+ | ·ჭ·ღთ···`~{}| | ·შ····ჟ··:\" | ძ·ჩ····<>?")
    let greek = Table("`1234567890-= | ;ςερτυθιοπ[]\\ | ασδφγηξκλ΄' | ζχψωβνμ,./")
    let hebrew = Table(";1234567890-= | /׳קראטוןםפ][ֿ | שדגכעיחלךף, | זסבהנמצתץ.")
    let thai = Table("_ๅ/-ภถุึคตจขช | ๆไำพะัีรนยบลฃ | ฟหกดเ้่าสวง | ผปแอิืทมใฝ",
                     shift: "%+๑๒๓๔ู฿๕๖๗๘๙ | ๐\"ฎฑธํ๊ณฯญฐ,ฅ | ฤฆฏโฌ็๋ษศซ. | ()ฉฮฺ์?ฒฬฦ")
    let arabic = Table("ـ١٢٣٤٥٦٧٨٩٠-= | ضصثقفغعهخحجة\\ | شسيبلاتنمك؛ | ظطذدزرو،./")

    // MARK: Latin <-> Latin

    func testQwertyToQwertzUmlautsAndYZSwap() {
        XCTAssertEqual(convertWrong("Gr[-e", src: abc, dst: german), "Grüße")
        XCTAssertEqual(convertWrong("Y[rich", src: abc, dst: german), "Zürich")
        XCTAssertEqual(convertWrong("Grüße", src: german, dst: abc), "Gr[-e")
    }

    func testAzertyTypedWithQwertyHabits() {
        // m/a/z pressed where QWERTY has them: AZERTY prints ",", "q", "w".
        XCTAssertEqual(convertWrong(",qwe", src: french, dst: abc), "maze")
        XCTAssertEqual(transliterate("1", from: abc, to: french), "&")
    }

    func testDvorakPunctuationIsWordMaterial() {
        XCTAssertEqual(convertWrong("d.nnr", src: dvorak, dst: abc), "hello")
        XCTAssertEqual(convertWrong("jdpps", src: abc, dst: dvorak), "hello")
    }

    func testDigitRowLettersCzech() {
        XCTAssertEqual(convertWrong("p59li3", src: abc, dst: czech), "příliš")
    }

    func testPolishLettersOnPunctuationKeys() {
        XCTAssertEqual(convertWrong(";'ka", src: abc, dst: polish), "łąka")
    }

    func testTurkishDotlessI() {
        XCTAssertEqual(convertWrong("kiz", src: abc, dst: turkish), "kız")
        XCTAssertEqual(convertWrong("k'z", src: abc, dst: turkish), "kiz")
    }

    // MARK: Cyrillic

    func testCommaKeyDiffersBetweenMacAndPCRussian() {
        XCTAssertEqual(transliterate("ghbdtn?", from: abc, to: russianPC), "привет,")
        XCTAssertEqual(transliterate("ghbdtn?", from: abc, to: russianMac), "привет?")
        XCTAssertEqual(transliterate("ghbdtn^", from: abc, to: russianMac), "привет,")
    }

    func testRussianToUkrainianSameScript() {
        XCTAssertEqual(convertWrong("ыграшка", src: russianPC, dst: ukrainianPC), "іграшка")
        XCTAssertEqual(convertWrong("ъжак", src: russianPC, dst: ukrainianPC), "їжак")
    }

    func testBelarusianShortU() {
        XCTAssertEqual(convertWrong("ghfolf", src: abc, dst: belarusian), "праўда")
        XCTAssertEqual(convertWrong("czv]z", src: abc, dst: belarusian), "сям'я")
    }

    func testKazakhDigitRowLetters() {
        XCTAssertEqual(convertWrong("c2ktv", src: abc, dst: kazakh), "сәлем")
        XCTAssertTrue(mapsToWordChar("2", src: abc, dst: kazakh, connectors: false))
    }

    func testSerbianLatinToCyrillic() {
        XCTAssertEqual(convertWrong("ydravo", src: serbianLatin, dst: serbian), "здраво")
        XCTAssertEqual(convertWrong("љубав", src: serbian, dst: serbianLatin), "qubav")
    }

    // MARK: Latin -> other scripts

    func testLatinToGeorgian() {
        XCTAssertEqual(convertWrong("gamarjoba", src: abc, dst: georgian), "გამარჯობა")
    }

    func testLatinToGreekFinalSigma() {
        XCTAssertEqual(convertWrong("kalhmera", src: abc, dst: greek), "καλημερα")
        XCTAssertEqual(convertWrong("logow", src: abc, dst: greek), "λογος")
    }

    func testLatinToHebrewFinalMem() {
        XCTAssertEqual(convertWrong("akuo", src: abc, dst: hebrew), "שלום")
    }

    func testLatinToArabic() {
        XCTAssertEqual(convertWrong("lnpfh", src: abc, dst: arabic), "مرحبا")
    }

    func testLatinToThaiDigitRowKey() {
        XCTAssertEqual(convertWrong("9jv", src: abc, dst: thai), "ต่อ")
    }

    // "9" is ต on Thai: it joins a word typed on the wrong layout instead of ending
    // it, so the typed-word buffer holds "9jv" and the hotkey converts all of it.
    // Thai typed on the Thai layout that was meant to be English: "hello" is ้ำสสน.
    func testThaiToLatin() {
        XCTAssertEqual(convertWrong("้ำสสน", src: thai, dst: abc), "hello")
        XCTAssertEqual(convertWrong("ต่อ", src: thai, dst: abc), "9jv")
        XCTAssertEqual(convertWrong("ำ สนด", src: thai, dst: abc), "e lof")
    }

    // Thai text is not a Latin-layout mistake: ABC -> Thai leaves it, and digits stay.
    func testThaiTextIsNotRetypedFromLatin() {
        XCTAssertNil(convertWrong("ต่อ", src: abc, dst: thai))
        XCTAssertNil(convertWrong("2024", src: thai, dst: abc))
    }

    // Thai typed as meant for English: the leading ้ is a mark, still part of the word.
    func testThaiMarkFirstWordBuffersWhole() {
        var run = AutoRun()
        for k in ["้", "ำ", "ส", "ส", "น"] { _ = run.feed(k, mapsToLetter: { _ in false }) }
        XCTAssertEqual(run.word, "้ำสสน")
    }

    // "1+2" on the Thai layout is ๅ๙/: the Thai digit is a key of the word, and the
    // "/" trails it, so the hotkey takes all three.
    func testThaiNativeDigitStaysInTypedWord() {
        var run = AutoRun()
        for k in ["ๅ", "๙", "/"] { _ = run.feed(k, mapsToLetter: { _ in false }) }
        XCTAssertEqual(run.word + run.trail, "ๅ๙/")
        XCTAssertEqual(convertWrong("ๅ๙/", src: thai, dst: abc), "1+2")
    }

    func testThaiDigitRowKeyBuffersAsWordMaterial() {
        XCTAssertTrue(mapsToWordChar("9", src: abc, dst: thai, connectors: false))
        XCTAssertTrue(mapsToWordChar("j", src: abc, dst: thai, connectors: false))
        XCTAssertFalse(mapsToWordChar("9", src: abc, dst: german, connectors: false))
        XCTAssertFalse(mapsToWordChar("9", src: abc, dst: russianMac, connectors: false))
        var run = AutoRun()
        for k in ["9", "j", "v"] {
            _ = run.feed(k, mapsToLetter: { mapsToOtherScript($0, cur: self.abc, enabled: [self.abc, self.thai]) })
        }
        XCTAssertEqual(run.word, "9jv")
    }

    // MARK: Thai marks: several keys, one Character

    private func typed(_ keys: [String]) -> AutoRun {
        var run = AutoRun()
        for k in keys { _ = run.feed(k, stroke: thai.charToStroke[k], mapsToLetter: { _ in false }) }
        return run
    }

    private func hotkeyOut(_ run: AutoRun) -> String? {
        convertWrong(run.hotkeyTarget.text, src: thai, dst: abc, strokes: run.hotkeyStrokes)
    }

    func testThaiMarkKeepsStrokesAlignedWithCharacters() {
        let run = typed(["ต", "่", "อ"])
        XCTAssertEqual(run.hotkeyStrokes.count, 2)
        XCTAssertEqual(hotkeyOut(run), "9jv")
    }

    func testBackspaceErasesOneThaiKey() {
        var run = typed(["ต", "่"])
        run.backspace(wide: false)
        XCTAssertEqual(run.word, "ต")
        _ = run.feed("อ", stroke: thai.charToStroke["อ"], mapsToLetter: { _ in false })
        XCTAssertEqual(hotkeyOut(run), "9v")
    }

    func testThaiWordSurvivesSpaceAndBackspace() {
        var run = typed(["ต", "่", "อ", " "])
        XCTAssertEqual(hotkeyOut(run), "9jv")
        run.backspace(wide: false)
        XCTAssertEqual(run.word, "ต่อ")
        XCTAssertEqual(hotkeyOut(run), "9jv")
    }

    func testSuperscriptDigitEndsTheWord() {
        var run = AutoRun()
        for k in ["m", "²"] { _ = run.feed(k, mapsToLetter: { _ in false }) }
        XCTAssertEqual(run.word, "")
    }

    func testTypedUnitsAreKeysNotCharacters() {
        XCTAssertEqual(typedUnits("ต่อ"), ["ต", "่", "อ"])
        XCTAssertEqual(typedUnits("้ำสสน").count, 5)
        XCTAssertEqual(typedUnits("привет").count, 6)
        XCTAssertEqual(typedUnits("👍🏽").count, 1)
        XCTAssertEqual(typedUnits("👨‍👩‍👧").count, 1)
        XCTAssertEqual(typedUnits("1️⃣").count, 1)
        XCTAssertEqual(typedUnits("a\r\nb").count, 3)
    }

    // Backspace counts per text taken from CoreFoundation's backward-deletion clusters.
    func testTypedUnitsFollowBackspaceClusters() {
        XCTAssertEqual(typedUnits("e\u{301}").count, 1)
        XCTAssertEqual(typedUnits("за\u{301}мок").count, 5)
        XCTAssertEqual(typedUnits("\u{1112}\u{1161}\u{11AB}").count, 1)
        XCTAssertEqual(typedUnits("क्ष").count, 3)
        XCTAssertEqual(typedUnits("بَ").count, 2)
        XCTAssertEqual(typedUnits("שָׁ").count, 3)
    }

    // Counted with NSTextView.deleteBackward: the mark decides, not the letter under it.
    func testTypedUnitsSplitByTheMarkNotTheBase() {
        XCTAssertEqual(typedUnits("a\u{E49}").count, 2)
        XCTAssertEqual(typedUnits("\u{AC00}\u{11A8}").count, 1)
        XCTAssertEqual(typedUnits("\u{561}\u{301}").count, 1)
        XCTAssertEqual(typedUnits("\u{2C61}\u{301}").count, 1)
    }

    func testScriptMarkIsToldFromAGeneralOne() {
        XCTAssertTrue(hasScriptMark("้ำสสน"))
        XCTAssertTrue(hasScriptMark("ต่อ"))
        XCTAssertTrue(hasScriptMark("ำสส"))
        XCTAssertFalse(hasScriptMark("สสน"))
        XCTAssertFalse(hasScriptMark("ๅ๙/"))
        XCTAssertFalse(hasScriptMark("e\u{301}"))
        XCTAssertFalse(hasScriptMark("привет hello"))
    }

    // Kana, Zhuyin and 2-Set Korean type a–z on Option: still not Latin layouts.
    func testLatinOnOptionLayerKeepsThirdScriptConversion() {
        var layout = thai
        let optionA = KeyStroke(keyCode: 40, mods: 8)
        layout.strokeToChar[optionA] = "a"; layout.charToStroke["a"] = optionA
        XCTAssertEqual(convertWrong("้ำสสน", src: layout, dst: abc), "hello")
    }

    // π sits on the Option layer of a Latin layout: it is not that layout's mistake.
    func testOptionLayerLetterOfLatinLayoutIsLeftAlone() {
        let optionP = KeyStroke(keyCode: 29, mods: 8)
        var latin = abc, cyrillic = russianMac
        latin.strokeToChar[optionP] = "π"; latin.charToStroke["π"] = optionP
        cyrillic.strokeToChar[optionP] = "’"; cyrillic.charToStroke["’"] = optionP
        XCTAssertNil(convertWrong("π", src: latin, dst: cyrillic))
        XCTAssertEqual(convertWrong("ghbdtn π", src: latin, dst: cyrillic), "привет π")
    }

    func testEraseCountsOneBackspacePerKey() {
        var thaiRun = AutoRun(), emojiRun = AutoRun()
        XCTAssertEqual(thaiRun.plan(raw: "้ำสสน", out: "hello", script: .latin, trusted: true)?.erase, 5)
        XCTAssertEqual(emojiRun.plan(raw: "ghbdtn👍🏽", out: "привет👍🏽", script: .cyrillic, trusted: true)?.erase, 7)
        var again = PressAgain<Int, Int>()
        again.record(Conversion(original: "9jv", typed: "ต่อ", src: 0, alternatives: [("x", 1)]), since: again.mark)
        guard case .retarget(let erase, _, _, _)? = again.next() else { return XCTFail("no retarget") }
        XCTAssertEqual(erase, 3)
    }

    // Thai typed, then the layout switched to Latin: the hotkey takes Thai as the
    // text's own script and retypes it on the current layout.
    func testHotkeyAfterSwitchFromThaiConvertsTheThaiText() {
        let p = planRetype("้ำสสน", enabled: [abc, russianMac, thai], curIdx: 0, model: { _ in nil })
        XCTAssertEqual(p?.out, "hello")
        XCTAssertEqual(p?.src.script, .thai)
        XCTAssertEqual(p?.dst.script, .latin)
    }

    func testMixedScriptWordNeedsBothScriptsEnabled() {
        XCTAssertTrue(isMixedScriptWord("helλο", enabled: [abc, greek]))
        XCTAssertFalse(isMixedScriptWord("helλο", enabled: [abc, russianMac]))
        XCTAssertTrue(isMixedScriptWord("ghjсто", enabled: [abc, russianMac]))
        XCTAssertTrue(isMixedScriptWord("[jhошо", enabled: [abc, russianMac]))
        XCTAssertFalse(isMixedScriptWord("hλп", enabled: [abc, greek, russianMac]))
        XCTAssertFalse(isMixedScriptWord("hello", enabled: [abc, greek]))
    }

    func testKeysThatTypeALetterOfAnotherEnabledScript() {
        XCTAssertTrue(mapsToOtherScript("9", cur: abc, enabled: [abc, thai]))
        XCTAssertTrue(mapsToOtherScript(",", cur: abc, enabled: [abc, russianMac]))
        XCTAssertFalse(mapsToOtherScript(";", cur: abc, enabled: [abc, german]))   // ö: same script
        XCTAssertFalse(mapsToOtherScript("-", cur: abc, enabled: [abc, russianMac]))
        XCTAssertFalse(mapsToOtherScript("9", cur: abc, enabled: [abc, russianMac]))
        XCTAssertFalse(mapsToOtherScript(".", cur: russianPC, enabled: [russianPC, german]))   // German "-"
        XCTAssertTrue(mapsToOtherScript("2", cur: russianPC, enabled: [russianPC, french]))    // AZERTY é
        XCTAssertFalse(mapsToOtherScript("3", cur: russianPC, enabled: [russianPC, french]))   // AZERTY "
        XCTAssertFalse(mapsToOtherScript("2", cur: russianPC, enabled: [russianPC, german]))
        XCTAssertFalse(mapsToOtherScript("2", cur: abc, enabled: [abc, french]))               // same script
        XCTAssertFalse(mapsToOtherScript("\\", cur: russianPC, enabled: [russianPC, ukrainianPC]))   // ʼ: same script
    }

    /// Types `text` on the Russian layout with French enabled, as the platforms feed it.
    private func typedWithFrench(_ text: String) -> (run: AutoRun, last: AutoRun.Event) {
        var run = AutoRun(), last = AutoRun.Event.none
        for c in text.map(String.init) {
            let inNumber = run.inNumber
            last = run.feed(c, stroke: russianPC.charToStroke[c], mapsToLetter: {
                mapsToOtherScript($0, cur: russianPC, enabled: [russianPC, french], inNumber: inNumber) })
        }
        return (run, last)
    }

    // French é è ç à are the 2 7 9 0 keys of AZERTY.
    func testFrenchWordTypedOverTheDigitRowIsOneWord() {
        for (typed, word) in [("2сщду", "école"), ("в2о0", "déjà"), ("акйт9йшы", "français")] {
            let run = typedWithFrench(typed).run
            XCTAssertEqual(run.hotkeyTarget.text, typed)
            XCTAssertEqual(planRetype(typed, enabled: [russianPC, french], curIdx: 0, model: { _ in nil },
                                      strokes: run.hotkeyStrokes)?.out, word)
            XCTAssertEqual(typedWithFrench(typed + " ").last, .boundary(word: typed, trail: ""))
            XCTAssertNotNil(autoWordCore(typed, src: russianPC, dst: french), typed)
        }
    }

    // "32" is a number to its last digit: "32сщкуы" is "32cores", not "3écores".
    func testADigitInsideANumberIsNoLetter() {
        for typed in ["32сщкуы", "12сщкуы", "812сщкуы"] {
            XCTAssertEqual(typedWithFrench(typed).run.hotkeyTarget.text, "сщкуы", typed)
        }
        var run = typedWithFrench("3").run
        XCTAssertTrue(run.inNumber)
        run.backspace(wide: false)
        XCTAssertFalse(run.inNumber)
        run = typedWithFrench("3").run
        run.reset()   // a click
        XCTAssertFalse(run.inNumber)
        XCTAssertFalse(typedWithFrench("3 ").run.inNumber)
        run = typedWithFrench("32").run   // only the 2 is deleted
        run.backspace(wide: false)
        XCTAssertTrue(run.inNumber)
        XCTAssertTrue(typedWithFrench("1.").run.inNumber)
        XCTAssertFalse(typedWithFrench(".").run.inNumber)
    }

    func testNumbersStayNumbersNextToFrench() {
        for w in ["2мг", "20", "2020", "7я", "90х", "2го"] { XCTAssertNil(autoWordCore(w, src: russianPC, dst: french), w) }
        XCTAssertNil(planRetype("2020", enabled: [russianPC, french], curIdx: 0, model: { _ in nil }))
    }

    // "20" after a fixed word does not ride along with the next fix as "éà".
    func testANumberBreaksTheShortWordChain() {
        var run = AutoRun(), edits = EditLearning<Table>(), learned = LearnedWords(), chain: Table?
        func word(_ w: String, fixed: Bool) -> Bool {
            for c in (w + " ").map(String.init) {
                _ = run.feed(c, stroke: russianPC.charToStroke[c], mapsToLetter: { mapsToOtherScript($0, cur: russianPC, enabled: [russianPC, french]) })
            }
            _ = evaluateBoundary(word: w, trail: "", cur: russianPC, enabled: [russianPC, french], run: &run, edits: &edits,
                                 learned: &learned, chainTarget: &chain, excluded: { false }) { w, keys, _ in
                fixed ? (french, transliterate(w, from: russianPC, to: french, strokes: keys), false) : nil }
            return run.previous != nil
        }
        XCTAssertTrue(word("ифтыщку", fixed: true))
        XCTAssertFalse(word("20", fixed: false))
        for number in ["2-0", "2г"] {
            XCTAssertTrue(word("ифтыщку", fixed: true))
            XCTAssertFalse(word(number, fixed: false), number)
        }
    }

    func testSpellJudgesCapitalsTypedOnTheWrongLayout() {
        var ru = russianPC, en = abc
        ru.languageCode = "ru"; en.languageCode = "en"
        func typed(_ w: String, _ words: Set<String>) -> String? {
            spellCheckedTarget(w, cur: en, enabled: [ru, en], decided: nil, model: { _ in nil },
                               isWord: { w, _ in words.contains(w) })?.out
        }
        XCTAssertEqual(typed("Vjcrdf", ["Москва"]), "Москва")
        XCTAssertEqual(typed("vjcrdf", ["Москва"]), "москва")
        XCTAssertNil(typed("Vjcrdf", ["Москва", "Vjcrdf"]))
        // A capital inside the word is not folded: "мОсква" is no word.
        XCTAssertNil(typed("vJcrdf", ["москва", "Москва"]))
        // All capitals: an abbreviation, left alone.
        XCTAssertNil(typed("VJCRDF", ["МОСКВА", "Москва"]))
    }

    func testSpellTriesTheNextLayoutWhenTheTrigramsRejectOne() {
        var ru = russianPC, en = abc, fr = french
        ru.languageCode = "ru"; en.languageCode = "en"; fr.languageCode = "fr"
        func knowing(_ w: String) -> TrigramModel {
            let chars = Array("^^" + w + "$")
            return TrigramModel(text: (["floor -5.0"] + (2..<chars.count).map { "\(String(chars[($0 - 2)...$0])) -1.0" }).joined(separator: "\n"))!
        }
        // The same keys are "aqw" on ABC, junk to the models, and "qaz" on AZERTY.
        let models = ["ru": knowing("фйц"), "en": knowing("hello"), "fr": knowing("qaz")]
        let r = spellCheckedTarget("фйц", cur: ru, enabled: [ru, en, fr], decided: nil, model: { models[$0] },
                                   isWord: { w, _ in ["aqw", "qaz"].contains(w) })
        XCTAssertEqual(r?.out, "qaz")
        XCTAssertEqual(r?.target.languageCode, "fr")
    }

    // The digit-row readings ("2сщду" is "école") leave notes too, and no text in them.
    func testDigitRowNotesHoldNoText() {
        var ru = russianPC, fr = french
        ru.languageCode = "ru"; fr.languageCode = "fr"
        func knowing(_ w: String) -> TrigramModel {
            let chars = Array("^^" + w + "$")
            return TrigramModel(text: (["floor -5.0"] + (2..<chars.count).map { "\(String(chars[($0 - 2)...$0])) -1.0" }).joined(separator: "\n"))!
        }
        for (w, frKnows) in [("2сщду", "école"), ("2ещд", "tol"), ("ещд2", "tol"), ("сщ2", "co")] {
            let models = ["ru": knowing("привет"), "fr": knowing(frKnows)]
            for learned in [nil, .convert] as [LearnedVerdict?] {
                var notes: [String] = []
                _ = autoDecision(w, cur: ru, enabled: [ru, fr], model: { models[$0] }, learned: { _ in learned },
                                 sameScript: false, spell: { _, _ in false }) { notes.append($0) }
                let all = notes.joined(separator: " ")
                XCTAssertEqual(notes.first, "digits at the edge, read as letters:", w)
                XCTAssertTrue(all.allSatisfy(\.isASCII) && (frKnows.count < 3 || !all.contains(frKnows)), "\(w): \(all)")
            }
        }
    }

    // With English enabled too, its words next to a number are not French ones.
    func testANumberNextToAnEnglishWordStaysANumber() throws {
        let models = try ["ru", "en", "fr"].reduce(into: [String: TrigramModel]()) { m, lang in
            let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources/trigram/\(lang).txt")
            m[lang] = TrigramModel(text: try String(contentsOf: file, encoding: .utf8))
        }
        var ru = russianPC, en = abc, fr = french
        ru.languageCode = "ru"; en.languageCode = "en"; fr.languageCode = "fr"
        func decided(_ w: String, _ verdicts: [String: LearnedVerdict] = [:], _ spell: SpellCheck? = nil) -> String? {
            autoDecision(w, cur: ru, enabled: [ru, en, fr], model: { models[$0] }, learned: { verdicts[$0] }, sameScript: false, spell: spell)?.out
        }
        XCTAssertNil(decided("200шеуьы", ["200шеуьы": .keep]))   // undone once
        XCTAssertNil(decided("сщ2"))                             // co2
        XCTAssertEqual(decided("2еуыеы", [:], { w, _ in w == "tests" }), "étests")
        XCTAssertEqual(decided("22дшеу", [:], { w, _ in w == "élite" }), "22lite")
        XCTAssertEqual(decided("сд2", ["сд": .convert]), "clé")  // taught by the user
        XCTAssertEqual(decided("200шеуьы"), "200items")
        XCTAssertNil(decided("еуые2"))          // test2, not testé
        XCTAssertNil(decided("2мг"))
        XCTAssertNil(decided("2ше"))            // "it" alone waits for a neighbour, so "2it" does too
        XCTAssertEqual(decided("2сщду"), "école")
        XCTAssertEqual(decided("в2о0"), "déjà")
        XCTAssertEqual(decided("шеуьы"), "items")
    }

    // Greek and Georgian keys follow QWERTY by sound and Hebrew words are short, so a word can
    // read as one in both scripts: these scripts take a wider margin (`autoScriptMargins`).
    // Georgian has 33 letters on 26 keys: seven are on Shift, so its Latin reading has capitals
    // inside, and a Georgian letter typed for a capital stays as it is (its capital is Mtavruli).
    func testScriptsWithAWiderMargin() throws {
        let models = try ["en", "ka", "he", "el"].reduce(into: [String: TrigramModel]()) { m, lang in
            let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("../../Resources/trigram/\(lang).txt")
            m[lang] = TrigramModel(text: try String(contentsOf: file, encoding: .utf8))
        }
        var en = abc, ka = georgian, he = hebrew, el = greek
        en.languageCode = "en"; ka.languageCode = "ka"; he.languageCode = "he"; el.languageCode = "el"
        func decided(_ w: String, on cur: Table, with other: Table) -> String? {
            decideAutoTarget(w, cur: cur, enabled: [cur, other], model: { models[$0] },
                             strokes: w.map { cur.charToStroke[String($0)] })?.out
        }
        XCTAssertEqual(decided("saqarTvelo", on: en, with: ka), "საქართველო")
        XCTAssertEqual(decided("SeiZleba", on: en, with: ka), "შეიძლება")
        XCTAssertEqual(decided("ტჰროუგჰ", on: ka, with: en), "through")
        XCTAssertNil(decided("america", on: en, with: ka))
        XCTAssertNil(decided("ონლაინ", on: ka, with: en))

        XCTAssertEqual(decided("akuo", on: en, with: he), "שלום")
        XCTAssertEqual(decided("יקךךם", on: he, with: en), "hello")
        XCTAssertNil(decided("yuck", on: en, with: he))
        XCTAssertNil(decided("יקרא", on: he, with: en))

        XCTAssertEqual(decided("uelv", on: en, with: el), "θελω")
        XCTAssertEqual(decided("τηροθγη", on: el, with: en), "through")
        XCTAssertNil(decided("santa", on: en, with: el))
        XCTAssertNil(decided("στριτ", on: el, with: en))
    }

    // The Windows numpad is in no layout's table: its "." is not the key of ю, its 2 not é.
    func testAKeyOnNeitherLayoutKeepsItsCharacter() {
        let numpad = KeyStroke(keyCode: 0xE06E, mods: 0)
        let word = "ghbdtn".map { abc.charToStroke[String($0)] }
        XCTAssertEqual(transliterate("ghbdtn.", from: abc, to: russianMac, strokes: word + [numpad]), "привет.")
        XCTAssertEqual(transliterate("ghbdtn.", from: abc, to: russianMac, strokes: word + [nil]), "приветю")
        XCTAssertEqual(transliterate("2", from: russianPC, to: french, strokes: [numpad]), "2")
    }

    // AZERTY has é on the "2" key: a number typed on Russian stays a number.
    func testDigitsStayDigitsTowardALatinLayout() {
        XCTAssertEqual(planRetype("в 2020 году", enabled: [russianPC, french], curIdx: 0, model: { _ in nil })?.out,
                       "d 2020 ujle")
    }

    // German has ö on the US ";" key: typed for a Latin layout, punctuation stays punctuation.
    func testPunctuationIsNoLatinLetterFromAnotherLayout() {
        XCTAssertNil(autoWordCore("sch;n", src: abc, dst: german))
        XCTAssertNotNil(autoWordCore("ghbdtn,", src: abc, dst: russianMac))
    }

    func testDigitsStayDigitsTowardThai() {
        XCTAssertEqual(convertWrong("hello 2024", src: abc, dst: thai), "้ำสสน 2024")
    }

    // An Option-layer π is no Greek word without a Greek layout: the text is still Latin.
    func testStrayLetterOfAnotherScriptKeepsTheSwitchBack() {
        XCTAssertEqual(planRetype("ghbdtn π", enabled: [abc, russianMac], curIdx: 1, model: { _ in nil })?.out,
                       "привет π")
        XCTAssertTrue(isMixedScriptWord("ghjсто", enabled: [abc, russianMac]))
        XCTAssertTrue(isMixedScriptWord("ghjстоπ", enabled: [abc, russianMac]))
    }

    // A word left alone is watched for its retype on the script with a model, not on Thai.
    func testLeftAloneWatchesTheScriptWithBuiltInLanguages() {
        var e = EditLearning<Table>()
        e.leftAlone("ghbdtn", cur: abc, enabled: [abc, thai, russianMac]); e.edit()
        XCTAssertEqual(e.boundary("привет", verdict: nil), [.convert("ghbdtn", to: "привет")])
    }
}
