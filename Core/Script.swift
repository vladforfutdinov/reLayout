// Writing systems: which script a character belongs to and which script a layout types.
// The Swift stdlib exposes no Unicode Script property, so the ranges are kept here.

/// A writing system by its ISO 15924 code ("Latn", "Cyrl", "Thai").
public struct Script: Hashable, CustomStringConvertible {
    public let code: String
    public init(_ code: String) { self.code = code }
    public var description: String { code }

    public static let latin = Script("Latn")
    public static let cyrillic = Script("Cyrl")
    public static let thai = Script("Thai")
    /// No script: a layout that types no letter of a known script.
    public static let common = Script("Zyyy")
}

private let scriptRanges: [(ClosedRange<UInt32>, Script)] = [
    (0x0041...0x005A, .latin), (0x0061...0x007A, .latin),
    (0x00C0...0x00D6, .latin), (0x00D8...0x00F6, .latin), (0x00F8...0x024F, .latin),
    (0x0370...0x03FF, Script("Grek")), (0x1F00...0x1FFF, Script("Grek")),
    (0x0400...0x052F, .cyrillic),
    (0x0530...0x058F, Script("Armn")),
    (0x0590...0x05FF, Script("Hebr")),
    (0x0600...0x06FF, Script("Arab")), (0x0750...0x077F, Script("Arab")), (0x08A0...0x08FF, Script("Arab")),
    (0x0700...0x074F, Script("Syrc")),
    (0x0780...0x07BF, Script("Thaa")),
    (0x07C0...0x07FF, Script("Nkoo")),
    (0x0840...0x085F, Script("Mand")),
    (0x0900...0x097F, Script("Deva")),
    (0x0980...0x09FF, Script("Beng")),
    (0x0A00...0x0A7F, Script("Guru")),
    (0x0A80...0x0AFF, Script("Gujr")),
    (0x0B00...0x0B7F, Script("Orya")),
    (0x0B80...0x0BFF, Script("Taml")),
    (0x0C00...0x0C7F, Script("Telu")),
    (0x0C80...0x0CFF, Script("Knda")),
    (0x0D00...0x0D7F, Script("Mlym")),
    (0x0D80...0x0DFF, Script("Sinh")),
    (0x0E00...0x0E7F, .thai),
    (0x0E80...0x0EFF, Script("Laoo")),
    (0x0F00...0x0FFF, Script("Tibt")),
    (0x1000...0x109F, Script("Mymr")),
    (0x10A0...0x10FF, Script("Geor")), (0x1C90...0x1CBF, Script("Geor")), (0x2D00...0x2D2F, Script("Geor")),
    (0x1100...0x11FF, Script("Hang")), (0x3130...0x318F, Script("Hang")), (0xAC00...0xD7AF, Script("Hang")),
    (0x1200...0x139F, Script("Ethi")),
    (0x13A0...0x13FF, Script("Cher")),
    (0x1400...0x167F, Script("Cans")),
    (0x1680...0x169F, Script("Ogam")),
    (0x16A0...0x16FF, Script("Runr")),
    (0x1700...0x171F, Script("Tglg")),
    (0x1780...0x17FF, Script("Khmr")),
    (0x1800...0x18AF, Script("Mong")),
    (0x1C50...0x1C7F, Script("Olck")),
    (0x2D30...0x2D7F, Script("Tfng")),
    (0x3040...0x309F, Script("Hira")),
    (0x30A0...0x30FF, Script("Kana")),
    (0x3400...0x4DBF, Script("Hani")), (0x4E00...0x9FFF, Script("Hani")),
    (0xA930...0xA95F, Script("Rjng")),
    (0xAAE0...0xAAFF, Script("Mtei")), (0xABC0...0xABFF, Script("Mtei")),
    (0x104B0...0x104FF, Script("Osge")),
    (0x10D00...0x10D3F, Script("Rohg")),
    (0x16B00...0x16B8F, Script("Hmng")),
    (0x1E2C0...0x1E2FF, Script("Wcho")),
    (0x1E900...0x1E95F, Script("Adlm")),
]

/// The script of `u`, or nil for a character of no listed script (digits, punctuation,
/// general combining marks, Latin Extended Additional and other ranges not in the table).
public func scriptOf(_ u: Unicode.Scalar) -> Script? {
    scriptRanges.first { $0.0.contains(u.value) }?.1
}

/// The script a layout types: the most frequent script among the first characters of
/// its unmodified keys (`mods == 0`), else among all its keys; `.common` when none has one.
/// Ties go to the script that sorts first by code, so the result does not depend on
/// dictionary order.
public func layoutScript(_ strokeToChar: [KeyStroke: String]) -> Script {
    func majority(_ values: [String]) -> Script? {
        var n: [Script: Int] = [:]
        for v in values { if let s = v.unicodeScalars.first.flatMap(scriptOf) { n[s, default: 0] += 1 } }
        return n.max { $0.value != $1.value ? $0.value < $1.value : $0.key.code > $1.key.code }?.key
    }
    return majority(strokeToChar.filter { $0.key.mods == 0 && $0.key.dead == nil }.map(\.value))
        ?? majority(Array(strokeToChar.values)) ?? .common
}

/// The script of `u` when it is a letter or a combining mark; nil for digits, punctuation
/// and symbols of any script (Thai ๙ and ฿ included).
public func letterScript(_ u: Unicode.Scalar) -> Script? {
    let p = u.properties
    guard p.isAlphabetic || p.generalCategory == .nonspacingMark || p.generalCategory == .spacingMark else { return nil }
    return scriptOf(u)
}

/// True when `w` holds a letter of script `s`.
public func has<S: StringProtocol>(_ w: S, _ s: Script) -> Bool {
    w.unicodeScalars.contains { letterScript($0) == s }
}

/// The scripts of the letters in `w`; with `among`, only those (a stray Option-layer π
/// in Latin text is no Greek word when no Greek layout is enabled).
public func scripts<S: StringProtocol>(of w: S, among: Set<Script>? = nil) -> Set<Script> {
    Set(w.unicodeScalars.compactMap(letterScript)).filter { among?.contains($0) ?? true }
}

/// The script a word is written in: a non-Latin one when it has any such letter (Latin
/// letters turn up in any text), the most frequent of them when several; else Latin;
/// nil without letters. `among` limits the scripts counted, as in `scripts(of:among:)`.
public func wordScript<S: StringProtocol>(_ w: S, among: Set<Script>? = nil) -> Script? {
    var n: [Script: Int] = [:]
    for u in w.unicodeScalars {
        if let s = letterScript(u), among?.contains(s) ?? true { n[s, default: 0] += 1 }
    }
    let other = n.filter { $0.key != .latin }
    return other.max { $0.value != $1.value ? $0.value < $1.value : $0.key.code > $1.key.code }?.key
        ?? (n[.latin] != nil ? .latin : nil)
}

/// Languages typed on any layout of a script even when no enabled layout has them:
/// they gate the auto-correct decision ("еще" is Russian on a Ukrainian layout).
public let scriptCommonLanguages: [Script: [String]] = [.cyrillic: ["ru", "uk"], .latin: ["en"]]

/// Whether auto-correct can act: the enabled layouts are of at least two scripts. The
/// spell-check override converts without a trigram model of the target.
public func autoCorrectAvailable<L: LayoutMaps>(_ enabled: [L]) -> Bool {
    Set(enabled.map(\.script)).count >= 2
}
