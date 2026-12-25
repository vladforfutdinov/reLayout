import RelayoutNative
import WinSDK
import ReLayoutCore

// Windows counterpart of the macOS `Layout`: build char<->stroke maps for a
// keyboard layout (HKL) by probing ToUnicodeEx over every virtual key × modifier
// combo. Same idea as UCKeyTranslate on macOS — layout-driven, no hand tables.
//
// A stroke's key is its scan code, the place on the keyboard. A virtual key is not: the
// key left of W is VK_Q on Russian and VK_A on French.
//
// mods encoding (must match between any two layouts being converted):
//   0 = none, 1 = Shift, 2 = AltGr (Ctrl+Alt), 3 = Shift+AltGr
final class WinLayout: AutoLayout {
    let hkl: HKL
    let id: String
    private(set) var charToStroke: [String: KeyStroke] = [:]
    private(set) var strokeToChar: [KeyStroke: String] = [:]
    private(set) var deadKeys: Set<KeyStroke> = []
    private var virtualKeys: [UInt16: UINT] = [:]   // by scan code
    private(set) var script = Script.common

    private init(_ hkl: HKL) {
        self.hkl = hkl
        // Full HKL, not just its LANGID: two layouts of one language must differ.
        self.id = String(UInt(bitPattern: hkl), radix: 16)
        build()
    }

    /// BCP-47 language of this layout ("ru", "uk", "en"), for the trigram model.
    var languageCode: String? { localeName()?.split(separator: "-").first.map(String.init) }   // "fil-PH" is not "fi"

    /// The layout's locale ("uk-UA"); nil when Windows names none for its language id.
    func localeName() -> String? {
        let lcid = DWORD(UInt(bitPattern: hkl) & 0xFFFF)
        var loc = [WCHAR](repeating: 0, count: 85)   // LOCALE_NAME_MAX_LENGTH
        let n = LCIDToLocaleName(lcid, &loc, Int32(loc.count), 0)
        guard n > 1 else { return nil }
        return String(decoding: loc.prefix(Int(n - 1)), as: UTF16.self)
    }

    /// Human-readable language name for this layout (e.g. "Ukrainian", "English"),
    /// derived from the LANGID. Falls back to the hex id if lookup fails.
    var displayName: String {
        guard var loc = localeName().map({ Array($0.utf16) + [0] }) else { return id }
        var disp = [WCHAR](repeating: 0, count: 128)
        let m = GetLocaleInfoEx(&loc, DWORD(0x6f /* LOCALE_SLOCALIZEDLANGUAGENAME */), &disp, Int32(disp.count))
        return m > 1 ? String(decoding: disp.prefix(Int(m - 1)), as: UTF16.self) : id
    }

    /// The virtual key this layout gives the key at `scan`; nil for one that types nothing.
    func virtualKey(_ scan: UInt16) -> UINT? { virtualKeys[scan] }

    // Maps are built once per HKL: ~900 ToUnicodeEx calls each. Both the hook thread
    // and the UI thread ask, so the cache is locked; a layout is built outside the
    // lock (two threads may both build one, and the first stored wins).
    private static var cache: [UInt: WinLayout] = [:]
    private static let cacheLock: UnsafeMutablePointer<SRWLOCK> = {
        let p = UnsafeMutablePointer<SRWLOCK>.allocate(capacity: 1)
        InitializeSRWLock(p)
        return p
    }()

    private static func of(_ hkl: HKL) -> WinLayout {
        let key = UInt(bitPattern: hkl)
        AcquireSRWLockShared(cacheLock)
        let hit = cache[key]
        ReleaseSRWLockShared(cacheLock)
        if let hit { return hit }
        let built = WinLayout(hkl)
        AcquireSRWLockExclusive(cacheLock)
        defer { ReleaseSRWLockExclusive(cacheLock) }
        if let l = cache[key] { return l }
        cache[key] = built
        return built
    }

    /// True when installed layouts are of two scripts or more — auto mode needs a pair.
    static func crossScriptAvailable() -> Bool {
        autoCorrectAvailable(installedList())
    }

    /// All installed keyboard layouts, in system order.
    static func installedList() -> [WinLayout] {
        let n = GetKeyboardLayoutList(0, nil)
        guard n > 0 else { return [] }
        var handles = [HKL?](repeating: nil, count: Int(n))
        let got = GetKeyboardLayoutList(n, &handles)
        var out: [WinLayout] = []
        for i in 0..<Int(got) where handles[i] != nil { out.append(of(handles[i]!)) }
        return out
    }

    /// Layout of the focused window's input thread.
    static func current() -> WinLayout? {
        guard let focus = focusWindow() else { return nil }
        let tid = GetWindowThreadProcessId(focus, nil)
        guard let h = GetKeyboardLayout(tid) else { return nil }
        return of(h)
    }

    private func build() {
        // (mods index, shift?, altgr?)
        let combos: [(idx: UInt32, shift: Bool, altgr: Bool)] = [
            (0, false, false), (1, true, false), (2, false, true), (3, true, true),
        ]
        // ToUnicodeEx flag 0x4 (Win10 1607+): translate WITHOUT mutating the live
        // keyboard state — avoids the classic dead-key state corruption.
        let noChange: UINT = 0x4

        // Numpad VKs (0x60-0x6F) are skipped: they precede the OEM keys and would
        // claim `.`/`,`/`/` with their own, layout-independent meaning.
        let keys: [(vk: UINT, scan: UINT)] = (0x20...0xFF).compactMap { (v: Int) -> (vk: UINT, scan: UINT)? in
            guard !(0x60...0x6F).contains(v) else { return nil }
            let scan = MapVirtualKeyExW(UINT(v), 0 /* MAPVK_VK_TO_VSC */, hkl)
            return scan == 0 ? nil : (vk: UINT(v), scan: scan)
        }
        var samples: [(stroke: KeyStroke, text: String)] = [], dead: [(stroke: KeyStroke, accent: WCHAR)] = []
        for c in combos {
            var state = [BYTE](repeating: 0, count: 256)
            if c.shift { state[Int(VK_SHIFT)] = 0x80 }
            if c.altgr { state[Int(VK_CONTROL)] = 0x80; state[Int(VK_MENU)] = 0x80 }
            for k in keys {
                var buf = [WCHAR](repeating: 0, count: 8)
                let r = ToUnicodeEx(k.vk, k.scan, state, &buf, 8, noChange, hkl)
                guard r != 0 else { continue }   // < 0: a dead key, `buf` has its accent
                let s = String(decoding: buf.prefix(Int(abs(r))), as: UTF16.self)
                guard let f = s.unicodeScalars.first, f.value >= 0x20 else { continue }
                let stroke = KeyStroke(keyCode: UInt16(k.scan), mods: c.idx)
                if virtualKeys[UInt16(k.scan)] == nil { virtualKeys[UInt16(k.scan)] = k.vk }
                samples.append((stroke, s))
                if r < 0 { dead.append((stroke, buf[0])) }
            }
        }
        (charToStroke, strokeToChar) = layoutTables(samples, pairs: deadPairs(dead, samples))
        deadKeys = Set(strokeToChar.keys.compactMap(\.dead))
        script = layoutScript(strokeToChar)
    }

    /// What each key types after each dead key (`relayout_dead_pairs`).
    private func deadPairs(_ dead: [(stroke: KeyStroke, accent: WCHAR)], _ samples: [(stroke: KeyStroke, text: String)])
        -> [(stroke: KeyStroke, text: String)] {
        guard !dead.isEmpty else { return [] }
        let cap = 4096
        var table = [UInt16](repeating: 0, count: cap * 3)
        let n = Int(relayout_dead_pairs(UnsafeMutableRawPointer(hkl), &table, Int32(cap)))
        let keys = Dictionary(grouping: samples, by: \.text)
        var pairs: [(stroke: KeyStroke, text: String)] = []
        for t in 0..<n {
            let letter = String(decoding: [table[t * 3 + 1]], as: UTF16.self)
            let composed = String(decoding: [table[t * 3 + 2]], as: UTF16.self)
            for d in dead where d.accent == table[t * 3] {
                for key in keys[letter] ?? [] { pairs.append((key.stroke.after(d.stroke), composed)) }
            }
        }
        return pairs
    }
}
