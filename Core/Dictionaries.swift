/// The locales Windows has a "Basic typing" language feature for, which is what brings
/// a system spelling dictionary: the names `Get-WindowsCapability -Online -Name "Language.Basic*"`
/// lists on Windows 11 build 26300.
public let windowsBasicTypingTags = [
    "af-ZA", "am-ET", "ar-SA", "as-IN", "az-LATN-AZ", "ba-RU", "be-BY", "bg-BG", "bn-BD", "bn-IN", "br-FR",
    "bs-LATN-BA", "ca-ES", "cs-CZ", "cy-GB", "da-DK", "de-CH", "de-DE", "el-GR", "en-AU", "en-CA", "en-GB",
    "en-IN", "en-US", "es-ES", "es-MX", "es-US", "et-EE", "eu-ES", "fa-IR", "fi-FI", "fil-PH", "fo-FO",
    "fr-BE", "fr-CA", "fr-CH", "fr-FR", "ga-IE", "gd-GB", "gl-ES", "gu-IN", "ha-LATN-NG", "haw-US", "he-IL",
    "hi-IN", "hr-HR", "hu-HU", "hy-AM", "id-ID", "ig-NG", "is-IS", "it-IT", "ja-JP", "ka-GE", "kk-KZ",
    "kl-GL", "km-KH", "kn-IN", "ko-KR", "kok-DEVA-IN", "ky-KG", "lb-LU", "lo-LA", "lt-LT", "lv-LV", "mi-NZ",
    "mk-MK", "ml-IN", "mn-MN", "mr-IN", "ms-BN", "ms-MY", "mt-MT", "my-MM", "nb-NO", "ne-NP", "nl-NL",
    "nn-NO", "nso-ZA", "or-IN", "pa-ARAB-PK", "pa-IN", "pl-PL", "ps-AF", "pt-BR", "pt-PT", "quc-LATN-GT",
    "quz-LATN-BO", "rm-CH", "ro-RO", "ru-RU", "rw-RW", "sah-RU", "sd-ARAB-PK", "si-LK", "sk-SK", "sl-SI",
    "so-SO", "sq-AL", "sr-CYRL-RS", "sr-LATN-RS", "sv-SE", "sw-KE", "ta-IN", "te-IN", "tg-CYRL-TJ", "th-TH",
    "tk-TM", "tn-ZA", "tr-TR", "tt-RU", "ug-CN", "uk-UA", "ur-PK", "uz-LATN-UZ", "vi-VN", "wo-SN", "xh-ZA",
    "yo-NG", "zh-CN", "zh-HK", "zh-TW", "zu-ZA",
]

/// The Basic typing feature that serves a layout's locale ("uk-UA"): the locale's own,
/// else one of its language and script, the language's home region first ("de-AT" takes
/// "de-DE"). Nil when Windows offers none.
public func windowsBasicTypingTag(locale: String) -> String? {
    func parts(_ tag: String) -> (language: String, script: String?) {
        let p = tag.lowercased().split(separator: "-").map(String.init)
        return (p.first ?? "", p.dropFirst().first { $0.count == 4 })
    }
    if let own = windowsBasicTypingTags.first(where: { $0.lowercased() == locale.lowercased() }) { return own }
    let wanted = parts(locale)
    let kin = windowsBasicTypingTags.filter { parts($0) == wanted || (wanted.script == nil && parts($0).language == wanted.language) }
    return kin.first { $0.lowercased() == wanted.language + "-" + wanted.language } ?? kin.first
}

/// The capability name of a Basic typing feature, as DISM takes it.
public func windowsBasicTypingCapability(_ tag: String) -> String { "Language.Basic~~~\(tag)~0.0.1.0" }

/// The `cmd.exe` parameters that install the Basic typing features `tags` with the DISM
/// of the system directory `system`, stopping at the first failure so the exit code is
/// its code. Nil when a tag is not in the table or `system` has a character that would
/// need quoting: the line runs elevated.
public func windowsDictionaryInstallParameters(system: String, tags: [String]) -> String? {
    guard !system.isEmpty, system.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == ":" || $0 == "\\") }),
          !tags.isEmpty, tags.allSatisfy(windowsBasicTypingTags.contains) else { return nil }
    let commands = tags.map {
        "\(system)\\dism.exe /Online /Add-Capability /CapabilityName:\(windowsBasicTypingCapability($0)) /NoRestart /Quiet"
    }
    return "/d /c \"" + commands.joined(separator: " && ") + "\""
}

/// How an install ended, from the exit code of its command line and whether a
/// dictionary asked for is still not there.
public enum DictionaryInstallOutcome: Equatable {
    case done
    case cancelled            // the elevation prompt was declined (ERROR_CANCELLED)
    case restart              // installed, and Windows wants a restart
    case noDictionary         // installed, and no dictionary came with the feature
    case failed(UInt32)
}

public func dictionaryInstallOutcome(code: UInt32, missing: Bool) -> DictionaryInstallOutcome {
    switch code {
    case 1223: return .cancelled
    case 3010: return .restart
    case 0: return missing ? .noDictionary : .done
    default: return .failed(code)
    }
}

/// What the dictionaries window says about one layout language.
public enum DictionaryCheck: Equatable {
    case used       // the program asks it, and it refuses a non-word
    case silent     // the program sees it, and it refuses nothing
    case restart    // the system has it, the running program does not see it
    case missing
}

public func dictionaryCheck(inSystem: Bool, seen: Bool, answers: Bool) -> DictionaryCheck {
    if seen { return answers ? .used : .silent }
    return inSystem ? .restart : .missing
}

/// Languages of the Hunspell dictionaries among a folder's file names: `ka.dic` next to
/// `ka.aff`, `pt_BR.dic` next to `pt_BR.aff`. A language is its code before `_` or `-`.
public func hunspellDictionaryLanguages(files: [String]) -> Set<String> {
    let names = Set(files)
    var langs: Set<String> = []
    for f in names where f.hasSuffix(".dic") {
        let stem = String(f.dropLast(4))
        guard names.contains(stem + ".aff") else { continue }
        let code = stem.prefix { $0 != "_" && $0 != "-" }.lowercased()
        if (2...3).contains(code.count), code.allSatisfy({ $0.isASCII && $0.isLetter }) { langs.insert(code) }
    }
    return langs
}

/// The two files of a Hunspell dictionary, from the path of the one that was picked:
/// `/d/uk_UA.dic` gives itself and `/d/uk_UA.aff`, the other one in the picked one's
/// letter case. Nil when it is neither.
public func hunspellPair(picked path: String) -> (aff: String, dic: String)? {
    let ext = String(path.suffix(4)), stem = String(path.dropLast(4))
    guard !stem.isEmpty, !stem.hasSuffix("/") else { return nil }
    let upper = ext == ext.uppercased()
    switch ext.lowercased() {
    case ".aff": return (path, stem + (upper ? ".DIC" : ".dic"))
    case ".dic": return (stem + (upper ? ".AFF" : ".aff"), path)
    default: return nil
    }
}

/// The file names a dictionary of `language` goes by in the user's spelling folder:
/// its code alone, which is how `hunspellDictionaryLanguages` reads it back. Nil unless
/// the code is two or three ASCII letters: the names become a path.
public func hunspellFileNames(language: String) -> (aff: String, dic: String)? {
    let code = language.lowercased()
    guard (2...3).contains(code.count), code.allSatisfy({ $0.isASCII && $0.isLetter }) else { return nil }
    return (code + ".aff", code + ".dic")
}
