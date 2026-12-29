import XCTest
@testable import ReLayoutCore

final class DictionariesTests: XCTestCase {
    func testALocaleTakesItsOwnBasicTypingFeature() {
        XCTAssertEqual(windowsBasicTypingTag(locale: "uk-UA"), "uk-UA")
        XCTAssertEqual(windowsBasicTypingTag(locale: "en-GB"), "en-GB")
        XCTAssertEqual(windowsBasicTypingTag(locale: "en-gb"), "en-GB")
        XCTAssertEqual(windowsBasicTypingTag(locale: "sr-Cyrl-RS"), "sr-CYRL-RS")
        XCTAssertEqual(windowsBasicTypingTag(locale: "sr-Latn-RS"), "sr-LATN-RS")
        XCTAssertEqual(windowsBasicTypingTags.count, 123)
        XCTAssertEqual(Set(windowsBasicTypingTags).count, 123)
        XCTAssertTrue(windowsBasicTypingTags.contains("en-US") && windowsBasicTypingTags.contains("pl-PL"))
    }

    func testALocaleWithoutItsOwnTakesTheLanguages() {
        XCTAssertEqual(windowsBasicTypingTag(locale: "ru-UA"), "ru-RU")
        XCTAssertEqual(windowsBasicTypingTag(locale: "en-NZ"), "en-AU")
        // The language's home region before the first in the list: Swiss spelling has no "ß".
        XCTAssertEqual(windowsBasicTypingTag(locale: "de-AT"), "de-DE")
        XCTAssertEqual(windowsBasicTypingTag(locale: "fr-LU"), "fr-FR")
    }

    func testTheFallbackKeepsTheScript() {
        XCTAssertEqual(windowsBasicTypingTag(locale: "sr-Latn-BA"), "sr-LATN-RS")
        XCTAssertEqual(windowsBasicTypingTag(locale: "sr-Cyrl-ME"), "sr-CYRL-RS")
        XCTAssertNil(windowsBasicTypingTag(locale: "uz-Cyrl-UZ"))
        XCTAssertNil(windowsBasicTypingTag(locale: "az-Cyrl-AZ"))
        XCTAssertNil(windowsBasicTypingTag(locale: "bs-Cyrl-BA"))
    }

    func testTheInstallLineStopsAtTheFirstFailure() {
        XCTAssertEqual(windowsDictionaryInstallParameters(system: "C:\\Windows\\System32", tags: ["uk-UA", "ru-RU"]),
                       "/d /c \"C:\\Windows\\System32\\dism.exe /Online /Add-Capability /CapabilityName:Language.Basic~~~uk-UA~0.0.1.0 /NoRestart /Quiet"
                       + " && C:\\Windows\\System32\\dism.exe /Online /Add-Capability /CapabilityName:Language.Basic~~~ru-RU~0.0.1.0 /NoRestart /Quiet\"")
    }

    func testNothingUnlistedReachesTheElevatedLine() {
        let system = "C:\\Windows\\System32"
        XCTAssertNil(windowsDictionaryInstallParameters(system: system, tags: []))
        XCTAssertNil(windowsDictionaryInstallParameters(system: system, tags: ["uk-UA", "xx-XX"]))
        XCTAssertNil(windowsDictionaryInstallParameters(system: system, tags: ["uk-UA & calc"]))
        XCTAssertNil(windowsDictionaryInstallParameters(system: "", tags: ["uk-UA"]))
        for bad in ["C:\\Program Files", "C:\\a&b", "C:\\a\"b", "C:\\%TEMP%", "C:\\a^b"] {
            XCTAssertNil(windowsDictionaryInstallParameters(system: bad, tags: ["uk-UA"]), bad)
        }
    }

    func testAnInstallOutcome() {
        XCTAssertEqual(dictionaryInstallOutcome(code: 0, missing: false), .done)
        XCTAssertEqual(dictionaryInstallOutcome(code: 0, missing: true), .noDictionary)
        XCTAssertEqual(dictionaryInstallOutcome(code: 3010, missing: false), .restart)
        XCTAssertEqual(dictionaryInstallOutcome(code: 1223, missing: true), .cancelled)
        XCTAssertEqual(dictionaryInstallOutcome(code: 0x800f0954, missing: true), .failed(0x800f0954))
    }

    func testALanguageWindowsHasNoFeatureForHasNone() {
        XCTAssertNil(windowsBasicTypingTag(locale: "eo-001"))
        XCTAssertNil(windowsBasicTypingTag(locale: "fy-NL"))
        // "fil-PH" is not Finnish, "fi" is not Filipino.
        XCTAssertEqual(windowsBasicTypingTag(locale: "fi-FI"), "fi-FI")
        XCTAssertEqual(windowsBasicTypingTag(locale: "fil-PH"), "fil-PH")
        XCTAssertNil(windowsBasicTypingTag(locale: "f-XX"))
    }

    func testTheCapabilityNameIsWhatDismTakes() {
        XCTAssertEqual(windowsBasicTypingCapability("uk-UA"), "Language.Basic~~~uk-UA~0.0.1.0")
        XCTAssertTrue(windowsBasicTypingTags.allSatisfy { $0.allSatisfy { $0.isASCII && ($0.isLetter || $0 == "-") } })
    }

    func testWhatARowSaysAboutADictionary() {
        XCTAssertEqual(dictionaryCheck(inSystem: true, seen: true, answers: true), .used)
        XCTAssertEqual(dictionaryCheck(inSystem: true, seen: true, answers: false), .silent)
        XCTAssertEqual(dictionaryCheck(inSystem: false, seen: true, answers: false), .silent)
        XCTAssertEqual(dictionaryCheck(inSystem: true, seen: false, answers: false), .restart)
        XCTAssertEqual(dictionaryCheck(inSystem: false, seen: false, answers: false), .missing)
        // A dictionary the program does not see cannot be the one that answered.
        XCTAssertEqual(dictionaryCheck(inSystem: true, seen: false, answers: true), .restart)
    }

    func testHunspellFilesNameTheirLanguage() {
        XCTAssertEqual(hunspellDictionaryLanguages(files: ["ka.aff", "ka.dic", "pt_BR.dic", "pt_BR.aff", "en-GB.aff", "en-GB.dic"]),
                       ["ka", "pt", "en"])
        // A word list without its affix file is not a dictionary, nor is the system's own data.
        XCTAssertEqual(hunspellDictionaryLanguages(files: ["hy.dic", "LocalDictionary", "dynamic-counts.dat", "uk.aff"]), [])
        XCTAssertEqual(hunspellDictionaryLanguages(files: ["KA.dic", "KA.aff", "x.dic", "x.aff", "words.dic", "words.aff", "к.dic", "к.aff"]),
                       ["ka"])
    }

    func testPickedHunspellFileNamesItsPair() {
        XCTAssertEqual(hunspellPair(picked: "/d/uk_UA.dic").map { [$0.aff, $0.dic] }, ["/d/uk_UA.aff", "/d/uk_UA.dic"])
        XCTAssertEqual(hunspellPair(picked: "/d/ka.aff").map { [$0.aff, $0.dic] }, ["/d/ka.aff", "/d/ka.dic"])
        XCTAssertEqual(hunspellPair(picked: "/d/KA.AFF").map { [$0.aff, $0.dic] }, ["/d/KA.AFF", "/d/KA.DIC"])
        XCTAssertNil(hunspellPair(picked: "/d/ka.oxt"))
        XCTAssertNil(hunspellPair(picked: "/d/.dic"))
        XCTAssertNil(hunspellPair(picked: ".aff"))
    }

    func testSpellingFolderNamesAreTheLanguageCode() {
        XCTAssertEqual(hunspellFileNames(language: "UK").map { [$0.aff, $0.dic] }, ["uk.aff", "uk.dic"])
        XCTAssertEqual(hunspellFileNames(language: "haw").map { [$0.aff, $0.dic] }, ["haw.aff", "haw.dic"])
        // The names become a path: nothing but a bare code passes.
        for bad in ["", "k", "zh-Hans", "../x", "ka/", "k.", "ukr1", "уk"] { XCTAssertNil(hunspellFileNames(language: bad), bad) }
        // A copy made under these names is read back as that language.
        let names = hunspellFileNames(language: "ka")!
        XCTAssertEqual(hunspellDictionaryLanguages(files: [names.aff, names.dic]), ["ka"])
    }
}
