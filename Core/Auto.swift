// Auto-mode decision: was a just-typed word typed in the wrong layout, and to
// which cross-script target? Platform-free, so macOS and Windows share it (and
// the tests cover it).

// Calibrated for ~99% precision on cross-script pairs (see scripts/trigram).
public let autoGarbage: Float = -2.5   // word looks like junk in its own language
public let autoMargin:  Float = 0.5    // converted form must beat it by this much
// Scripts that need a wider margin against any other: Greek and Georgian layouts follow
// QWERTY by sound, so a word reads as one in both scripts; Hebrew words are short and
// carry no vowels. Measured with scripts/trigram/calibrate.py.
public let autoScriptMargins: [Script: Float] = [Script("Grek"): 0.9, Script("Hebr"): 0.9, Script("Geor"): 1.1]
// Same-script pairs (ru<->uk) differ in a few letters only, so the margin is per
// target language, from a 6000+6000-word sweep (scripts/trigram, 2026-10-10):
// into uk 1.5 — the Russian model underrates "ы" words ("рыба", "пыль"), at 1.0
// they flip; into ru 1.0 — the dictionary-cleaned uk model is strict, 3/6000
// false at 1.0, and "кто-то" (1.11), "как-то" (1.02) are lost at 1.5.
public let autoSameScriptMargins: [String: Float] = ["uk": 1.5, "ru": 1.0]
public let autoSameScriptMargin: Float = 1.5   // other same-script pairs
// Words carrying mapped punctuation (',' is б, '[' is х …) get an absolute gate
// too: their typed-side score is floor-dominated, so the relative margin alone
// lets junk through ("e.g" -> "уюп", which scored <= -3.8). Measured 2026-10-12
// on 20k-word lists: a third of real Cyrillic words carry such a letter, and at
// -3.0 the gate rejected 14% of them ("халепа" -3.15); -3.6 passes 97.8% and
// fires nothing new on 39 English abbreviations ("e.g", "i.e", "don't" …).
public let autoPunctPlausible: Float = -3.6
// Pure-letter words: the converted form must read at least this well, so junk
// does not convert into lesser junk ("всы" -> "dcs" -4.25). Measured 2026-10-14
// on 12 one-Latin + one-Cyrillic pairs, frequency-weighted: recall -0.06 points
// at most, uk/ru leaks 0.54% -> 0.14%, English on de/fr/es/pl/pt 3.05% -> 0.13%.
public let autoPlausible: Float = -4.0
// How much better than English with a number a French word must read when é è ç à are at
// its edge (`autoDecision`): "école" against "2cole", "testé" against "test2". Measured
// 2026-12-20 on ru + en + fr: French kept 83% and 72%, English made French 1.2% and 0.4%.
let autoNumberBeforeMargin: Float = -0.25
let autoNumberAfterMargin: Float = 0.25
// A 3-letter word both of whose readings score at least this is two real words
// on the same keys ("рук" / "her", "цру" / "whe"): it waits for a neighbour like
// a 1-2 letter word. Measured 2026-10-14 on Leipzig news sentences, 6 pairs:
// leaks 0.56 -> 0.51 per 1000 words, whole wrong-layout sentences -0.04 points,
// a lone foreign 3-letter word in a sentence 96.5% -> 92.3% fixed.
public let autoAmbiguous: Float = -3.0

/// A layout that also knows its language, so the right trigram model can be picked.
public protocol AutoLayout: LayoutMaps {
    /// BCP-47 language, e.g. "ru", "uk", "en"; nil when the system reports none.
    var languageCode: String? { get }
}

/// The user's own verdict on a typed form, recorded from the hotkey (see
/// `hotkeyMisses`) and from undoing an auto-correction. No dictionary of a
/// language: only strings this user has explicitly fixed or restored.
public enum LearnedVerdict: String { case convert, keep }

/// Whether two enabled layouts share a script but not a language, both with a model:
/// the only setup where `decideAutoTarget(sameScript: true)` can fire.
public func hasSimilarLayouts<L: AutoLayout>(_ enabled: [L], model: (String) -> TrigramModel?) -> Bool {
    let langs = enabled.compactMap { l in l.languageCode.flatMap { model($0) != nil ? ($0, l.script) : nil } }
    return langs.contains { a in langs.contains { $0.1 == a.1 && $0.0 != a.0 } }
}

/// Two or more letters, every one of them a capital ("IBM", "МФЦ", "КПСС").
public func isAbbreviation(_ w: String) -> Bool {
    let letters = w.filter(\.isLetter)
    return letters.count >= 2 && letters.allSatisfy(\.isUppercase)
}

/// The dictionary key of a typed form: lowercased, trailing non-letters dropped
/// (the hotkey sees "учше," where the auto path judged "учше").
public func learnedKey(_ w: String) -> String {
    var s = Substring(w.lowercased())
    while let l = s.last, !l.isLetter { s = s.dropLast() }
    return String(s)
}

// Auto fires between layouts of different scripts (Cyrillic<->Latin) and between
// same-script layouts of different languages (ru<->uk: "ъжа" is "їжа" typed on
// the Russian layout), under the same gates. Same-language pairs (ru / ru-PC)
// never: the text would not change.
//
// Length is NOT gated here — the trigram model pads `^^w$`, so 1-2 char words
// (prepositions: d->в, yf->на) still score. autoEvaluate applies the extra
// adjacency requirement that keeps short-word precision high; a bare candidate
// from here only means "looks like a wrong-layout word of some length".
/// Decides whether a just-typed word was typed in the wrong layout.
/// - Parameters:
///   - model: trigram model for a language code, cached by the caller.
///   - learned: the user's verdict on a `learnedKey`; `.keep` leaves the word,
///     `.convert` converts it past the plausibility gates.
///   - sameScript: also consider same-script layouts of another language (ru ↔ uk).
///     Experimental: the models tell the two apart only on their distinctive letters.
/// - Returns: the target layout, the converted word, and whether the word reads as
///   a real word both ways (`autoAmbiguous`: convert only next to a neighbour);
///   nil to leave the word alone.
///   With `sameScript`, `out == w` means: the text is right, only the layout is wrong.
///   - strokes: the keys that typed `w` (see `transliterate`).
public func decideAutoTarget<L: AutoLayout>(_ w: String, cur: L, enabled: [L],
                                            model: (String) -> TrigramModel?,
                                            learned: (String) -> LearnedVerdict? = { _ in nil },
                                            sameScript: Bool = false,
                                            strokes: [KeyStroke?] = []) -> (target: L, out: String, ambiguous: Bool)? {
    guard let curLang = cur.languageCode, let curModel = model(curLang) else { return nil }
    let targets = enabled.filter {
        $0.script != cur.script || (sameScript && $0.languageCode != curLang)
    }
    guard !targets.isEmpty else { return nil }

    let forced: Bool
    switch learned(learnedKey(w)) {
    case .keep: return nil
    case .convert: forced = true
    case nil: forced = false
    }
    // An abbreviation is typed in capitals (IBM, МФЦ): left alone, as in Caramba.
    // A word typed with Caps Lock in the wrong layout ("GHBDTN") is left too.
    guard forced || !isAbbreviation(w) else { return nil }
    let sTyped = curModel.score(w)
    guard forced || sTyped < autoGarbage else {
        return nil   // already plausible -> leave it
    }
    // Cross-script gate: the word is junk only if no layout of its script reads
    // it. Languages typed on any layout of their script even when not enabled
    // (Russian on uk: "еще" -> "tot"; Ukrainian on ru: "лише" -> "kbit"; English
    // on pl: "but" -> "иге") always gate it: ru + uk for Cyrillic, en for Latin.
    let langs = scriptLanguages(cur.script, enabled: enabled)
    var sScript = sTyped
    for lang in langs {
        if let m = model(lang) { sScript = max(sScript, m.score(w)) }
    }

    // A hyphen is not punctuation here — it is part of the word ("rfrjuj-nj" is
    // "какого-то"), and carries no layout ambiguity, so such a word is gated
    // like a pure-letter one.
    let pure = w.allSatisfy { $0.isLetter || isWordConnector($0) }
    // Mid-word layout switch leaves ONE word carrying both scripts ("ghjсто"),
    // its Latin half maybe typed on punctuation keys ("[jhошо"). Other
    // punctuation-bearing mixed words are left alone — the shape gates below
    // reason about a single-script word.
    let mixed = isMixedScriptWord(w, enabled: enabled)
    let wordScripts = scripts(of: w, among: Set(enabled.map(\.script)))
    var best: (L, String, Float, ambiguous: Bool)?
    for t in targets {
        if mixed {
            guard wordScripts == [cur.script, t.script] else { continue }
            // Two readings: convert the pre-switch run into the current script
            // ("ghjсто" -> "просто", target stays `cur` — no layout switch), or
            // convert the current-layout run into `t`. Each is scored under the
            // model of the script it ends up in.
            var readings: [(target: L, model: TrigramModel, src: L, dst: L)] =
                [(cur, curModel, t, cur)]
            if let tLang = t.languageCode, let tModel = model(tLang) {
                readings.append((t, tModel, cur, t))
            }
            for r in readings {
                guard let out = convertScriptRuns(w, src: r.src, dst: r.dst, strokes: strokes), out != w else { continue }
                let sAlt = r.model.score(out)
                guard sAlt - sTyped > autoMargin else { continue }
                if best == nil || sAlt > best!.2 { best = (r.target, out, sAlt, false) }
            }
            continue
        }
        // Shape + core gates (see autoWordCore): mapped punctuation may be a
        // Cyrillic letter (",skj" is "было"), but not when the word minus its
        // edge punctuation is already plausible ("'hello", "hello," stay).
        // Pure-letter words have no such ambiguity (core == word), and a lone
        // letter — a preposition — trips autoWordCore's letters>=2 guard, so
        // skip it for them.
        // A char that BECOMES a connector is word material too, and carries no
        // ambiguity either: on a Latin layout the Ukrainian apostrophe is "\\"
        // ("v\\zrj" is "мʼяко"), so that word is gated like a pure-letter one.
        let pureFor = pure || w.allSatisfy {
            $0.isLetter || isWordConnector($0) || mapsToConnector($0, src: cur, dst: t)
        }
        if !pureFor {
            guard let core = autoWordCore(w, src: cur, dst: t),
                  forced || core.count == w.count || curModel.score(String(core)) < autoGarbage
            else { continue }
        }
        // Same script: a word without the layouts' distinctive letters converts to
        // itself ("мабуть" on the Russian layout); the caller then only switches
        // the layout. Across scripts an unchanged word is no conversion.
        let sameScript = t.script == cur.script
        guard let out = convertWrong(w, src: cur, dst: t, strokes: strokes) ?? (sameScript ? w : nil), sameScript || out != w,
              let tLang = t.languageCode, let tModel = model(tLang) else { continue }
        // Read like the gate above: the script's common language counts on any of
        // its layouts ("c,jhrf" is Russian "сборка" typed for a Ukrainian layout).
        let sAlt = max(tModel.score(out), scriptCommonLanguages[t.script]?.first.flatMap(model)?.score(out) ?? -.infinity)
        guard forced || sAlt > (pureFor ? autoPlausible : autoPunctPlausible) else { continue }
        let margin = sameScript ? autoSameScriptMargins[tLang] ?? autoSameScriptMargin
            : max(autoMargin, autoScriptMargins[cur.script] ?? 0, autoScriptMargins[t.script] ?? 0)
        let sGate = sameScript ? sTyped : sScript   // same-script: the target's own model is the alternative
        guard forced || (sGate < autoGarbage && sAlt - sGate > margin) else { continue }
        let ambiguous = !forced && !sameScript && pure && w.count == 3
            && sGate >= autoAmbiguous && sAlt >= autoAmbiguous
        if best == nil || sAlt > best!.2 { best = (t, out, sAlt, ambiguous) }
    }
    guard let b = best else {
        return nil
    }
    return (b.0, b.1, b.ambiguous)
}

/// A system spell checker: whether `word` is spelled right in language `lang`
/// (ISO 639-1); nil when there is no dictionary for that language.
public typealias SpellCheck = (_ word: String, _ lang: String) -> Bool?

/// Languages typed on a script's layouts: the enabled ones plus the script's
/// common languages, as in the cross-script gate of `decideAutoTarget`.
public func scriptLanguages<L: AutoLayout>(_ script: Script, enabled: [L]) -> [String] {
    var langs = enabled.filter { $0.script == script }.compactMap(\.languageCode)
    langs += scriptCommonLanguages[script] ?? []
    var seen = Set<String>()
    return langs.filter { seen.insert($0).inserted }
}

/// What to ask the system spell checker before the first typed word, so that it loads the
/// dictionaries then: every language auto-correct may ask about, each with a non-word in
/// its own script (a word of another script may not load the dictionary fully).
public func spellWarmUp<L: AutoLayout>(_ enabled: [L]) -> [(lang: String, word: String)] {
    var out: [(lang: String, word: String)] = []
    for layout in enabled {
        let letters = layout.strokeToChar
            .filter { $0.key.mods == 0 && $0.key.dead == nil && $0.value.unicodeScalars.allSatisfy { letterScript($0) == layout.script } }
            .sorted { $0.key.keyCode < $1.key.keyCode }.prefix(5).map(\.value)
        guard !letters.isEmpty else { continue }
        for lang in scriptLanguages(layout.script, enabled: enabled) where !out.contains(where: { $0.lang == lang }) {
            out.append((lang, letters.joined()))
        }
    }
    return out
}

/// Whether `w` is a word of `script`, by the dictionaries of `scriptLanguages`.
/// - Returns: true if one has the word; false if none has it and every enabled layout's
///   language answered; nil otherwise (a layout's language without a dictionary may still
///   have the word, and the common languages cannot speak for it).
func spelledRight<L: AutoLayout>(_ w: String, _ script: Script, enabled: [L], _ isWord: SpellCheck) -> Bool? {
    let own = Set(enabled.filter { $0.script == script }.compactMap(\.languageCode))
    var any: Bool?, silent = false
    for l in scriptLanguages(script, enabled: enabled) {
        guard let r = isWord(w, l) else { silent = silent || own.contains(l); continue }
        if r { return true }
        any = false
    }
    return silent ? nil : any
}

// Rule A2 (HISTORY, after v1.3.14): measured on FrequencyWords 20k, it raised
// recall and lowered false positives on every en <-> ru/uk run.
public let spellOverrideMinLetters = 4

/// Refines a cross-script `decideAutoTarget` result with a system dictionary.
/// - A conversion is dropped when the typed word is spelled right in its script
///   and the conversion is not; when both are words the trigram decision stands.
/// - A word the trigrams leave alone is converted when it is junk to them, no
///   dictionary of its script has it, and a dictionary of the other script has its
///   conversion (pure letters, `spellOverrideMinLetters`+ letters).
/// Same-script results and learned `.keep` words are left as they are.
/// - Returns: the refined decision; nil to leave the word.
public func spellCheckedTarget<L: AutoLayout>(_ w: String, cur: L, enabled: [L],
                                              decided: (target: L, out: String, ambiguous: Bool)?,
                                              model: (String) -> TrigramModel?,
                                              learned: (String) -> LearnedVerdict? = { _ in nil },
                                              isWord: SpellCheck,
                                              strokes: [KeyStroke?] = []) -> (target: L, out: String, ambiguous: Bool)? {
    if let d = decided {
        guard d.target.script != cur.script, learned(learnedKey(w)) != .convert else { return d }
        if spelledRight(w, cur.script, enabled: enabled, isWord) == true,
           spelledRight(d.out, d.target.script, enabled: enabled, isWord) == false {
            return nil
        }
        return d
    }
    guard learned(learnedKey(w)) != .keep, w.count >= spellOverrideMinLetters, w.allSatisfy(\.isLetter),
          !isAbbreviation(w), let lang = cur.languageCode, let m = model(lang), m.score(w) < autoGarbage,
          spelledRight(w, cur.script, enabled: enabled, isWord) == false else { return nil }
    for t in enabled where t.script != cur.script {
        guard let out = convertWrong(w, src: cur, dst: t, strokes: strokes), out != w, out.allSatisfy(\.isLetter),
              spelledRight(out, t.script, enabled: enabled, isWord) == true
        else { continue }
        return (t, out, false)
    }
    return nil
}


/// The system spell checker's suggestions for a misspelled `word` in language `lang`.
public typealias SpellGuesses = (_ word: String, _ lang: String) -> [String]

/// True when `a` and `b` differ by one edit: a substituted, inserted or deleted
/// letter, or two adjacent letters swapped.
public func isOneEdit(_ a: String, _ b: String) -> Bool {
    let x = Array(a), y = Array(b)
    if x.count == y.count {
        let diff = x.indices.filter { x[$0] != y[$0] }
        if diff.count == 1 { return true }
        return diff.count == 2 && diff[1] == diff[0] + 1 && x[diff[0]] == y[diff[1]] && x[diff[1]] == y[diff[0]]
    }
    let (long, short) = x.count > y.count ? (x, y) : (y, x)
    guard long.count == short.count + 1 else { return false }
    var i = 0
    while i < short.count, long[i] == short[i] { i += 1 }
    return long[(i + 1)...].elementsEqual(short[i...])
}

/// The one dictionary word a misspelled conversion was most likely meant to be:
/// first one doubled letter removed or two adjacent letters swapped, else the
/// system's guesses one edit away. Nil unless exactly one candidate remains.
func repairedSpelling(_ out: String, langs: [String], isWord: SpellCheck, guesses: SpellGuesses) -> String? {
    let chars = Array(out)
    guard chars.count >= 2 else { return nil }
    var own = Set<String>()
    for i in 0..<(chars.count - 1) {
        var c = chars
        if chars[i] == chars[i + 1] { c.remove(at: i) } else { c.swapAt(i, i + 1) }
        own.insert(String(c))
    }
    let words = own.filter { w in w.count >= spellOverrideMinLetters && langs.contains { isWord(w, $0) == true } }
    if words.count == 1 { return words.first }
    var guessed = Set<String>()
    for l in langs {
        for g in guesses(out, l) where g.count >= spellOverrideMinLetters && g.allSatisfy(\.isLetter)
            && g.first?.isUppercase == false && isOneEdit(out, g) {
            guessed.insert(g)
        }
    }
    return guessed.count == 1 ? guessed.first : nil
}

/// Repairs a one-letter typo in a wrong-layout word on top of `spellCheckedTarget`
/// (`decided`): a conversion that is not a dictionary word ("ghbddtn" ->
/// "приввет") becomes the single dictionary word `repairedSpelling` finds
/// ("привет"); a word left alone is converted when its conversion repairs to one.
/// The typed word must be pure letters, `spellOverrideMinLetters`+ long, not
/// capitalized, junk to its own model and misspelled in its script.
/// - Returns: the decision and whether a typo was repaired; nil to leave the word.
public func spellRepairedTarget<L: AutoLayout>(_ w: String, cur: L, enabled: [L],
                                               decided: (target: L, out: String, ambiguous: Bool)?,
                                               model: (String) -> TrigramModel?,
                                               learned: (String) -> LearnedVerdict? = { _ in nil },
                                               isWord: SpellCheck, guesses: SpellGuesses,
                                               strokes: [KeyStroke?] = [])
    -> (target: L, out: String, ambiguous: Bool, repaired: Bool)? {
    let plain = decided.map { (target: $0.target, out: $0.out, ambiguous: $0.ambiguous, repaired: false) }
    // Punctuation that is a letter on the other layout counts as one ("[kr," is "хлкб").
    guard learned(learnedKey(w)) != .keep, w.count >= spellOverrideMinLetters,
          w.first?.isUppercase == false, let lang = cur.languageCode, let m = model(lang), m.score(w) < autoGarbage,
          spelledRight(w, cur.script, enabled: enabled, isWord) == false
    else { return plain }
    let targets = decided.map { [$0.target] } ?? enabled.filter { $0.script != cur.script }
    for t in targets where t.script != cur.script {
        let langs = scriptLanguages(t.script, enabled: enabled)
        guard let out = decided?.out ?? convertWrong(w, src: cur, dst: t, strokes: strokes), out != w, out.allSatisfy(\.isLetter),
              spelledRight(out, t.script, enabled: enabled, isWord) == false,
              let fixed = repairedSpelling(out, langs: langs, isWord: isWord, guesses: guesses)
        else { continue }
        return (t, fixed, decided?.ambiguous ?? false, true)
    }
    return plain
}

/// Learning by revert: right after an auto-correction the user deletes it
/// (Backspace, Delete, a selection by mouse or keyboard, a Cmd/Ctrl edit) and types
/// the same word again — the correction was wrong, so the word becomes a `keep`.
/// It watches only the next word: one typed with no edit before it means the
/// user moved on.
public struct RevertWatch {
    private var original: String?
    private var output = ""
    private var edited = false

    public init() {}

    /// An auto-correction of `word` (as typed) into `out` landed.
    public mutating func corrected(_ word: String, into out: String) {
        original = learnedKey(word); output = learnedKey(out); edited = false
    }

    /// A key or click that may delete text.
    public mutating func edit() {
        if original != nil { edited = true }
    }

    /// At the next word boundary: true when `word` retypes the corrected word after
    /// an edit. `typedBack` maps the correction's target layout back to the typed
    /// one: after the fix switched the layout, a retype may start in it ("я" +
    /// "aaa"). Typing the correction itself again is no revert. Disarms either way.
    public mutating func reverted(_ word: String, typedBack: (String) -> String) -> Bool {
        guard let o = original else { return false }
        original = nil
        return edited && learnedKey(word) != output && learnedKey(typedBack(word)) == o
    }
}

/// What a word boundary taught (`EditLearning`); keys are `learnedKey`s.
public enum EditLesson: Equatable {
    case keep(String)                 // a correction erased and the typed word retyped
    case dropKeep(String)             // a word left as a keep, erased and retyped
    case convert(String, to: String)  // a missed word erased and typed in the other layout
}

/// Learning from edits, shared by both platforms: three `RevertWatch`es — a
/// correction reverted, a keep reverted, a missed word fixed by hand.
public struct EditLearning<L: AutoLayout> {
    private var revert = RevertWatch(), unkeep = RevertWatch(), manual = RevertWatch()
    private var corrected: (src: L, dst: L)?
    private var missed: String?

    public init() {}

    /// A key or click of the user's that may delete text.
    public mutating func edit() { revert.edit(); unkeep.edit(); manual.edit() }

    /// At a word boundary, before the decision. A `.keep` lesson means: leave the
    /// word as typed and decide nothing.
    /// - Parameter verdict: the word's learned verdict before any lesson.
    public mutating func boundary(_ word: String, verdict: LearnedVerdict?) -> [EditLesson] {
        let key = learnedKey(word), layouts = corrected
        if revert.reverted(word, typedBack: { w in layouts.flatMap { convertScriptRuns(w, src: $0.dst, dst: $0.src) } ?? w }) {
            return [.keep(key)]
        }
        var lessons: [EditLesson] = []
        if unkeep.reverted(word, typedBack: { $0 }) {
            lessons.append(.dropKeep(key))
        } else if verdict == .keep {
            unkeep.corrected(word, into: "")
        }
        if manual.reverted(word, typedBack: { $0 }), let typed = missed {
            lessons.append(.convert(learnedKey(typed), to: key))
        }
        return lessons
    }

    /// An auto-correction of `word` into `out`, from layout `src` to `dst`.
    public mutating func corrected(_ word: String, into out: String, from src: L, to dst: L) {
        revert.corrected(word, into: out)
        corrected = (src, dst)
    }

    /// `word` was left as typed on `cur`: watch for it being retyped in another script's
    /// layout, one whose script has built-in languages (`scriptCommonLanguages`) first.
    public mutating func leftAlone(_ word: String, cur: L, enabled: [L]) {
        let others = enabled.filter { $0.script != cur.script }
        guard wordBody(word) >= 3, !isAbbreviation(word),
              let t = others.first(where: { scriptCommonLanguages[$0.script] != nil }) ?? others.first,
              let conv = convertWrong(word, src: cur, dst: t) else { return }
        manual.corrected(conv, into: word)
        missed = word
    }
}

// A hotkey miss is learned only when its conversion reads in the target
// language: a real miss does ("exit" -2.41, "ок" -2.78, "сброс" -3.41), a
// deliberate transliteration of correct text does not ("nf ot [fktgf" -10..-18),
// and a single letter has no trigram at all (floor). Without this, every word of
// a transliterated selection became a `convert` verdict.
public let autoLearnPlausible: Float = -4.5
// One hotkey press on a word may be a one-off; the same correction three times
// is the model being wrong about it. `convert` verdicts need this many.
public let autoLearnRepeats = 3

/// The words of a hotkey conversion that auto mode would have left alone: the
/// user just overruled it, so they are learned as `.convert`.
/// - Parameters:
///   - replaced: the text the hotkey converted, as typed.
///   - out: its conversion (same whitespace, word for word).
///   - src: the layout the text was typed in.
///   - dst: the layout it was converted into; its model vets each result.
/// - Returns: `learnedKey`s of the misses.
public func hotkeyMisses<L: AutoLayout>(replaced: String, out: String, src: L, dst: L, enabled: [L],
                                        model: (String) -> TrigramModel?) -> [String] {
    let typedWords = replaced.split(whereSeparator: { $0.isWhitespace })
    let outWords = out.split(whereSeparator: { $0.isWhitespace })
    guard typedWords.count == outWords.count, let dstModel = dst.languageCode.flatMap(model) else { return [] }
    // A whole phrase still in the wrong layout: every long word of it escaped auto
    // mode, whatever the engine thinks of it now; the short ones were held on
    // purpose. A single word is a miss when auto would leave it, or is short
    // (trusted only next to a neighbour).
    let phrase = typedWords.count > 1
    return zip(typedWords, outWords).compactMap { t, o in
        let key = learnedKey(String(t))
        guard t != o, !key.isEmpty, dstModel.score(learnedKey(String(o))) > autoLearnPlausible else { return nil }
        let miss = phrase ? wordBody(key) >= 3
            : wordBody(key) < 3 || decideAutoTarget(key, cur: src, enabled: enabled, model: model)?.ambiguous ?? true
        return miss ? key : nil
    }
}


// MARK: - Mid-word layout switch

/// Fixes a word that mixes scripts because the layout was switched mid-word. Which
/// half is wrong is not decidable from the layouts alone — "ghjсто" wants its head
/// fixed ("просто"), "мирqwerty" its tail ("мирйцукен"), and the two are shaped the
/// same — so both readings are scored with the trigram models and the better wins.
/// No confidence gates: this serves the hotkey, an explicit request.
/// - Parameter model: trigram model for a language code, cached by the caller.
/// - Returns: the fixed word, the layout it is now in (`dst`) and the one the wrong
///   half was typed in (`src`); nil when `w` is not a pure-letter mixed-script word.
public func fixMixedWord<L: AutoLayout>(_ w: String, cur: L, enabled: [L],
                                        model: (String) -> TrigramModel?,
                                        strokes: [KeyStroke?] = []) -> (out: String, dst: L, src: L)? {
    guard isMixedScriptWord(w, enabled: enabled) else { return nil }
    let wordScripts = scripts(of: w, among: Set(enabled.map(\.script)))
    var best: (out: String, dst: L, src: L, score: Float)?
    func offer(_ out: String?, dst: L, src: L) {
        guard let out, out != w, let lang = dst.languageCode, let m = model(lang) else { return }
        let score = m.score(out)
        if best == nil || score > best!.score { best = (out, dst, src, score) }
    }
    // The current layout is one side when the word has its script; else any layout
    // of the word's two scripts is.
    let sides = wordScripts.contains(cur.script) ? [cur] : enabled.filter { wordScripts.contains($0.script) }
    for s in sides {
        for t in enabled where t.script != s.script && wordScripts.contains(t.script) {
            // Head reading: the other-script run predates the switch -> current layout.
            offer(convertScriptRuns(w, src: t, dst: s, strokes: strokes), dst: s, src: t)
            // Tail reading: what was typed on the current layout is the wrong half.
            offer(convertScriptRuns(w, src: s, dst: t, strokes: strokes), dst: t, src: s)
        }
    }
    return best.map { ($0.out, $0.dst, $0.src) }
}

// MARK: - Hotkey: which layouts a selection converts between

/// True when `w` has letters of exactly two of the enabled layouts' scripts and every
/// char can be part of a word: a letter, a connector, or a key that joins a word on
/// another enabled layout (`joinsWord`: "[" is х, "," is б).
func isMixedScriptWord<L: AutoLayout>(_ w: String, enabled: [L]) -> Bool {
    guard scripts(of: w, among: Set(enabled.map(\.script))).count == 2 else { return false }
    return w.allSatisfy { ch in
        ch.isLetter || isWordConnector(ch) || enabled.contains { a in enabled.contains { joinsWord(ch, from: a, to: $0) } }
    }
}

/// Plans the hotkey conversion of a selection.
///
/// In order: a single word with both scripts is a mid-word layout switch
/// (`fixMixedWord`); a text with none of the current layout's script was typed
/// before the user switched, so it converts from its own script back to the
/// current layout; otherwise the current layout is the wrong one and the target
/// comes from `pickTarget`.
/// - Parameters:
///   - enabled: the enabled layouts, in the system's order.
///   - curIdx: index of the active layout in `enabled`.
///   - model: trigram model for a language code (only the mixed-word case uses it).
///   - strokes: the keys that typed `text` (the typed word, `AutoRun.hotkeyStrokes`);
///     empty for a selection.
/// - Returns: the conversion of the whole of `text` and its layouts; nil when
///   nothing converts.
public func planRetype<L: AutoLayout>(_ text: String, enabled: [L], curIdx: Int,
                                      model: (String) -> TrigramModel?,
                                      strokes: [KeyStroke?] = [])
    -> (out: String, dst: L, src: L)? {
    guard enabled.count >= 2, enabled.indices.contains(curIdx) else { return nil }
    let cur = enabled[curIdx]

    // One word, whatever whitespace the selection caught around it (a double-click
    // takes the trailing space in some apps): that space is retyped as it was.
    let words = wordTokens(text)
    if words.count == 1, let word = words.first,
       let fix = fixMixedWord(String(word), cur: cur, enabled: enabled, model: model,
                              strokes: Array(strokes.dropFirst(text.distance(from: text.startIndex, to: word.startIndex)))) {
        return (String(text[..<word.startIndex]) + fix.out + String(text[word.endIndex...]), fix.dst, fix.src)
    }

    // Switched after typing: the wrong layout is the text's, the target the current.
    let enabledScripts = Set(enabled.map(\.script))
    if !textHasScript(text, cur.script, among: enabledScripts),
       let wrong = dominantScript(text, among: enabledScripts), wrong != cur.script {
        let srcs = enabled.filter { $0.script == wrong }
        let src = bestConversion(text, pairs: srcs.map { ($0, cur) }, model: model, strokes: strokes)?.src ?? srcs.first
        if let src, let out = convertWrong(text, src: src, dst: cur, strokes: strokes) {
            return (out, cur, src)
        }
    }

    let targets = enabled.filter { $0.script != cur.script }
    let target = bestConversion(text, pairs: targets.map { (cur, $0) }, model: model, strokes: strokes)?.dst
        ?? pickTarget(text, enabled: enabled, curIdx: curIdx)
    if let out = convertWrong(text, src: cur, dst: target, strokes: strokes) { return (out, target, cur) }
    // The positional pick was a same-script twin (Polish Programmers vs US: the
    // same keys), so nothing changed: the other script is the only real target.
    guard let t = targets.first, let out = convertWrong(text, src: cur, dst: t, strokes: strokes) else { return nil }
    return (out, t, cur)
}

/// Among several layouts of one script (ru + uk, en + de): the pair whose
/// conversion the destination's language model reads best. Nil with fewer than
/// two pairs, no models, or nothing converting — the caller's positional rule
/// then decides.
func bestConversion<L: AutoLayout>(_ text: String, pairs: [(src: L, dst: L)],
                                  model: (String) -> TrigramModel?, strokes: [KeyStroke?] = []) -> (src: L, dst: L)? {
    guard pairs.count > 1 else { return nil }
    var best: (pair: (src: L, dst: L), score: Float)?
    for p in pairs {
        guard let lang = p.dst.languageCode, let m = model(lang),
              let out = convertWrong(text, src: p.src, dst: p.dst, strokes: strokes),
              let s = textScore(out, m) else { continue }
        if best == nil || s > best!.score { best = (p, s) }
    }
    return best?.pair
}

/// Length-weighted mean word score of a text; nil when it has no words.
private func textScore(_ text: String, _ m: TrigramModel) -> Float? {
    let words = text.split(whereSeparator: { $0.isWhitespace })
    let n = words.reduce(0) { $0 + $1.count }
    guard n > 0 else { return nil }
    return words.reduce(Float(0)) { $0 + m.score(String($1)) * Float($1.count) } / Float(n)
}

/// The other readings of a hotkey conversion, for the press-again cycle: `text`
/// converted from the layout it was typed on into every other enabled layout,
/// best-reading first (layouts without a model last, in list order). Distinct
/// results only; `first` (what the hotkey already typed) and the text itself are
/// left out. Empty with two layouts, so the second press stays the undo.
/// - Parameter srcIdx: index in `enabled` of the layout the text was typed on.
public func retypeAlternatives<L: AutoLayout>(_ text: String, enabled: [L], srcIdx: Int, first: String,
                                              model: (String) -> TrigramModel?) -> [(out: String, dst: L)] {
    guard enabled.indices.contains(srcIdx) else { return [] }
    let src = enabled[srcIdx]
    var seen: Set<String> = [first, text]
    var scored: [(out: String, dst: L, score: Float?)] = []
    for (i, d) in enabled.enumerated() where i != srcIdx {
        guard let out = convertWrong(text, src: src, dst: d), !seen.contains(out) else { continue }
        seen.insert(out)
        scored.append((out, d, d.languageCode.flatMap(model).flatMap { textScore(out, $0) }))
    }
    let ranked = scored.enumerated().sorted { a, b in
        switch (a.element.score, b.element.score) {
        case let (x?, y?): return x > y
        case (nil, nil): return a.offset < b.offset
        case (nil, _): return false
        case (_, nil): return true
        }
    }
    return ranked.map { ($0.element.out, $0.element.dst) }
}

/// Target layout when the current one is the wrong one: with two layouts, the
/// other; with more, the first unless the current is first — then the one the
/// rest of the text is written in, if exactly one layout has that script, else
/// the second.
public func pickTarget<L: LayoutMaps>(_ text: String, enabled: [L], curIdx: Int) -> L {
    if enabled.count == 2 { return enabled[curIdx == 0 ? 1 : 0] }
    if curIdx != 0 { return enabled[0] }
    return restTextLayout(text, enabled: enabled, curIdx: curIdx) ?? enabled[1]
}

/// The layout implied by the words of another script in `text`, when they are of one
/// script and exactly one enabled layout has it.
private func restTextLayout<L: LayoutMaps>(_ text: String, enabled: [L], curIdx: Int) -> L? {
    let cur = enabled[curIdx]
    let scripts = Set(enabled.map(\.script))
    let others = Set(wordTokens(text).compactMap { wordScript($0, among: scripts) }).subtracting([cur.script])
    guard others.count == 1, let other = others.first else { return nil }
    let candidates = enabled.indices.filter { $0 != curIdx && enabled[$0].script == other }
    return candidates.count == 1 ? enabled[candidates[0]] : nil
}

// MARK: - The typed-word run

/// Length of `w` without its trailing non-letters: a trailing mapped char is the
/// weakest evidence ("vs." reads as "мію"), so trust is measured without it.
public func wordBody(_ w: String) -> Int {
    w.reversed().drop(while: { !$0.isLetter }).count
}

/// What the auto mode knows about the text right before the caret: the word being
/// typed, the punctuation typed after it, and the word before it. Fed only with
/// what the user typed; the platform resets it whenever the caret may have moved.
public struct AutoRun {
    /// The previous word of the run, for the short-word rule.
    public struct Previous: Equatable {
        public let raw: String        // as typed, still on screen
        public let out: String        // its conversion
        public let script: Script       // script of the conversion
        public let committed: Bool    // true: retyped; false: a pending short candidate
    }

    /// What a fed key did to the run.
    public enum Event: Equatable {
        case none
        /// Space or Tab ended `word` (+ `trail`): judge it now.
        case boundary(word: String, trail: String)
        /// Return ended it. Never corrected before Return lands — it may submit.
        case enter(word: String, trail: String)
    }

    /// One correction: press Backspace `erase` times (`typedUnits`), type `text`.
    /// `original` is what those characters were, for undo.
    public struct Fix: Equatable {
        public let erase: Int
        public let text: String
        public let original: String
    }

    public private(set) var word = ""
    public private(set) var trail = ""
    public private(set) var previous: Previous?
    /// The key strokes that typed the word and trail the last boundary or Return
    /// ended, one per character (nil where the platform knew none): conversion goes
    /// through the key pressed, not the reverse map's guess.
    public private(set) var ended: [KeyStroke?] = []
    private var wordKeys: [KeyStroke?] = [], trailKeys: [KeyStroke?] = []
    // Short words without a candidate typed after `previous` ("ot" in "nf ot
    // [fktgf": "ot" reads as English): they ride along when the chain commits on
    // a long candidate, rather than breaking it.
    private var bridged: [(raw: String, out: String)] = []
    // The last word (+ trail) and the spaces typed after it: still the hotkey's
    // target until any other key.
    private var spacedWord = "", spacedTrail = "", spaces = 0
    // A Tab was typed since the last word: it may have moved focus to another field.
    private var crossedTab = false
    // The current run outgrew a word: its letters are ignored until whitespace.
    private var tooLong = false
    /// A digit no layout reads as a letter was typed right before the caret: the digits
    /// after it belong to the same number (`mapsToOtherScript`).
    public var inNumber: Bool { numberLength > 0 }
    private var numberLength = 0
    // A dead key waits for the key it goes with; `accent` is what it types alone.
    private var waiting: (stroke: KeyStroke, accent: String)?

    public init() {}

    /// What the hotkey converts with nothing selected: the word being typed, else
    /// the last word followed only by spaces. Empty when there is none. A waiting accent
    /// is part of it ("каноэ" typed on Spanish ends in one): a Backspace takes it too.
    public var hotkeyTarget: (text: String, spaces: Int) {
        word.isEmpty && trail.isEmpty ? (spacedWord + spacedTrail, spaces) : (word + trail + (waiting?.accent ?? ""), 0)
    }

    /// The keys that typed `hotkeyTarget.text`, one per character; empty when
    /// unknown (a remembered text).
    public var hotkeyStrokes: [KeyStroke?] {
        if !word.isEmpty || !trail.isEmpty { return wordKeys + trailKeys + (waiting.map { [$0.stroke] } ?? []) }
        return ended.count == spacedWord.count + spacedTrail.count ? ended : []
    }

    /// Makes `text` (what an undo or a retarget just put before the caret, spaces
    /// and punctuation included) the hotkey's target as a whole. Any key drops it.
    public mutating func remember(_ text: String) {
        reset()
        ended = []
        spacedWord = text
    }

    /// Ends the run; the previous word can no longer join a correction.
    public mutating func reset() {
        word = ""; trail = ""; wordKeys = []; trailKeys = []
        previous = nil; bridged = []; crossedTab = false; tooLong = false; waiting = nil; numberLength = 0
        dropSpacedWord()
    }

    private mutating func dropSpacedWord() {
        spacedWord = ""; spacedTrail = ""; spaces = 0
    }

    /// Feeds the text one keystroke produced.
    /// - Parameters:
    ///   - stroke: the key pressed, when the platform knows it.
    ///   - layout: the layout it was pressed on, for its dead keys: ´ then o is one ó.
    ///   - mapsToLetter: true when the character types a letter on an enabled layout
    ///   of another script (`mapsToOtherScript`: "," is б), so ",skj" buffers as
    ///   "было" instead of breaking the word.
    public mutating func feed(_ s: String, stroke: KeyStroke? = nil, layout: LayoutMaps? = nil,
                              mapsToLetter: (Character) -> Bool) -> Event {
        if let layout, let stroke {
            let accent = layout.deadKeys.contains(stroke) ? layout.strokeToChar[stroke] : nil
            if let dead = waiting, accent != nil || !s.isEmpty {
                waiting = nil
                // shortcut: two accents in a row; macOS types the first and keeps the second
                // waiting, Windows types both. The word is dropped rather than miscounted.
                if accent != nil { reset(); tooLong = true; return .none }
                // What the keys type comes from the tables: `s` may already carry the accent
                // (Windows), and tells only the case (Caps Lock).
                func typed(_ key: KeyStroke) -> Event? {
                    guard let c = layout.strokeToChar[key] else { return nil }
                    let upper = s.last?.isUppercase == true && c.first?.isLowercase == true
                    return feed(upper ? c.uppercased() : c, stroke: key, mapsToLetter: mapsToLetter)
                }
                // Not composed on a layout switched to meanwhile: the accent is another key there.
                if layout.strokeToChar[dead.stroke] == dead.accent, let event = typed(stroke.after(dead.stroke)) { return event }
                // Nothing to compose: the accent is typed on its own, before this key.
                _ = feed(dead.accent, stroke: dead.stroke, mapsToLetter: mapsToLetter)
                if s == " " {
                    // The space ends the word, but on most layouts only releases the accent: what
                    // is on screen after the word is not known, so nothing reaches back over it.
                    let event = feed(s, mapsToLetter: mapsToLetter)
                    dropSpacedWord()
                    crossedTab = true
                    return event
                }
                if s.count > 1, let event = typed(stroke) { return event }
            }
            if let accent {
                if word.isEmpty, trail.isEmpty { dropSpacedWord() }   // no longer right before the caret
                waiting = (stroke, accent)
                return .none
            }
        } else if waiting != nil, !s.isEmpty {
            reset()   // typed on no known layout (an input method): what became of the accent is not known
        }
        // A key that types nothing (Globe/fn — the layout switch itself, F-keys)
        // must not break the run: switching layout mid-word is exactly the
        // case that has to keep "ghj" so "ghjсто" is judged as one word.
        if s.isEmpty { return .none }
        let number = numberLength
        numberLength = 0
        if s == "\r" || s == "\n" {
            let event = Event.enter(word: word, trail: trail)
            endWord()
            reset()
            return event
        }
        if s == " " || s == "\t" {
            tooLong = false
            if s == "\t" {
                dropSpacedWord()   // Tab may move focus: nothing to erase across it
                crossedTab = true
            } else if !word.isEmpty || !trail.isEmpty {
                spacedWord = word; spacedTrail = trail; spaces = 1
            } else if spaces > 0 || !spacedWord.isEmpty {
                spaces += 1   // a remembered text gets its spaces counted too
            }
            let event = Event.boundary(word: word, trail: trail)
            endWord()
            word = ""; trail = ""   // the previous word stays for the short-word rule
            return event
        }
        guard s.count == 1, let c = s.first else { reset(); return .none }
        dropSpacedWord()
        // The word before the Tab was judged at it; no chain reaches past it into what
        // may be another field.
        if crossedTab { previous = nil; bridged = []; crossedTab = false }
        // A combining mark (Thai ้ ่ ั …) typed as its own key is part of the word it
        // sits in: "้ำสสน" is hello on the Thai layout, mark first.
        let isMark = c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .nonspacingMark }
        // A native digit (Thai ๙) typed on its own key is word material too: on the
        // Thai layout "๙" is Shift+= and retypes as "+", never a word on its own.
        let isNativeDigit = !c.isASCII && c.unicodeScalars.allSatisfy { $0.properties.generalCategory == .decimalNumber }
        if c.isLetter || isMark || isNativeDigit || (trail.isEmpty && (mapsToLetter(c) || (isWordConnector(c) && !word.isEmpty))) {
            if !trail.isEmpty { reset() }   // "a?b": a new run
            guard !tooLong else { return .none }
            // A key that joins the Character before it (a Thai mark): two keys, so
            // neither is the one key of that Character and it converts by the reverse map.
            let before = word.count
            word.append(c)
            if word.count > before { wordKeys.append(stroke) } else { wordKeys[wordKeys.count - 1] = nil }
            assert(wordKeys.count == word.count)
            // Not a word (a hash, a pasted run): dropped whole until whitespace, never
            // cut to its tail, which a fix would erase and retype alone.
            if word.count > 64 { reset(); tooLong = true }
        } else if !word.isEmpty, c.isPunctuation || c.isSymbol {
            // Punctuation that is not word material trails the word ("ltkfq?"); it
            // is judged only when whitespace follows, so "@" or "/" inside an address
            // or a path — never followed by whitespace — breaks nothing.
            trail.append(c); trailKeys.append(stroke)
        } else {
            reset()   // digits, interior punctuation, navigation: the run ends
            if c.isASCII && c.isNumber || number > 0 && (c == "." || c == ",") { numberLength = number + 1 }
        }
        return .none
    }

    /// A boundary or Return ended the word: its strokes are kept for the decision.
    private mutating func endWord() {
        if !word.isEmpty || !trail.isEmpty { ended = wordKeys + trailKeys }
        wordKeys = []; trailKeys = []
    }

    /// Backspace edits the word being typed, so the run follows it instead of
    /// ending. A wide delete (word/line) leaves nothing to track.
    public mutating func backspace(wide: Bool) {
        if wide { reset(); return }
        numberLength = max(0, numberLength - 1)
        if waiting != nil { waiting = nil; return }   // takes back the accent alone
        if spaces > 0 {
            // Deleting the last space rejoins the word: it is being typed again, and
            // the short-word rule must not pair it with itself.
            spaces -= 1
            if spaces == 0 {
                word = spacedWord; trail = spacedTrail; previous = nil; dropSpacedWord()
                let known = ended.count == word.count + trail.count ? ended : Array(repeating: nil, count: word.count + trail.count)
                wordKeys = Array(known.prefix(word.count)); trailKeys = Array(known.dropFirst(word.count))
            }
            return
        }
        if !trail.isEmpty { trail.removeLast(); trailKeys.removeLast(); return }
        word = typedUnits(word).dropLast().joined(); wordKeys = Array(wordKeys.prefix(word.count))
        if word.isEmpty { previous = nil }
    }

    /// The boundary word had no candidate: it breaks the chain of short words.
    public mutating func noCandidate() {
        previous = nil; bridged = []
    }

    /// A short word with no candidate right after a chain word: it neither breaks
    /// the chain nor converts alone. `out` is its reading in the chain's layout, typed
    /// with the rest when a long candidate commits the chain. Ignored without a chain.
    public mutating func bridge(raw: String, out: String) {
        guard previous != nil else { return }
        bridged.append((raw, out))
    }

    /// Decides whether a candidate at a boundary is fixed now.
    /// - Parameters:
    ///   - raw: the word plus its trail, as typed.
    ///   - out: their conversion.
    ///   - script: the script of the conversion.
    ///   - trusted: the user's own verdict (a learned word): fixed alone whatever its length.
    ///   - ambiguous: a long word that reads as a real word both ways: waits like a short one.
    /// - Returns: the correction, or nil when a short word waits for a neighbour.
    public mutating func plan(raw: String, out: String, script: Script, trusted: Bool = false,
                              ambiguous: Bool = false) -> Fix? {
        let fix = planFix(raw: raw, out: out, script: script, trusted: trusted, ambiguous: ambiguous)
        if fix != nil { dropSpacedWord() }   // converted: nothing left for the hotkey
        return fix
    }

    private mutating func planFix(raw: String, out: String, script: Script, trusted: Bool, ambiguous: Bool) -> Fix? {
        let chain = previous.flatMap { $0.script == script ? $0 : nil }
        let bridge = chain == nil ? [] : bridged
        bridged = []
        // Everything retyped before this word: a pending short candidate (the
        // "d ljhjut" case) and the bridged short words after the last chain word.
        func fix(_ before: [(raw: String, out: String)]) -> Fix {
            let raws = before.map(\.raw) + [raw], outs = before.map(\.out) + [out]
            let original = raws.joined(separator: " ")
            return Fix(erase: typedUnits(original).count, text: outs.joined(separator: " "), original: original)
        }
        if trusted || (wordBody(raw) >= 3 && !ambiguous) {
            let swallow = chain.flatMap { $0.committed ? nil : ($0.raw, $0.out) }.map { [$0] } ?? []
            previous = Previous(raw: raw, out: out, script: script, committed: true)
            return fix(swallow + bridge)
        }
        if let p = chain {
            previous = Previous(raw: raw, out: out, script: script, committed: true)
            // A short word right after a committed conversion of the same script, or
            // two short candidates in a row ("пщ ещ"): one alone is a guess the
            // trigram cannot back, two agreeing neighbours are trusted together.
            return fix((p.committed ? [] : [(p.raw, p.out)]) + bridge)
        }
        previous = Previous(raw: raw, out: out, script: script, committed: false)
        return nil
    }
}

// MARK: - Enter follow-up

/// Waits until the field stops changing after Return: the system may recapitalize
/// the word ~50 ms after the line break appears, so one changed read is not enough.
/// - Parameters:
///   - read: reads the field; nil when it cannot be read.
///   - wait: sleeps (or pumps) for the given milliseconds.
/// - Returns: the settled field, or nil when it did not settle within ~0.5 s.
public func awaitSettledField(before: FieldSnapshot, read: () -> FieldSnapshot?,
                              wait: (Int) -> Void) -> FieldSnapshot? {
    var last: FieldSnapshot?, stable = 0
    for _ in 0..<20 {
        wait(25)
        let snap = read()
        stable = (snap != nil && snap == last) ? stable + 1 : 0
        last = snap
        if stable >= 3, let snap, snap != before { return snap }
    }
    return nil
}

// MARK: - Exceptions list

/// Per-app exceptions, the same rules on both platforms: apps (bundle id or exe
/// name) where auto-correct is off, and where the retype hotkey is off.
public struct AppExceptions: Equatable {
    public var auto: [String]
    public var hotkey: [String]

    public init(auto: [String], hotkey: [String]) { self.auto = auto; self.hotkey = hotkey }

    /// The list's rows: auto-correct exceptions in order, then hotkey-only apps.
    public var rows: [String] { auto + hotkey.filter { !auto.contains($0) } }

    public func autoOff(_ app: String) -> Bool { auto.contains(app) }
    public func hotkeyOff(_ app: String) -> Bool { hotkey.contains(app) }
    /// Both off: no key of the app is read at all.
    public func keysOff(_ app: String) -> Bool { autoOff(app) && hotkeyOff(app) }

    /// A new (or re-added) app starts with both features off; the user ticks what should work.
    public mutating func add(_ app: String) { setAuto(app, off: true); setHotkey(app, off: true) }

    public mutating func setAuto(_ app: String, off: Bool) {
        auto.removeAll { $0 == app }
        if off { auto.append(app) }
    }

    public mutating func setHotkey(_ app: String, off: Bool) {
        hotkey.removeAll { $0 == app }
        if off { hotkey.append(app) }
    }

    /// Removing a row drops the app from both lists.
    public mutating func remove(_ apps: Set<String>) {
        auto.removeAll { apps.contains($0) }
        hotkey.removeAll { apps.contains($0) }
    }
}

/// The user's saved exceptions plus any default introduced since they last saw the
/// defaults. Each new default is offered once: one the user removed stays removed.
/// - Parameters:
///   - saved: the user's list as stored.
///   - defaults: the current defaults.
///   - seen: the defaults the stored list already reflects.
public func mergeExclusions(saved: [String], defaults: [String], seen: Set<String>) -> [String] {
    saved + defaults.filter { !seen.contains($0) && !saved.contains($0) }
}

/// Once, on the update to per-app features (listed apps start with the hotkey off
/// too): whether this install keeps its hotkey list as it was instead of taking the
/// new defaults — it ran before, and the hotkey defaults it has seen are the old ones.
/// - Parameters:
///   - seen: the hotkey defaults the stored list reflects; nil when never recorded.
///   - oldDefaults: the hotkey defaults before per-app features (Figma).
///   - ranBefore: reLayout ran on this machine before this launch.
public func keepsOldHotkeyDefaults(seen: [String]?, oldDefaults: [String], ranBefore: Bool) -> Bool {
    ranBefore && (seen.map { Set($0) == Set(oldDefaults) } ?? true)
}

// MARK: - Versions

/// A string field of a JSON object, read without a JSON parser: the first
/// `"key": "value"` in the text. nil when absent or when the value has escapes
/// (a release tag has none).
public func jsonStringField(_ key: String, in json: String) -> String? {
    let needle = "\"\(key)\""
    var i = json.startIndex
    while i < json.endIndex, !json[i...].hasPrefix(needle) { i = json.index(after: i) }
    guard i < json.endIndex else { return nil }
    var rest = json[json.index(i, offsetBy: needle.count)...].drop(while: \.isWhitespace)
    guard rest.first == ":" else { return nil }
    rest = rest.dropFirst().drop(while: \.isWhitespace)
    guard rest.first == "\"" else { return nil }
    let value = rest.dropFirst().prefix(while: { $0 != "\"" && $0 != "\\" })
    guard value.endIndex < rest.endIndex, rest[value.endIndex] == "\"" else { return nil }
    return String(value)
}

/// True when release tag `candidate` ("v1.3.0") is newer than `current` ("1.2.27").
/// Numeric dot parts only; anything unparsable (a dev build's "0.0.0-dev" suffix,
/// a pre-release tag) is never newer.
public func isNewerVersion(_ candidate: String, than current: String) -> Bool {
    func parts(_ v: String) -> [Int]? {
        let bare = v.hasPrefix("v") ? v.dropFirst() : v[...]
        let nums = bare.split(separator: ".").map { Int($0) }
        return nums.contains(nil) || nums.isEmpty ? nil : nums.map { $0! }
    }
    guard let a = parts(candidate), let b = parts(current) else { return false }
    for i in 0..<max(a.count, b.count) {
        let x = i < a.count ? a[i] : 0, y = i < b.count ? b[i] : 0
        if x != y { return x > y }
    }
    return false
}
