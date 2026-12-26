// reLayout conversion engine — platform-free.
//
// No AppKit / Carbon / WinSDK here: only Swift stdlib. Shared verbatim by the
// macOS app (compiled together by build.sh) and the Windows port (imported as the
// ReLayoutCore SwiftPM module). Each platform supplies its own LayoutMaps builder
// (UCKeyTranslate on macOS, ToUnicodeEx on Windows); this file is the conversion
// logic that runs on top of those maps.

// MARK: - Keystroke (physical key + modifier state)

public struct KeyStroke: Hashable {
    public let keyCode: UInt16
    public let mods: UInt32   // platform modifier-state encoding (carbon mods >> 8 on macOS)
    // The dead key pressed just before, when the two type one character.
    private var deadCode: UInt16?, deadMods: UInt32 = 0

    public init(keyCode: UInt16, mods: UInt32) {
        self.keyCode = keyCode
        self.mods = mods
    }

    /// This key pressed after a dead key: O after ´ types ó.
    public func after(_ dead: KeyStroke) -> KeyStroke {
        var s = self
        s.deadCode = dead.keyCode; s.deadMods = dead.mods
        return s
    }

    /// The dead key of a two-key character, nil for a plain key.
    public var dead: KeyStroke? { deadCode.map { KeyStroke(keyCode: $0, mods: deadMods) } }

    /// The keys pressed, in order: one, or a dead key and the key after it.
    var keys: [KeyStroke] { dead.map { [$0, KeyStroke(keyCode: keyCode, mods: mods)] } ?? [self] }
}

// Conversion-relevant surface of a keyboard layout. Lets the engine run over a
// live layout or injected fixtures (tests) without knowing how the maps are built.
//   strokeToChar : physical key+mods  -> produced character
//   charToStroke : produced character -> physical key+mods   (reverse)
//   deadKeys     : keys that type nothing until the next one; `strokeToChar` has the
//                  accent each types alone, and `key.after(dead)` for what a pair types
public protocol LayoutMaps {
    var charToStroke: [String: KeyStroke] { get }
    var strokeToChar: [KeyStroke: String] { get }
    var deadKeys: Set<KeyStroke> { get }
    var script: Script { get }
}

public extension LayoutMaps {
    var deadKeys: Set<KeyStroke> { Set(strokeToChar.keys.compactMap(\.dead)) }
}

/// Builds a layout's two tables from samples of what each key stroke types, in any order.
/// A character typed by several strokes maps back to the one with the numerically
/// smallest `mods` (both platforms encode fewer modifiers as a smaller value), then
/// the smallest key code; a stroke that types several strings keeps its first sample.
/// A dead-key pair ranks by the modifiers of both its keys, after a single key with the
/// same: Greek ά is ΄ then α, not Option+α, but Í on US stays Shift+Option+S.
/// - Parameter pairs: what each key types after each dead key (`key.after(dead)`). One that
///   does not compose a single character is dropped. `samples` holds the dead keys too,
///   with the accent each types alone.
public func layoutTables(_ samples: [(stroke: KeyStroke, text: String)], pairs: [(stroke: KeyStroke, text: String)] = [])
    -> (charToStroke: [String: KeyStroke], strokeToChar: [KeyStroke: String]) {
    var c2s: [String: KeyStroke] = [:], s2c: [KeyStroke: String] = [:]
    func rank(_ s: KeyStroke) -> (UInt32, Int, UInt16) { (s.mods | (s.dead?.mods ?? 0), s.dead == nil ? 0 : 1, s.keyCode) }
    func add(_ list: [(stroke: KeyStroke, text: String)]) {
        let ranked = list.enumerated().sorted {
            let a = rank($0.element.stroke), b = rank($1.element.stroke)
            return a == b ? $0.offset < $1.offset : a < b
        }.map(\.element)
        for (stroke, text) in ranked {
            if s2c[stroke] == nil { s2c[stroke] = text }
            if let old = c2s[text], rank(old) <= rank(stroke) { continue }
            c2s[text] = stroke
        }
    }
    add(samples)
    let accents = Set(pairs.compactMap { $0.stroke.dead.flatMap { s2c[$0] } })
    add(pairs.filter { $0.text.count == 1 && !accents.contains($0.text) })
    return (c2s, s2c)
}

// MARK: - Transliteration
//
// char --(source.charToStroke)--> stroke --(target.strokeToChar)--> char
// Layout-driven, so the Option/AltGr layer (ß/æ <-> ы/э) resolves automatically —
// no hand-coded character tables.

/// The text is taken apart into the keys that type it, and those keys are read on `dst`:
/// ó is ´ and O, which Russian types as "эщ", and "эщ" is ó again on Spanish.
/// - Parameter strokes: the key strokes that typed `text`, one per character where
///   known (nil, or a shorter array, falls back to the reverse map). A pressed key
///   is authoritative; the character's case is kept (Caps Lock types a capital on a
///   plain stroke). A key neither layout has keeps its character.
public func transliterate(_ text: String, from src: LayoutMaps, to dst: LayoutMaps,
                          strokes: [KeyStroke?] = []) -> String {
    // A character no key of which types anything on `dst` stays as it is (`stroke` nil).
    var keys: [(stroke: KeyStroke?, text: String, upper: Bool)] = []
    func add(_ stroke: KeyStroke?, upper: Bool = false) -> Bool {
        guard let parts = stroke?.keys, parts.allSatisfy({ dst.strokeToChar[$0] != nil }) else { return false }
        keys += parts.map { ($0, "", upper) }
        return true
    }
    for (i, ch) in text.enumerated() {
        if i < strokes.count, add(strokes[i], upper: ch.isUppercase) { continue }
        // A key on neither layout (the Windows numpad) types the same on both.
        if i < strokes.count, let k = strokes[i], src.strokeToChar[k] == nil, dst.strokeToChar[k] == nil {
            keys.append((nil, String(ch), false))
            continue
        }
        if add(src.charToStroke[String(ch)]) { continue }
        // A grapheme cluster that is several keys: Thai "ต่" is the 9 key then
        // the j key, so each scalar is looked up on its own.
        for u in ch.unicodeScalars.map(String.init) where ch.unicodeScalars.count == 1 || !add(src.charToStroke[u]) {
            keys.append((nil, u, false))
        }
    }
    var out = "", i = 0
    // Georgian is written without capitals: the capital of "თ" is Mtavruli "Თ", which no key types.
    func type(_ s: String, upper: Bool) {
        let cased = upper && s.first?.isLowercase == true && s.unicodeScalars.first.flatMap(letterScript) != Script("Geor")
        out += cased ? s.uppercased() : s
    }
    while i < keys.count {
        let k = keys[i]
        if let dead = k.stroke, i + 1 < keys.count, let s = keys[i + 1].stroke.flatMap({ dst.strokeToChar[$0.after(dead)] }) {
            type(s, upper: keys[i + 1].upper)
            i += 2
            continue
        }
        type(k.stroke.flatMap { dst.strokeToChar[$0] } ?? k.text, upper: k.upper)
        i += 1
    }
    return out
}

// Combining Diacritical Marks and their extensions, Hangul medial/final jamo:
// Backspace takes these with the letter under them; a script's own marks go alone.
func isGeneralMark(_ u: Unicode.Scalar) -> Bool {
    [0x0300...0x036F, 0x1160...0x11FF, 0x1AB0...0x1AFF, 0x1DC0...0x1DFF, 0x20D0...0x20FF, 0xFE20...0xFE2F]
        .contains { ($0 as ClosedRange<UInt32>).contains(u.value) }
}

/// True when `text` holds a script's own combining mark (Thai ่ or ำ). A field that
/// checks sequences may have refused that key, so the text is not known to be there.
public func hasScriptMark(_ text: String) -> Bool {
    text.unicodeScalars.contains { u in
        let c = u.properties.generalCategory
        return (c == .nonspacingMark || c == .spacingMark || u.value == 0x0E33 || u.value == 0x0EB3) && !isGeneralMark(u)
    }
}

/// Splits `text` into what one key types and one Backspace erases.
/// - Returns: one string per Character, except a cluster built from several keys
///   (Thai "ต่" is ต then ่), which gives one per scalar. A letter with general
///   combining marks or Hangul jamo, an emoji sequence and a line break stay whole.
public func typedUnits<S: StringProtocol>(_ text: S) -> [String] {
    text.flatMap { ch -> [String] in
        let scalars = ch.unicodeScalars
        let whole = scalars.count == 1 || ch.isNewline
            || scalars.contains { ($0.properties.isEmoji && $0.value > 0xFF) || $0.value == 0xFE0F }
            || scalars.dropFirst().allSatisfy(isGeneralMark)
        return whole ? [String(ch)] : scalars.map { String($0) }
    }
}

// Characters that live INSIDE a word but are not letters: the hyphen ("кое-что")
// and the Ukrainian apostrophe ("мʼяко", typed as "v\\zrj" — "\\" is ʼ on the
// Ukrainian layout). The models are built from a plain word list and carry none of
// them, so scoring splits on them.
// The ASCII "'" is deliberately NOT one: it is э on ЙЦУКЕН, real word material
// ("'nj" is "это").
public func isWordConnector(_ ch: Character) -> Bool {
    ch == "-" || ch == "–" || ch == "—" || ch == "\u{02BC}" || ch == "\u{2019}"
}

// True if `ch`, retyped src -> dst, becomes an intra-word connector.
public func mapsToConnector(_ ch: Character, src: LayoutMaps, dst: LayoutMaps) -> Bool {
    guard let st = src.charToStroke[String(ch)], let m = dst.strokeToChar[st],
          m.count == 1 else { return false }
    return isWordConnector(Character(m))
}

// True if any char of `w` becomes word material when retyped src -> dst: a letter
// (or combining mark) of dst's script — "," is б on ЙЦУКЕН, "9" is ต and "j" is ่
// on Thai, ß/æ on Option are ы/э — a dead key of dst (";" is the Greek ΄ of ά), or, with
// `connectors`, an intra-word connector.
// Not a Latin letter: Latin layouts put accented letters on digit and punctuation
// keys (AZERTY "2" is é, German ";" is ö), which stay digits and punctuation when
// typed for another layout. The Ukrainian apostrophe has no key of its own on a
// Latin layout, so "мʼяко" is typed "v\\zrj" and the "\\" must not read as punctuation.
public func mapsToWordChar(_ w: Substring, src: LayoutMaps, dst: LayoutMaps,
                           connectors: Bool) -> Bool {
    for ch in w {
        guard let st = src.charToStroke[String(ch)], let m = dst.strokeToChar[st],
              let f = m.unicodeScalars.first else { continue }
        if dst.script != .latin, letterScript(f) == dst.script || dst.deadKeys.contains(st) { return true }
        if connectors, m.count == 1, isWordConnector(Character(m)) { return true }
    }
    return false
}

/// True when `ch` is a digit whose key types a letter on the Latin `dst`: AZERTY "2" is é,
/// so "2сщду" is "école". Part of a word only next to letters (`autoWordCore`).
func digitTypesLetter(_ ch: Character, src: LayoutMaps, dst: LayoutMaps) -> Bool {
    guard ch.isASCII, ch.isNumber, dst.script == .latin, src.script != .latin, let st = src.charToStroke[String(ch)],
          let f = dst.strokeToChar[st]?.unicodeScalars.first else { return false }
    return letterScript(f) == .latin
}

/// True when `ch`, typed on `src`, types a letter or a connector on `dst`, a layout of
/// another script that is not Latin ("," is б, "\\" is ʼ, "9" is ต).
func joinsWord(_ ch: Character, from src: LayoutMaps, to dst: LayoutMaps) -> Bool {
    dst.script != src.script && dst.script != .latin
        && mapsToWordChar(String(ch)[...], src: src, dst: dst, connectors: true)
}

/// True when `ch`, typed on `cur`, joins a word on an enabled layout (`joinsWord`, `digitTypesLetter`):
/// word material for the typed-word run, not a boundary. A char that is itself a
/// connector joins only mid-word.
/// - Parameter inNumber: a digit stands right before it (`AutoRun.inNumber`): "2" in "32" is no é.
public func mapsToOtherScript<L: LayoutMaps>(_ ch: Character, cur: L, enabled: [L], inNumber: Bool = false) -> Bool {
    !isWordConnector(ch) && enabled.contains {
        joinsWord(ch, from: cur, to: $0) || !inNumber && digitTypesLetter(ch, src: cur, dst: $0)
    }
}

// MARK: - Tokenize + per-word conversion

// Tokenize into alternating whitespace / non-whitespace runs (order preserved).
public func tokenize(_ text: String) -> [Substring] {
    var tokens: [Substring] = []
    var i = text.startIndex
    while i < text.endIndex {
        let space = text[i].isWhitespace
        var j = i
        while j < text.endIndex, text[j].isWhitespace == space { j = text.index(after: j) }
        tokens.append(text[i..<j]); i = j
    }
    return tokens
}

// Non-whitespace tokens (the "words") of `text`.
func wordTokens(_ text: String) -> [Substring] {
    tokenize(text).filter { !($0.first?.isWhitespace ?? true) }
}

/// The script most word tokens of `text` are written in (`wordScript`, `among` those
/// scripts); nil with no letters or a tie. Tells the "wrong" layout from the text
/// itself when the user switched layout after mistyping.
public func dominantScript(_ text: String, among: Set<Script>? = nil) -> Script? {
    var n: [Script: Int] = [:]
    for t in wordTokens(text) { if let s = wordScript(t, among: among) { n[s, default: 0] += 1 } }
    guard let top = n.values.max(), n.values.filter({ $0 == top }).count == 1 else { return nil }
    return n.first { $0.value == top }?.key
}

/// True if `text` has a word token written in script `s` (`wordScript`, `among` those scripts).
public func textHasScript(_ text: String, _ s: Script, among: Set<Script>? = nil) -> Bool {
    wordTokens(text).contains { wordScript($0, among: among) == s }
}

// MARK: - Auto-mode word shape
//
// A Cyrillic word typed on a Latin layout may embed punctuation that IS a letter
// on the intended layout (',' is б, ''' is э, ';' is ж, '[' is х on ЙЦУКЕН) —
// "было" arrives as ",skj". Auto-mode must treat such chars as word material, but
// every keyboard also types them as real punctuation, so the shape is vetted here:
//
//   - every char must be a letter or map to a letter of `dst`'s script;
//   - at least two real letters — per-language trigram floors differ, so a
//     floor-dominated string ("z...", "...") beats the score margin on the floor
//     difference alone and would retype "..." as "ююю";
//   - a trailing mapped char converts too — it is the key the user pressed
//     ("vj]" is "мої"); a real trailing ","/"." comes from English text, which
//     the caller's core check rejects.
//
// Returns the word's core — the word minus its leading and trailing mapped-
// punctuation runs — for the caller's plausibility check ("'hello" and "hello,"
// must not fire: the core is a real word). nil when the shape disqualifies.
public func autoWordCore(_ w: String, src: LayoutMaps, dst: LayoutMaps) -> Substring? {
    var letters = 0
    for ch in w {
        if ch.isLetter { letters += 1 }
        else if isWordConnector(ch) { continue }
        else if !mapsToWordChar(String(ch)[...], src: src, dst: dst, connectors: true),
                !digitTypesLetter(ch, src: src, dst: dst) { return nil }
    }
    guard letters >= 2 else { return nil }
    // "2мг" is a number with its unit, not "évu".
    if letters < 3, let first = w.first, digitTypesLetter(first, src: src, dst: dst) { return nil }
    var core = Substring(w)
    while core.first?.isLetter == false { core = core.dropFirst() }
    while core.last?.isLetter == false { core = core.dropLast() }
    return core
}

// Per-word conversion. The "wrong" words are those typed in `src` (the active/wrong
// layout) — identified by script — and only those are converted to `dst`: words with
// src-script letters, and across scripts also words with no dst-script letter whose
// non-digit keys type one on dst (`mapsToWordChar`: ",kz" is "бля", ß/æ are ы/э).
// `strokes`: the keys that typed `text` (see `transliterate`); a mixed-script word
// is still converted by its characters.
// Returns nil if nothing changed.
public func convertWrong(_ text: String, src: LayoutMaps, dst: LayoutMaps, strokes: [KeyStroke?] = []) -> String? {
    var acc = ""
    for t in tokenize(text) {
        if t.first?.isWhitespace ?? false { acc += t; continue }
        let at = text.distance(from: text.startIndex, to: t.startIndex)
        let keys = Array(strokes.dropFirst(at).prefix(t.count))
        // Mid-word layout switch: a token carrying src's script and another (dst's,
        // across scripts) has only its src-script runs converted — transliterating
        // it whole would drag the already-correct half through an unrelated layout.
        let ss = scripts(of: t)
        if ss.count >= 2, ss.contains(src.script), src.script == dst.script || ss.contains(dst.script) {
            acc += convertScriptRuns(String(t), src: src, dst: dst) ?? String(t)
            continue
        }
        // A number stays one, though Thai has letters on the digit keys.
        let wrong = ss.contains(src.script) || (src.script != dst.script && !ss.contains(dst.script)
                                                && mapsToWordChar(t.filter { !$0.isNumber }[...], src: src, dst: dst,
                                                                  connectors: false))
        acc += wrong ? transliterate(String(t), from: src, to: dst, strokes: keys) : String(t)
    }
    return acc == text ? nil : acc
}

// Sub-word conversion for a mid-word layout switch: a single word may mix scripts
// ("ghjсто" — "про" typed on Latin, then the layout switched and "сто" followed).
// Converts every maximal run of `src`-script letters through `src` -> `dst` and
// leaves the rest verbatim, so both readings of a mixed word are expressible:
// src = the pre-switch layout fixes the prefix ("ghjсто" -> "просто"), src = the
// current layout fixes the tail. A key that types a letter in `dst` (on Latin,
// "[" is х) belongs to a run it touches ("[jhошо" -> "хорошо"); away from one it
// stays punctuation ("ghjсто," keeps its comma). `strokes`: the keys that typed
// `text` (see `transliterate`); a key is the same whatever layout it was typed on,
// so a run converts through the keys pressed. Returns nil if nothing changed.
public func convertScriptRuns(_ text: String, src: LayoutMaps, dst: LayoutMaps, strokes: [KeyStroke?] = []) -> String? {
    var acc = "", run = "", runKeys: [KeyStroke?] = []
    func flush() {
        if !run.isEmpty { acc += transliterate(run, from: src, to: dst, strokes: runKeys); run = ""; runKeys = [] }
    }
    func isSrcLetter(_ ch: Character) -> Bool {
        ch.unicodeScalars.contains { letterScript($0) == src.script }
    }
    let chars = Array(text)
    for (i, ch) in chars.enumerated() {
        let joins = !ch.isLetter && mapsToWordChar(String(ch)[...], src: src, dst: dst, connectors: false)
            && (!run.isEmpty || (i + 1 < chars.count && isSrcLetter(chars[i + 1])))
        if isSrcLetter(ch) || joins {
            run.append(ch); runKeys.append(i < strokes.count ? strokes[i] : nil)
        } else { flush(); acc.append(ch) }
    }
    flush()
    return acc == text ? nil : acc
}

// MARK: - What an app did with Return

public enum EnterOutcome: Equatable {
    case newline, submitted, unknown
}

/// A text field as read through the platform accessibility API.
public struct FieldSnapshot: Equatable {
    /// Total length of the field text, UTF-16 units.
    public var count: Int
    /// Caret position (selection start), UTF-16 units.
    public var caret: Int
    /// Selection length, UTF-16 units; 0 for a plain caret.
    public var selected: Int
    /// Text right before the caret — a window, not the whole field.
    public var tail: String

    public init(count: Int, caret: Int, selected: Int = 0, tail: String) {
        self.count = count; self.caret = caret; self.selected = selected; self.tail = tail
    }
}

/// Classifies Return from the field read before it and after the field settled.
/// Anything not matching exactly one reading is `.unknown`, which callers treat as
/// "leave the text alone".
/// - Parameters:
///   - before: the field just before Return; its `tail` must end with `word`.
///   - after: the field once two consecutive reads agree.
///   - word: the buffered word plus its punctuation trail, as typed.
/// - Returns: `.newline` when exactly one line break was inserted right after
///   `word` (letter case may differ — the system capitalizes on Return);
///   `.submitted` when the field was emptied.
public func enterOutcome(before: FieldSnapshot, after: FieldSnapshot, word: String) -> EnterOutcome {
    let w = word.lowercased()
    guard !w.isEmpty, before.selected == 0, before.tail.lowercased().hasSuffix(w) else { return .unknown }
    if before.count > 0, after.count == 0 { return .submitted }
    guard let brk = after.tail.last, ["\n", "\r", "\r\n"].contains(brk) else { return .unknown }
    let width = brk.utf16.count   // "\r\n" is one Character but two UTF-16 units
    guard after.count == before.count + width, after.caret == before.caret + width, after.selected == 0,
          after.tail.dropLast().lowercased().hasSuffix(w)
    else { return .unknown }
    return .newline
}
