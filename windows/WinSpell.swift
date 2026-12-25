import RelayoutNative

// Swift side of the system spell checker (windows/native): the engine's
// `SpellCheck` for the auto-correct spell-check option.

/// Whether `w` is spelled right in `lang` (2-letter code); nil without a dictionary.
func isWord(_ w: String, _ lang: String) -> Bool? {
    let r = lang.withCString(encodedAs: UTF16.self) { l in
        w.withCString(encodedAs: UTF16.self) { relayout_spell_check(l, $0) }
    }
    if r < 0 { dwatch("spell: no answer for \(lang)") }
    return r < 0 ? nil : r == 1
}

/// True when a system dictionary exists for some installed layout's language —
/// what the Settings spell-check option needs to be offered.
func hasSpellDictionary(_ layouts: [WinLayout]) -> Bool {
    layouts.contains { l in
        l.languageCode.map { code in code.withCString(encodedAs: UTF16.self) { relayout_spell_supported($0) } == 1 }
            ?? false
    }
}

/// Opens the dictionaries now (engine `spellWarmUp`): the first check of a language loads
/// its data, which must not happen inside the keyboard hook's time limit.
func warmSpellCheckers(_ words: [(lang: String, word: String)]) {
    for w in words {
        w.lang.withCString(encodedAs: UTF16.self) { l in
            w.word.withCString(encodedAs: UTF16.self) { relayout_spell_warm(l, $0) }
        }
    }
}
