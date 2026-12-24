// Dumps macOS keyboard layouts for calibrate.py: one line per character a key types.
//   <layout id> <language> <keyCode> <mods> <dead keyCode or -> <dead mods or -> <character>
// A dead key alone is listed with the accent it types; a pair with the composed character.
// Usage: swift layouts.swift [id substring ...] > layouts.tsv     (no arguments: ids and languages only)
import Carbon

let codes: [UInt16] = [50,18,19,20,21,23,22,26,28,25,29,27,24, 12,13,14,15,17,16,32,34,31,35,33,30,42,
                       0,1,2,3,5,4,38,40,37,41,39, 6,7,8,9,11,45,46,43,47,44]
let layers: [UInt32] = [0, 2, 8, 10]   // plain, Shift, Option, both (UCKeyTranslate modifier bits)
let want = CommandLine.arguments.dropFirst()
let list = TISCreateInputSourceList([kTISPropertyInputSourceType: kTISTypeKeyboardLayout] as CFDictionary, true)
    .takeRetainedValue() as! [TISInputSource]

func property<T>(_ src: TISInputSource, _ key: CFString) -> T? {
    TISGetInputSourceProperty(src, key).map { Unmanaged<AnyObject>.fromOpaque($0).takeUnretainedValue() as! T }
}

for src in list {
    guard let id: String = property(src, kTISPropertyInputSourceID) else { continue }
    let lang = (property(src, kTISPropertyInputSourceLanguages) as [String]?)?.first ?? "-"
    if want.isEmpty { print(id, lang, separator: "\t"); continue }
    guard want.contains(where: { id == $0 }), let data: Data = property(src, kTISPropertyUnicodeKeyLayoutData) else { continue }
    data.withUnsafeBytes { raw in
        let layout = raw.bindMemory(to: UCKeyboardLayout.self).baseAddress
        func press(_ code: UInt16, _ mods: UInt32, _ state: inout UInt32) -> String {
            var len = 0; var buf = [UniChar](repeating: 0, count: 8)
            UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), mods, UInt32(LMGetKbdType()), 0, &state, 8, &len, &buf)
            return String(utf16CodeUnits: buf, count: len)
        }
        func line(_ code: UInt16, _ mods: UInt32, _ dead: (UInt16, UInt32)?, _ s: String) {
            guard !s.isEmpty, !s.unicodeScalars.contains(where: { $0.value < 0x21 || $0.value == 0x7F }) else { return }
            print(id, lang, code, mods, dead.map { "\($0.0)" } ?? "-", dead.map { "\($0.1)" } ?? "-", s, separator: "\t")
        }
        for mods in layers { for code in codes {
            var state: UInt32 = 0
            let s = press(code, mods, &state)
            guard state != 0 else { line(code, mods, nil, s); continue }
            var alone: UInt32 = 0   // the accent a dead key types by itself
            var len = 0; var buf = [UniChar](repeating: 0, count: 8)
            UCKeyTranslate(layout, code, UInt16(kUCKeyActionDown), mods, UInt32(LMGetKbdType()),
                           OptionBits(kUCKeyTranslateNoDeadKeysMask), &alone, 8, &len, &buf)
            line(code, mods, nil, String(utf16CodeUnits: buf, count: len))
            for m2 in [UInt32(0), 2] { for c2 in codes {
                var st = state
                let pair = press(c2, m2, &st)
                if pair.count == 1 { line(c2, m2, (code, mods), pair) }
            } }
        } }
    }
}
