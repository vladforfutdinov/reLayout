// Measures auto mode with the real engine on the language pairs of languages.tsv: each
// held-out word's keys go through `AutoRun.feed` and `evaluateBoundary`, one word and a
// space at a time, on the macOS layouts of layouts.tsv. Per language and the layout of the
// other one, in percent of the words' corpus frequency:
//   right  typed on the other layout and fixed into the word
//   wrong  fixed into something else, a word that lost keys to a boundary included
//   left   not converted
//   false  typed on its own layout and converted anyway
// Left out: the neighbours that release a short or ambiguous word (it counts as left),
// learned words, capitals; the spell checker unless `--spell` is given (the system
// dictionaries of this Mac, as the "check spelling" option uses them). Words the language's layout cannot type in
// its own script are skipped.
//
// Needs layouts.tsv (written by calibrate.py), models/ and holdout/ (`build-all.sh --holdout`).
// Run from the repo root (macOS):
//   swiftc -O Core/*.swift scripts/trigram/calibrate.swift -o /tmp/calibrate && /tmp/calibrate [--spell] [code ...]
import AppKit

struct SampledLayout: AutoLayout {
    let charToStroke: [String: KeyStroke], strokeToChar: [KeyStroke: String]
    let deadKeys: Set<KeyStroke>, script: Script, languageCode: String?

    init(_ code: String, _ keys: [(stroke: KeyStroke, text: String)]) {
        (charToStroke, strokeToChar) = layoutTables(keys.filter { $0.stroke.dead == nil }, pairs: keys.filter { $0.stroke.dead != nil })
        deadKeys = Set(strokeToChar.keys.compactMap(\.dead))
        script = layoutScript(strokeToChar)
        languageCode = code
    }

    /// The keys that type `word`, nil when a letter is not on the layout or not of its script.
    func keys(_ word: String) -> [KeyStroke]? {
        guard word.unicodeScalars.allSatisfy({ letterScript($0) == script }) else { return nil }
        var out: [KeyStroke] = []
        for ch in word {
            guard let s = charToStroke[String(ch)] else { return nil }
            out += (s.dead.map { [$0] } ?? []) + [KeyStroke(keyCode: s.keyCode, mods: s.mods)]
        }
        return out
    }
}

@main enum Calibrate {
    static let dir = "scripts/trigram/"
    static var models: [String: TrigramModel?] = [:]
    static var spell: (isWord: SpellCheck, guesses: (String, String) -> [String]?)?
    static let spellLanguages: [String: String] = {
        var m: [String: String] = [:]
        for id in NSSpellChecker.shared.availableLanguages {
            let code = String(id.prefix(2))
            if m[code] == nil || id == code { m[code] = id }
        }
        return m
    }()

    /// Languages whose dictionary refused its warm-up non-word, as the app asks: one that is
    /// listed but not installed finds no mistake in any text.
    static var spellWorking: Set<String> = []

    static func checked(_ w: String, _ id: String) -> Bool {
        NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: id, wrap: false,
                                            inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    }

    static func warmUpSpell(_ layouts: [SampledLayout]) {
        let words = spellWarmUp(layouts).compactMap { w in spellLanguages[w.lang].map { (lang: w.lang, id: $0, word: w.word) } }
        for w in words { _ = checked(w.word, w.id) }
        RunLoop.current.run(until: Date().addingTimeInterval(10))
        spellWorking = Set(words.filter { !checked($0.word, $0.id) }.map(\.lang))
        let missing = words.map(\.lang).filter { !spellWorking.contains($0) }.sorted().joined(separator: " ")
        print("listed dictionaries that pass a non-word, counted as missing: \(missing)")
    }

    static func isWord(_ w: String, _ lang: String) -> Bool? {
        guard spellWorking.contains(lang), let id = spellLanguages[lang] else { return nil }
        return NSSpellChecker.shared.checkSpelling(of: w, startingAt: 0, language: id, wrap: false,
                                                   inSpellDocumentWithTag: 0, wordCount: nil).location == NSNotFound
    }

    static func guesses(_ w: String, _ lang: String) -> [String]? {
        guard spellWorking.contains(lang), let id = spellLanguages[lang] else { return [] }
        return NSSpellChecker.shared.guesses(forWordRange: NSRange(location: 0, length: (w as NSString).length),
                                             in: w, language: id, inSpellDocumentWithTag: 0) ?? []
    }

    static func rows(_ path: String, _ separator: Character) -> [[String]] {
        guard let text = try? String(contentsOfFile: path, encoding: .utf8) else { fatalError("cannot read \(path)") }
        return text.split(separator: "\n").filter { !$0.hasPrefix("#") }
            .map { $0.split(separator: separator, omittingEmptySubsequences: false).map(String.init) }
    }

    static func model(_ code: String) -> TrigramModel? {
        if let known = models[code] { return known }
        let text = [dir + "models/", "Resources/trigram/"].lazy
            .compactMap { try? String(contentsOfFile: $0 + code + ".txt", encoding: .utf8) }.first
        let m = text.flatMap { TrigramModel(text: $0) }
        models[code] = m
        return m
    }

    /// What auto mode types for `keys` pressed on `cur` and a space; nil when it leaves them.
    static func fix(_ keys: [KeyStroke], on cur: SampledLayout, enabled: [SampledLayout]) -> String? {
        var run = AutoRun(), dead: KeyStroke?
        for key in keys {
            var typed = cur.strokeToChar[key] ?? ""
            if let d = dead { typed = cur.strokeToChar[key.after(d)] ?? (cur.strokeToChar[d] ?? "") + typed }
            let isDead = cur.deadKeys.contains(key)
            if isDead { typed = dead.flatMap { cur.strokeToChar[$0] } ?? "" }
            dead = isDead ? key : nil
            let inNumber = run.inNumber
            _ = run.feed(typed, stroke: key, layout: cur,
                         mapsToLetter: { mapsToOtherScript($0, cur: cur, enabled: enabled, inNumber: inNumber) })
        }
        guard case .boundary(let word, let trail) = run.feed(" ", stroke: KeyStroke(keyCode: 49, mods: 0), layout: cur,
                                                             mapsToLetter: { _ in false }) else { return nil }
        var edits = EditLearning<SampledLayout>(), learned = LearnedWords(), chain: SampledLayout?
        let (action, _) = evaluateBoundary(
            word: word, trail: trail, cur: cur, enabled: enabled, run: &run, edits: &edits, learned: &learned,
            chainTarget: &chain, excluded: { false },
            decide: { autoDecision($0, strokes: $1, cur: cur, enabled: enabled, model: model, learned: $2, sameScript: false, spell: spell) })
        if case .fix(let fix, _) = action { return fix.text }
        return nil
    }

    static func measure(_ own: SampledLayout, _ other: SampledLayout) {
        var total = 0.0, right = 0.0, wrong = 0.0, mistaken = 0.0
        let words = rows(dir + "holdout/\(own.languageCode!)_test.txt", " ").filter { $0[0].unicodeScalars.count >= 3 }
        for row in words.prefix(6000) {
            guard let keys = own.keys(row[0]), let n = Double(row[1]) else { continue }
            total += n
            if let out = fix(keys, on: other, enabled: [own, other]) {
                if out == row[0] { right += n } else { wrong += n }
            }
            if fix(keys, on: own, enabled: [own, other]) != nil { mistaken += n }
        }
        let share = [right, wrong, total - right - wrong, mistaken].map { 100 * $0 / max(1, total) }
        print(String(format: "%@ on %@ %7.1f %6.1f %6.1f %7.2f", own.languageCode!, other.languageCode!,
                     share[0], share[1], share[2], share[3]))
    }

    static func main() {
        var keys: [String: [(stroke: KeyStroke, text: String)]] = [:]
        for f in rows(dir + "layouts.tsv", "\t") {
            let key = KeyStroke(keyCode: UInt16(f[2])!, mods: UInt32(f[3])!)
            let dead = UInt16(f[4]).map { KeyStroke(keyCode: $0, mods: UInt32(f[5])!) }
            keys[f[0], default: []].append((dead.map(key.after) ?? key, f[6]))
        }
        let layouts = rows(dir + "languages.tsv", "\t").map { f -> SampledLayout in
            guard let k = keys["com.apple.keylayout." + f[3]] else { fatalError("layouts.tsv has no \(f[3]): run calibrate.py") }
            return SampledLayout(f[0], k)
        }
        let args = CommandLine.arguments.dropFirst()
        if args.contains("--spell") { warmUpSpell(layouts); spell = (isWord, guesses) }
        let only = Set(args.filter { $0 != "--spell" })
        print("typed      right  wrong   left   false")
        for a in layouts {
            for b in layouts where ["en", "ru"].contains(b.languageCode!) && a.script != b.script && a.languageCode != "en" {
                guard only.isEmpty || !only.isDisjoint(with: [a.languageCode!, b.languageCode!]) else { continue }
                measure(a, b)
                measure(b, a)
            }
        }
    }
}
