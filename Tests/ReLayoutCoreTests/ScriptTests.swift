import XCTest
@testable import ReLayoutCore

final class ScriptTests: XCTestCase {

    private func table(_ base: String, option: String = "") -> [KeyStroke: String] {
        var t: [KeyStroke: String] = [:]
        for (mods, layer) in [(UInt32(0), base), (UInt32(8), option)] {
            for (i, u) in layer.unicodeScalars.enumerated() { t[KeyStroke(keyCode: UInt16(i), mods: mods)] = String(u) }
        }
        return t
    }

    func testScriptOf() {
        XCTAssertEqual(scriptOf("q"), .latin)
        XCTAssertEqual(scriptOf("ß"), .latin)
        XCTAssertNil(scriptOf("×"))
        XCTAssertEqual(scriptOf("ї"), .cyrillic)
        XCTAssertEqual(scriptOf("ก"), .thai)
        XCTAssertEqual(scriptOf("α"), Script("Grek"))
        XCTAssertEqual(scriptOf("\u{1E922}"), Script("Adlm"))
        XCTAssertNil(scriptOf("7"))
        XCTAssertNil(scriptOf(","))
    }

    // Ilya Birman's English typography layout puts ѣ ѳ ѵ і on Option: still a Latin layout.
    func testLayoutScriptIgnoresModifierLayers() {
        XCTAssertEqual(layoutScript(table("qwe", option: "ѣѳѵі")), .latin)
        XCTAssertEqual(layoutScript(table("йцукенгшщзхъ", option: "qwe")), .cyrillic)
        XCTAssertEqual(layoutScript(table("ๆไำพะัีรนยบล", option: "abc")), .thai)
    }

    func testLayoutScriptFallsBackToAllLayers() {
        XCTAssertEqual(layoutScript(table("1234567890-=", option: "αβγ")), Script("Grek"))
        XCTAssertEqual(layoutScript(table("1234567890-=")), .common)
    }

    func testLayoutScriptTieGoesToFirstCode() {
        XCTAssertEqual(layoutScript(table("abйц")), .cyrillic)
        XCTAssertEqual(layoutScript(table("йцab")), .cyrillic)
    }
}

extension ScriptTests {
    struct L: AutoLayout {
        var charToStroke: [String: KeyStroke] = [:]
        var strokeToChar: [KeyStroke: String] = [:]
        var script: Script
        var languageCode: String?
    }

    func testAutoCorrectNeedsTwoScripts() {
        let en = L(script: .latin, languageCode: "en"), de = L(script: .latin, languageCode: "de")
        let ru = L(script: .cyrillic, languageCode: "ru"), th = L(script: .thai, languageCode: "th")
        XCTAssertTrue(autoCorrectAvailable([en, ru]))
        XCTAssertTrue(autoCorrectAvailable([ru, th]))
        XCTAssertFalse(autoCorrectAvailable([en, de]))
    }

    func testSpellWarmUpAsksEachLanguageInItsOwnScript() {
        let en = L(strokeToChar: table("asdfgh"), script: .latin, languageCode: "en")
        let ru = L(strokeToChar: table("фы;вапр", option: "ƒ"), script: .cyrillic, languageCode: "ru")
        let de = L(strokeToChar: table("ölkjhg"), script: .latin, languageCode: "de")
        let words = spellWarmUp([en, ru, de]).map { "\($0.lang) \($0.word)" }
        // uk: no layout of its own, but auto-correct asks its dictionary about any Cyrillic word.
        XCTAssertEqual(words, ["en asdfg", "de asdfg", "ru фывап", "uk фывап"])
    }

    func testSpellWarmUpSkipsALayoutWithoutLetters() {
        XCTAssertTrue(spellWarmUp([L(strokeToChar: table("123"), script: .common, languageCode: "en")]).isEmpty)
    }

    func testWordScriptPrefersTheNonLatinScript() {
        XCTAssertEqual(wordScript("ghjсто"), .cyrillic)
        XCTAssertEqual(wordScript("hello"), .latin)
        XCTAssertEqual(wordScript("ต่อ"), .thai)
        XCTAssertNil(wordScript("๙"))        // a Thai digit is no letter
        XCTAssertNil(wordScript("2024!"))
        XCTAssertEqual(wordScript("ghbdtnπ", among: [.latin, .cyrillic]), .latin)   // Option-layer π
    }

    func testDominantScriptOfThaiText() {
        XCTAssertEqual(dominantScript("้ำสสน ไม่"), .thai)
        XCTAssertTrue(textHasScript("hello ต่อ", .thai))
        XCTAssertFalse(textHasScript("hello", .thai))
    }
}
