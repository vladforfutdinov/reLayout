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
    public init(keyCode: UInt16, mods: UInt32) {
        self.keyCode = keyCode
        self.mods = mods
    }
}

// Conversion-relevant surface of a keyboard layout. Lets the engine run over a
// live layout or injected fixtures (tests) without knowing how the maps are built.
//   strokeToChar : physical key+mods  -> produced character
//   charToStroke : produced character -> physical key+mods   (reverse)
public protocol LayoutMaps {
    var charToStroke: [String: KeyStroke] { get }
    var strokeToChar: [KeyStroke: String] { get }
    var script: Script { get }
}

extension LayoutMaps {
    public var isCyrillic: Bool { script == .cyrillic }
}

/// Builds a layout's two tables from samples of what each key stroke types, in any order.
/// A character typed by several strokes maps back to the one with the numerically
/// smallest `mods` (both platforms encode fewer modifiers as a smaller value), then
/// the smallest key code; a stroke that types several strings keeps its first sample.
public func layoutTables(_ samples: [(stroke: KeyStroke, text: String)])
    -> (charToStroke: [String: KeyStroke], strokeToChar: [KeyStroke: String]) {
    var c2s: [String: KeyStroke] = [:], s2c: [KeyStroke: String] = [:]
    let ranked = samples.enumerated().sorted {
        ($0.element.stroke.mods, $0.element.stroke.keyCode, $0.offset) < ($1.element.stroke.mods, $1.element.stroke.keyCode, $1.offset)
    }.map(\.element)
    for (stroke, text) in ranked {
        if s2c[stroke] == nil { s2c[stroke] = text }
        if c2s[text] == nil { c2s[text] = stroke }
    }
    return (c2s, s2c)
}

// MARK: - Transliteration
//
// char --(source.charToStroke)--> stroke --(target.strokeToChar)--> char
// Layout-driven, so the Option/AltGr layer (ß/æ <-> ы/э) resolves automatically —
// no hand-coded character tables.

/// - Parameter strokes: the key strokes that typed `text`, one per character where
///   known (nil, or a shorter array, falls back to the reverse map). A pressed key
///   is authoritative; the character's case is kept (Caps Lock types a capital on a
///   plain stroke).
public func transliterate(_ text: String, from src: LayoutMaps, to dst: LayoutMaps,
                          strokes: [KeyStroke?] = []) -> String {
    var out = ""
    for (i, ch) in text.enumerated() {
        let key = String(ch)
        if i < strokes.count, let stroke = strokes[i], let mapped = dst.strokeToChar[stroke] {
            out += ch.isUppercase && mapped.first?.isLowercase == true ? mapped.uppercased() : mapped
        } else if let stroke = src.charToStroke[key], let mapped = dst.strokeToChar[stroke] {
            out += mapped
        } else if ch.unicodeScalars.count > 1 {
            // A grapheme cluster that is several keys: Thai "ต่" is the 9 key then
            // the j key, so each scalar is looked up on its own.
            for u in ch.unicodeScalars {
                let k = String(u)
                if let stroke = src.charToStroke[k], let mapped = dst.strokeToChar[stroke] {
                    out += mapped
                } else {
                    out += k
                }
            }
        } else {
            out += key
        }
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

// MARK: - Script detection

public func isCyrLetter(_ u: Unicode.Scalar) -> Bool {
    (0x0400...0x04FF).contains(u.value) || (0x0500...0x052F).contains(u.value)
}

public func hasCyr(_ w: Substring) -> Bool { w.unicodeScalars.contains(where: isCyrLetter) }

func isLatinLetter(_ u: Unicode.Scalar) -> Bool {
    let v = u.value
    if (0x41...0x5A).contains(v) || (0x61...0x7A).contains(v) { return true }
    // Latin-1 Supplement + Latin Extended-A/B letters (ä ö ü ß é …), minus × ÷
    if (0xC0...0x24F).contains(v) && v != 0xD7 && v != 0xF7 { return true }
    return false
}

public func hasLatin(_ w: Substring) -> Bool { w.unicodeScalars.contains(where: isLatinLetter) }

// Characters that live INSIDE a word but are not letters: the hyphen ("кое-что")
// and the Ukrainian apostrophe ("мʼяко", typed as "v\\zrj" — "\\" is ʼ on the
// Ukrainian layout). The models are built from a plain word list and carry none of
// them, so scoring splits on them.
// The ASCII "'" is deliberately NOT one: it is э on ЙЦУКЕН, real word material
// ("'nj" is "это").
public func isWordConnector(_ ch: Character) -> Bool {
    ch == "-" || ch == "–" || ch == "—" || ch == "\u{02BC}" || ch == "\u{2019}"
}

// A word is wrong-but-Cyrillic-target if any of its chars (which src can type) maps
// to a Cyrillic letter in dst. Catches the Option layer (ß/æ -> ы/э), neither a-z nor Cyrillic.
func mapsToCyr(_ w: Substring, src: LayoutMaps, dst: LayoutMaps) -> Bool {
    mapsToWordChar(w, src: src, dst: dst, connectors: false)
}

// True if `ch`, retyped src -> dst, becomes an intra-word connector.
public func mapsToConnector(_ ch: Character, src: LayoutMaps, dst: LayoutMaps) -> Bool {
    guard let st = src.charToStroke[String(ch)], let m = dst.strokeToChar[st],
          m.count == 1 else { return false }
    return isWordConnector(Character(m))
}

// True if `w` holds a letter (or combining mark) of a script that is neither Latin
// nor Cyrillic and that `src` itself types — Thai text on the Thai layout. Such a
// token is src-script text the way Latin is on a Latin layout, so the hotkey may
// retype it on `dst` ("้ำสนด" -> "hello"). A Latin layout (plain "a" on its base
// layer) types π or µ on Option: not such text.
func typesOtherScriptLetter(_ w: Substring, src: LayoutMaps) -> Bool {
    src.charToStroke["a"]?.mods != 0 && w.unicodeScalars.contains { u in
        !isLatinLetter(u) && !isCyrLetter(u)
            && (u.properties.isAlphabetic || u.properties.generalCategory == .nonspacingMark)
            && src.charToStroke[String(u)] != nil
    }
}

// True if any char of `w`, retyped src -> dst, becomes a letter (or a combining
// mark) of a non-Latin script — Thai "9" is ต, "j" is ่ — so the key belongs to a
// word typed on the wrong layout rather than ending it. The typed-word buffer asks
// this beside `mapsToWordChar`, which knows only Cyrillic.
public func mapsToOtherScriptLetter(_ w: Substring, src: LayoutMaps, dst: LayoutMaps) -> Bool {
    for ch in w {
        guard let st = src.charToStroke[String(ch)], let m = dst.strokeToChar[st],
              let f = m.unicodeScalars.first, !isLatinLetter(f) else { continue }
        if f.properties.isAlphabetic || f.properties.generalCategory == .nonspacingMark { return true }
    }
    return false
}

// True if any char of `w` becomes word material when retyped src -> dst: a
// Cyrillic letter, or — with `connectors` — an intra-word connector. The
// Ukrainian apostrophe has no key of its own on a Latin layout, so "мʼяко" is
// typed "v\\zrj" and the "\\" must not read as punctuation.
public func mapsToWordChar(_ w: Substring, src: LayoutMaps, dst: LayoutMaps,
                           connectors: Bool) -> Bool {
    for ch in w {
        guard let st = src.charToStroke[String(ch)], let m = dst.strokeToChar[st],
              let f = m.unicodeScalars.first else { continue }
        if isCyrLetter(f) { return true }
        if connectors, m.count == 1, isWordConnector(Character(m)) { return true }
    }
    return false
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

// Majority script across the letter-bearing word tokens of `text`.
// true = Cyrillic dominates, false = Latin dominates, nil = no letters or a tie.
// Used to detect the "wrong" layout from the text itself when the system's
// current layout no longer matches what was typed (user switched after mistyping).
public func dominantScript(_ text: String) -> Bool? {
    var cyr = 0, lat = 0
    for t in wordTokens(text) {
        if hasCyr(t) { cyr += 1 } else if hasLatin(t) { lat += 1 }
    }
    if cyr > lat { return true }
    if lat > cyr { return false }
    return nil
}

// True if `text` has at least one word token of the given script (Cyrillic if
// `cyrillic`, else Latin-without-Cyrillic).
public func textHasScript(_ text: String, cyrillic: Bool) -> Bool {
    for t in wordTokens(text) {
        if cyrillic ? hasCyr(t) : (hasLatin(t) && !hasCyr(t)) { return true }
    }
    return false
}

// MARK: - Auto-mode word shape
//
// A Cyrillic word typed on a Latin layout may embed punctuation that IS a letter
// on the intended layout (',' is б, ''' is э, ';' is ж, '[' is х on ЙЦУКЕН) —
// "было" arrives as ",skj". Auto-mode must treat such chars as word material, but
// every keyboard also types them as real punctuation, so the shape is vetted here:
//
//   - every char must be a letter or map to a Cyrillic letter in `dst`;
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
        else if !mapsToWordChar(String(ch)[...], src: src, dst: dst, connectors: true) { return nil }
    }
    guard letters >= 2 else { return nil }
    var core = Substring(w)
    while core.first?.isLetter == false { core = core.dropFirst() }
    while core.last?.isLetter == false { core = core.dropLast() }
    return core
}

// Per-word conversion. The "wrong" words are those typed in `src` (the active/wrong
// layout) — identified by script — and only those are converted to `dst`.
//   src Cyrillic -> convert words containing Cyrillic
//   src Latin    -> convert words with Latin letters (or src->dst Cyrillic-mapping, e.g. ß/æ)
// `strokes`: the keys that typed `text` (see `transliterate`); a mixed-script word
// is still converted by its characters.
// Returns nil if nothing changed.
public func convertWrong(_ text: String, src: LayoutMaps, dst: LayoutMaps, strokes: [KeyStroke?] = []) -> String? {
    var acc = ""
    for t in tokenize(text) {
        if t.first?.isWhitespace ?? false { acc += t; continue }
        let at = text.distance(from: text.startIndex, to: t.startIndex)
        let keys = Array(strokes.dropFirst(at).prefix(t.count))
        // Mid-word layout switch: a token carrying both scripts has only its
        // src-script runs converted — transliterating it whole would drag the
        // already-correct half through an unrelated layout.
        if hasCyr(t), hasLatin(t) {
            acc += convertScriptRuns(String(t), src: src, dst: dst) ?? String(t)
            continue
        }
        let wrong: Bool
        if src.isCyrillic {
            wrong = hasCyr(t)
        } else {
            wrong = !hasCyr(t) && (hasLatin(t) || mapsToCyr(t, src: src, dst: dst)
                                   || typesOtherScriptLetter(t, src: src))
        }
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
        ch.unicodeScalars.contains(where: src.isCyrillic ? isCyrLetter : isLatinLetter)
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
