// Windows end-to-end harness: a window with a RichEdit (what Notepad uses; it has
// native UI Automation text, a plain EDIT has none), typed into with
// SendInput scan codes that carry the dev build's e2e marker (the hook drops other
// injected keys), checked by reading the control back. Run by scripts/e2e-win.ps1
// in the interactive session; keep in step with scripts/e2e/harness.swift (macOS).
import WinSDK
import Foundation

let marker: ULONG_PTR = 0x524C_4532   // e2eKeyMarker in windows/WinHotkey.swift

// Set-1 scan codes of the US keyboard; with KEYEVENTF_SCANCODE Windows maps them
// through the foreground layout, like a physical key.
let scans: [Character: WORD] = [
    "q": 0x10, "w": 0x11, "e": 0x12, "r": 0x13, "t": 0x14, "y": 0x15, "u": 0x16, "i": 0x17, "o": 0x18,
    "p": 0x19, "[": 0x1A, "a": 0x1E, "s": 0x1F, "d": 0x20, "f": 0x21, "g": 0x22, "h": 0x23, "j": 0x24,
    "k": 0x25, "l": 0x26, ";": 0x27, "'": 0x28, "z": 0x2C, "x": 0x2D, "c": 0x2E, "v": 0x2F, "b": 0x30,
    "n": 0x31, "m": 0x32, ",": 0x33, ".": 0x34, " ": 0x39, "\t": 0x0F, "\r": 0x1C,
    "1": 0x02, "2": 0x03, "3": 0x04, "9": 0x0A, "0": 0x0B, "\u{8}": 0x0E,
]
/// Typed with Shift: the key it is on.
let shifted: [Character: Character] = ["!": "1"]
let scanCtrl: WORD = 0x1D, scanAlt: WORD = 0x38, scanLShift: WORD = 0x2A
let scanHome: WORD = 0x47, scanRShift: WORD = 0x36, scanEquals: WORD = 0x0D, scanBackspace: WORD = 0x0E

var mainWindow: HWND?
var edit: HWND?
var password: HWND?   // an ES_PASSWORD EDIT below the RichEdit
var returns: [Bool] = []   // every Return the window got: was Shift down
var uiThread: DWORD = 0

func pause(_ ms: DWORD) { Sleep(ms) }
/// Unbuffered: the process ends with ExitProcess, which would drop buffered output.
func say(_ s: String) { FileHandle.standardOutput.write(Data((s + "\n").utf8)) }

func key(_ scan: WORD, down: Bool, extra: ULONG_PTR = marker, extended: Bool = false) {
    var i = INPUT()
    i.type = DWORD(INPUT_KEYBOARD)
    i.ki = KEYBDINPUT(wVk: 0, wScan: scan,
                      dwFlags: DWORD(KEYEVENTF_SCANCODE) | (down ? 0 : DWORD(KEYEVENTF_KEYUP))
                          | (extended ? DWORD(KEYEVENTF_EXTENDEDKEY) : 0),
                      time: 0, dwExtraInfo: extra)
    SendInput(1, &i, Int32(MemoryLayout<INPUT>.size))
    pause(down ? 10 : 35)
}

func type(_ s: String) {
    for c in s {
        let base = shifted[c] ?? Character(c.lowercased())
        guard let sc = scans[base] else { fatalError("no scan code for \(c.debugDescription)") }
        // Right Shift: a Left Shift tap is half the hotkey.
        let shift = c.isUppercase || shifted[c] != nil
        if shift { key(scanRShift, down: true) }
        key(sc, down: true); key(sc, down: false)
        if shift { key(scanRShift, down: false) }
    }
}

/// The default retype hotkey, Left Shift tapped twice.
func hotkey() {
    for _ in 0..<2 { key(scanLShift, down: true); key(scanLShift, down: false); pause(60) }
    pause(100)
}

/// A click in a field: the app's mouse hook ends its word buffer and undo window.
func click(_ control: HWND? = edit) {
    var r = RECT()
    GetWindowRect(control, &r)
    SetCursorPos((r.left + r.right) / 2, (r.top + r.bottom) / 2)
    for flag in [MOUSEEVENTF_LEFTDOWN, MOUSEEVENTF_LEFTUP] {
        var i = INPUT()
        i.type = DWORD(INPUT_MOUSE)
        i.mi.dwFlags = DWORD(flag)
        SendInput(1, &i, Int32(MemoryLayout<INPUT>.size))
        pause(40)
    }
}

/// Line breaks read as "\n": RichEdit keeps "\r" internally.
func fieldText(_ control: HWND? = edit) -> String {
    let n = Int(SendMessageW(control, UINT(WM_GETTEXTLENGTH), 0, 0))
    var buf = [WCHAR](repeating: 0, count: n + 1)
    _ = buf.withUnsafeMutableBufferPointer {
        SendMessageW(control, UINT(WM_GETTEXT), WPARAM(n + 1), LPARAM(Int(bitPattern: $0.baseAddress)))
    }
    return String(decoding: buf.prefix(n), as: UTF16.self)
        .replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
}

func setField(_ s: String, selectAll: Bool, in control: HWND? = edit) {
    s.withCString(encodedAs: UTF16.self) { _ = SendMessageW(control, UINT(WM_SETTEXT), 0, LPARAM(Int(bitPattern: $0))) }
    let n = s.utf16.count
    _ = SendMessageW(control, UINT(EM_SETSEL), WPARAM(selectAll ? 0 : n), LPARAM(n))
}

func layouts() -> [HKL] {
    var list = [HKL?](repeating: nil, count: 16)
    let n = Int(GetKeyboardLayoutList(16, &list))
    return list.prefix(n).compactMap { $0 }
}
func lang(_ h: HKL) -> Int { Int(UInt(bitPattern: Int(bitPattern: UnsafeRawPointer(h))) & 0xFFFF) }
func currentLayout() -> HKL? { GetKeyboardLayout(uiThread) }

func select(_ h: HKL) {
    _ = PostMessageW(edit, UINT(WM_INPUTLANGCHANGEREQUEST), 0, LPARAM(Int(bitPattern: UnsafeRawPointer(h))))
    for _ in 0..<30 where currentLayout() != h { pause(10) }
    pause(50)
}

var latin: HKL!
var failures = 0
/// Run before the process exits, on an abort too.
var cleanup: () -> Void = {}

/// Stops the run rather than type into whatever window has focus instead.
func requireFocus() {
    for _ in 0..<40 {
        if GetForegroundWindow() == mainWindow { return }
        // A process may take the foreground right after it sent input; this Alt is
        // unmarked, so the app's hook ignores it.
        key(scanAlt, down: true, extra: 0); key(scanAlt, down: false, extra: 0)
        SetForegroundWindow(mainWindow)
        pause(50)
    }
    var title = [WCHAR](repeating: 0, count: 128)
    GetWindowTextW(GetForegroundWindow(), &title, 128)
    say("ABORT the test window is not in the foreground (\(String(decodingCString: title, as: UTF16.self).debugDescription) is); nothing more is typed")
    cleanup()
    ExitProcess(3)
}

func reset(_ s: String = "", selectAll: Bool = false) {
    requireFocus()
    click()
    setField(s, selectAll: selectAll)
    select(latin)
}

func expect(_ name: String, _ want: String, cyrillic: Bool? = nil, language: Int? = nil,
            timeout: Int = 3000, settle: DWORD = 0, in control: HWND? = edit) {
    if settle > 0 { pause(settle) }
    var got = ""
    for _ in 0..<(timeout / 50) {
        got = fieldText(control)
        if got == want { break }
        pause(50)
    }
    pause(200)
    let lay = currentLayout().map(lang) ?? 0
    let layOK = cyrillic.map { $0 == (lay != lang(latin)) } ?? true && language.map { $0 == lay } ?? true
    if got == want, layOK {
        say("PASS  \(name)")
    } else {
        failures += 1
        say("FAIL  \(name)\n      want \(want.debugDescription)"
              + (cyrillic.map { $0 ? " on Cyrillic" : " on Latin" } ?? "")
              + (language.map { " on \(String($0, radix: 16))" } ?? "")
              + "\n      got  \(got.debugDescription) on \(String(lay, radix: 16))")
    }
}

func findWindow(_ cls: String) -> HWND? { cls.withCString(encodedAs: UTF16.self) { FindWindowW($0, nil) } }

/// Records a hotkey in the app's own Settings window: a key that types needs Ctrl, Alt or Win.
func recorderScenarios() {
    let idHotkeyField: Int32 = 105   // windows/WinSettings.swift
    PostMessageW(findWindow("ReLayoutTrayWnd"), UINT(WM_COMMAND), 1 /* menuSettings */, 0)
    for _ in 0..<300 where findWindow("ReLayoutSettingsWnd") == nil { pause(50) }   // cold dictionaries: seconds
    pause(500)
    guard let settings = findWindow("ReLayoutSettingsWnd"), let field = GetDlgItem(settings, idHotkeyField) else {
        failures += 1
        return say("FAIL  recorder: no Settings window (tray \(findWindow("ReLayoutTrayWnd") != nil), settings \(findWindow("ReLayoutSettingsWnd") != nil))")
    }
    func record() -> String {
        SendMessageW(settings, UINT(WM_COMMAND), WPARAM(idHotkeyField), LPARAM(Int(bitPattern: field)))
        pause(200)
        return fieldText(field)
    }
    func check(_ name: String, _ ok: Bool) {
        if ok { return say("PASS  \(name)") }
        failures += 1
        say("FAIL  \(name)\n      got  \(fieldText(field).debugDescription)")
    }
    let prompt = record()
    type("a"); pause(300)
    check("recorder: a letter alone is refused", fieldText(field) == prompt)
    _ = record(); type("A"); pause(700)   // past the double-tap window: Shift's release is no tap either
    let f9: WORD = 0x43
    key(f9, down: true); key(f9, down: false); pause(300)
    check("recorder: Shift+letter refused, F9 alone taken", fieldText(field) == "F9")
    SendMessageW(settings, UINT(WM_CLOSE), 0, 0)
}

func expectReturns(_ name: String, _ count: Int, shift: Bool) {
    let got = returns
    if got == Array(repeating: shift, count: count) { return say("PASS  \(name)") }
    failures += 1
    say("FAIL  \(name)\n      want \(count) with Shift \(shift)\n      got  \(got)")
}

func loadLayout(_ klid: String) -> HKL? {
    klid.withCString(encodedAs: UTF16.self) { LoadKeyboardLayoutW($0, 0) }
}

/// Leaves the layout `klid` and Russian alone for a pass; `latin` becomes the first.
/// The layouts come back as after `runThai`.
func onlyWithRussian(_ klid: String, _ id: Int, _ name: String) -> (HKL, HKL)? {
    pause(500)
    let before = layouts()
    guard let own = loadLayout(klid), let russian = loadLayout("00000419") else { say("SKIP  no \(name) or Russian layout"); return nil }
    latin = own
    // Windows does not unload the default input language: this one takes its place for the pass.
    var old: HKL?, new: HKL? = own
    SystemParametersInfoW(0x0059 /* SPI_GETDEFAULTINPUTLANG */, 0, &old, 0)
    SystemParametersInfoW(0x005A /* SPI_SETDEFAULTINPUTLANG */, 0, &new, 0)
    cleanup = { SystemParametersInfoW(0x005A, 0, &old, 0) }
    requireFocus()
    select(own)
    before.filter { ![id, 0x0419].contains(lang($0)) }.forEach { UnloadKeyboardLayout($0) }
    pause(800)
    let now = layouts().map(lang)
    guard Set(now) == [id, 0x0419] else {
        say("SKIP  could not get \(name) + Russian alone; have \(now.map { String($0, radix: 16) })")
        return nil
    }
    say("layouts \(now.map { String($0, radix: 16) })")
    return (own, russian)
}

/// French letters on the digit row (é è ç à are 2 7 9 0), with French and Russian as the
/// only layouts, then with en-US too (argument `french`).
func runFrench() -> Int32 {
    guard let (_, russian) = onlyWithRussian("0000040C", 0x040C, "French") else { return 1 }

    reset(); select(russian); type("2cole ")
    expect("french: é on the 2 key is fixed", "école ", language: 0x040C)
    hotkey()
    expect("french: its undo", "2сщду ", language: 0x0419)
    reset(); select(russian); type("frqn9qis ")
    expect("french: ç inside a word is fixed", "français ", language: 0x040C)
    reset("ab "); select(russian); type("d2j0"); hotkey()
    expect("french: hotkey, é and à, text before it kept", "ab déjà", language: 0x040C)
    hotkey()
    expect("french: its undo, text before it kept", "ab в2о0", language: 0x0419)
    reset("ab "); select(russian); type("2t2"); hotkey()
    expect("french: hotkey on a word with one letter", "ab été", language: 0x040C)
    reset(); select(russian); type("2vu ")
    expect("french: a number with its unit stays", "2мг ", language: 0x0419, settle: 800)
    reset(); select(russian); type("20 "); hotkey()
    expect("french: a number alone stays", "20 ", language: 0x0419, settle: 1200)
    reset(); select(russian); type("32vendre ")
    expect("french: a number before a word keeps its digits", "32vendre ", language: 0x040C)
    reset(); type("2cole ")
    expect("french: right word stays", "école ", language: 0x040C, settle: 800)
    reset(); type("ghbdtn ")
    expect("french: Russian word typed on French is fixed", "привет ", language: 0x0419)
    // A, Q, Z, W and M are on other keys than on a QWERTY layout.
    reset(); type("rjnjhsq ")
    expect("french: Russian й is the A key", "который ", language: 0x0419)
    reset(); select(russian); type("se;qine ")
    expect("french: A and M are on their AZERTY keys", "semaine ", language: 0x040C)
    reset(); select(russian); type("2tqge de;qin ")
    expect("french: a word typed while the first is being fixed", "étage demain ", language: 0x040C)
    reset("école", selectAll: true); hotkey()
    expect("french: selection converts", "2сщду", language: 0x0419)
    hotkey()
    expect("french: selection pressed again goes back", "école", language: 0x040C)

    // With English enabled, a number next to its word is a number.
    guard loadLayout("00000409") != nil else { say("SKIP  no en-US layout"); return 1 }
    pause(800)
    reset(); select(russian); type("2glise ")
    expect("french: with English too, é is still fixed", "église ", language: 0x040C)
    reset(); select(russian); type("200items ")
    expect("french: with English too, a number before its word stays", "200items ", language: 0x0409)
    reset(); select(russian); type("test2 ")
    expect("french: with English too, a word with a number is left alone", "еуые2 ", language: 0x0419, settle: 800)

    say(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return Int32(failures)
}

/// Letters typed with a dead key (´ then o), with Spanish and Russian as the only layouts
/// (argument `spanish`). Both put ´ / э on the ' key.
func runSpanish() -> Int32 {
    guard let (_, russian) = onlyWithRussian("0000040A", 0x040A, "Spanish") else { return 1 }

    reset(); select(russian); type("habitaci'on ")
    expect("spanish: accented word is fixed", "habitación ", cyrillic: false)
    hotkey()
    expect("spanish: its undo", "рфишефсшэщт ", cyrillic: true)

    reset("ab "); select(russian); type("canci'on"); hotkey()
    expect("spanish: hotkey, text before it kept", "ab canción", cyrillic: false)
    hotkey()
    expect("spanish: its undo, text before it kept", "ab сфтсшэщт", cyrillic: true)

    reset("ab "); type("habitaci'on"); hotkey()
    expect("spanish: ó typed with two keys is one character", "ab рфишефсшэщт", cyrillic: true)
    hotkey()
    expect("spanish: and its undo", "ab habitación", cyrillic: false)

    reset("ab "); type("coraz'o\u{8}'on"); hotkey()
    expect("spanish: Backspace takes ó whole", "ab сщкфяэщт", cyrillic: true)

    reset("ab "); type("ho'\u{8}la"); hotkey()
    expect("spanish: Backspace takes a waiting accent", "ab рщдф", cyrillic: true)

    reset("x "); type("a' "); hotkey()
    expect("spanish: nothing is erased over a released accent", "x a´", cyrillic: false, settle: 700)

    reset("ab "); type("rfyj'"); hotkey()
    expect("spanish: hotkey on a word ending in an accent key", "ab каноэ", cyrillic: true)

    reset("ab "); type("gthtdjp'"); hotkey(); hotkey()
    expect("spanish: its undo, text before it kept", "ab gthtdjp´", cyrillic: false)

    reset("ab "); type("ca''o"); hotkey()
    expect("spanish: nothing is erased after two accents", "ab ca´´o", settle: 700)

    reset(); type("gthtdjl ")
    expect("spanish: Russian word typed on Spanish is fixed", "перевод ", cyrillic: true)

    reset(); type("tambi'en ")
    expect("spanish: right word stays", "también ", cyrillic: false, settle: 800)

    reset(); select(russian); type("situaci'on est'a ")
    expect("spanish: an accent typed during a fix", "situación está ", cyrillic: false)

    reset("habitación", selectAll: true); hotkey()
    expect("spanish: selection converts", "рфишефсшэщт", cyrillic: true)
    hotkey()
    expect("spanish: selection pressed again goes back", "habitación", cyrillic: false)

    say(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return Int32(failures)
}

/// The hotkey with en-US and Thai Kedmanee as the only layouts (argument `thai`).
/// The other loaded layouts are unloaded, and Thai after the pass:
/// scripts/e2e-win.ps1 then puts the user's own list back.
func runThai() -> Int32 {
    pause(500)
    let before = layouts()
    guard let l = before.first(where: { lang($0) == 0x0409 }), let thai = loadLayout("0000041E") else {
        say("SKIP  need en-US and the Thai layout; have \(before.map { String(lang($0), radix: 16) })")
        return 1
    }
    latin = l
    requireFocus()
    cleanup = { select(latin); UnloadKeyboardLayout(thai) }
    before.filter { ![0x0409, 0x041E].contains(lang($0)) }.forEach { UnloadKeyboardLayout($0) }
    pause(800)
    let now = layouts().map(lang)
    guard Set(now) == [0x0409, 0x041E] else {
        say("SKIP  could not get en-US + Thai alone; have \(now.map { String($0, radix: 16) })")
        return 1
    }
    say("layouts \(now.map { String($0, radix: 16) })")
    let th = 0x041E

    reset(); type("9jv"); hotkey()
    expect("thai: typed 9jv becomes its Thai word", "ต่อ", language: th)
    hotkey()
    expect("thai: undo erases the mark as its own key", "9jv", cyrillic: false)

    // RichEdit checks Thai sequences: a mark with no consonant under it never lands,
    // so the field holds fewer characters than the keys pressed ("สสน" of "้ำสสน").
    reset("ab"); select(thai); type("hello"); hotkey()
    expect("thai: a typed word with a mark is left alone, nothing erased", "abสสน", settle: 1200)

    reset(); select(thai); type("9j"); key(scanBackspace, down: true); key(scanBackspace, down: false); type("v"); hotkey()
    expect("thai: Backspace takes the mark alone", "9v", cyrillic: false)

    reset(); select(thai); type("1")
    key(scanRShift, down: true); key(scanEquals, down: true); key(scanEquals, down: false); key(scanRShift, down: false)
    type("2"); hotkey()
    expect("thai: a Thai digit stays in the word", "1+2", cyrillic: false)

    reset("ต่อ", selectAll: true); select(thai); hotkey()
    expect("thai: selection converts", "9jv", cyrillic: false)
    hotkey()
    expect("thai: selection pressed again goes back", "ต่อ", language: th)

    // Thai keys (Kedmanee): w ไ, f ด, h ้, m ท, u ี, j ่, d ก, o น, g เ, 9 ต, v อ.
    // Text before the word shows a Backspace too many; a mark left behind, one too few.
    reset("ab "); type("wfh"); hotkey()
    expect("thai: word ending in a mark, text before it kept", "ab ได้", language: th)
    hotkey()
    expect("thai: its undo erases the end mark alone", "ab wfh", cyrillic: false)

    reset("ab "); type("muj"); hotkey()
    expect("thai: two marks in a row", "ab ที่", language: th)
    hotkey()
    expect("thai: their undo erases each mark", "ab muj", cyrillic: false)

    reset("ab "); select(thai); type("9j\u{8}v"); hotkey()
    expect("thai: Backspace on a mark, then the hotkey", "ab 9v", cyrillic: false)
    hotkey()
    expect("thai: and its undo", "ab ตอ", language: th)

    reset("ab "); select(thai); type("dog"); hotkey()
    expect("thai: a word with no mark typed on Thai", "ab dog", cyrillic: false)
    hotkey()
    expect("thai: its undo", "ab กนเ", language: th)

    reset("ab "); type("9jv "); hotkey()
    expect("thai: word and space after it", "ab ต่อ ", language: th)
    hotkey()
    expect("thai: undo keeps the space", "ab 9jv ", cyrillic: false)

    reset("9jv", selectAll: true); hotkey()
    expect("thai: Latin selection converts", "ต่อ", language: th)
    hotkey()
    expect("thai: Latin selection pressed again goes back", "9jv", cyrillic: false)

    // The typed word the hotkey refuses (a mark the field may have dropped) still
    // converts as a selection: there the field's own text is read.
    reset(); select(thai); type("hello"); hotkey()
    expect("thai: typed mark-first word left alone", "สสน", settle: 1200)
    _ = SendMessageW(edit, UINT(EM_SETSEL), 0, -1); hotkey()
    expect("thai: the same word converts as a selection", "llo", cyrillic: false)

    reset(); type("hello ")
    expect("thai: no auto-fix without a Thai model", "hello ", cyrillic: false, settle: 800)

    say(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return Int32(failures)
}

func runScenarios() -> Int32 {
    if CommandLine.arguments.contains("thai") { return runThai() }
    if CommandLine.arguments.contains("spanish") { return runSpanish() }
    if CommandLine.arguments.contains("french") { return runFrench() }
    pause(500)
    let all = layouts()
    guard let l = all.first(where: { lang($0) == 0x0409 }),
          all.contains(where: { [0x0419, 0x0422].contains(lang($0)) }) else {
        say("SKIP  need en-US and a Russian or Ukrainian layout; have \(all.map { String(lang($0), radix: 16) })")
        return 1
    }
    latin = l
    let hasRu = all.contains { lang($0) == 0x0419 }
    let spell = CommandLine.arguments.contains("spell")   // the app runs with the spell-check option on
    say("layouts \(all.map { String(lang($0), radix: 16) })" + (spell ? ", spell check on" : ""))
    // (typed on Latin keys, what it reads as in the Cyrillic layout)
    let hello = hasRu ? ("ghbdtn", "привет") : ("ghbdsn", "привіт")
    let word = ("ckjdj", "слово")   // its undo below learns it as kept: later scenarios use `book`
    let book = ("rybuf", "книга")
    // Fresh words for scenarios after those: retyping a just-fixed word after a click
    // reads as reverting the fix (learning by revert, by design) and is then kept.
    let world = hasRu ? ("cdtn", "свет") : ("cdsn", "світ")
    let milk = ("vjkjrj", "молоко")

    reset(); type(hello.0 + " ")
    expect("auto: wrong-layout word is fixed", hello.1 + " ", cyrillic: true)

    reset(); type("hello ")
    expect("auto: right-layout word stays", "hello ", cyrillic: false, settle: 800)

    reset(hello.0, selectAll: true); hotkey()
    expect("hotkey: selection is converted", hello.1, cyrillic: true)

    if hasRu, all.contains(where: { lang($0) == 0x0422 }) {
        // Three layouts: each press takes the next reading, and the press after the last undoes.
        reset("ghbdsn", selectAll: true); hotkey()
        expect("hotkey: best reading first", "привіт", language: 0x0422)
        hotkey()
        expect("hotkey again: next reading", "привыт", language: 0x0419)
        hotkey()
        expect("hotkey third time: conversion is undone", "ghbdsn", cyrillic: false)
    }

    reset(); type(word.0 + " "); expect("auto: fix before the undo", word.1 + " ")
    hotkey()
    expect("hotkey after auto-fix: fix is undone", word.0 + " ", cyrillic: false)

    reset(); type(hello.0 + " ")
    expect("auto: fix before typing on", hello.1 + " ")
    type("rfr"); hotkey()   // "как", typed after the fix: the hotkey converts it, not undo
    expect("hotkey after typing: new word converts", hello.1 + " rfr", cyrillic: false)

    // Another program types mid-word (an unmarked injected key): the app's buffer no
    // longer matches the screen, so the word is left alone instead of misfixed.
    reset(); type(String(hello.0.prefix(3)))
    if let sc = scans[Array(hello.0)[3]] { key(sc, down: true, extra: 0); key(sc, down: false, extra: 0) }
    type(String(hello.0.dropFirst(4)) + " ")
    expect("auto: a key from another program resets the word", hello.0 + " ", settle: 800)

    // Keys typed while a fix runs are held, then replayed in the layout the fix left.
    reset(); type(hello.0 + " rfr ")
    expect("auto: keys typed during a fix land in the new layout", hello.1 + " как ")

    reset(); type("d\t" + book.0 + " ")   // a Tab may move focus: no fix reaches back across it
    expect("auto: short word before a Tab is left alone", "d\t" + book.1 + " ")

    // From here every wrong-layout word is new: none follows its own fix (learning by revert).
    reset(); type("ljhjuff\u{8} ")
    expect("auto: Backspace inside the word before the fix", "дорога ", cyrillic: true)

    reset(); type("ujhjll\u{8}"); hotkey()
    expect("hotkey: Backspace inside the typed word", "город", cyrillic: true)

    reset(); type("Vfibyf ")
    expect("auto: capitalised word is fixed", "Машина ", cyrillic: true)

    reset(); type("UJHJL ")
    expect("auto: word in capitals stays", "UJHJL ", cyrillic: false, settle: 800)

    reset(); type("hf,jnf ")   // "," is б on the Cyrillic layout: word material
    expect("auto: punctuation key inside the word", "работа ", cyrillic: true)

    reset(); type("ltkfq! ")   // "!" is not a letter there: it trails the word
    expect("auto: punctuation after the word", "делай! ", cyrillic: true)

    reset(); type("d ljhjut ")
    expect("auto: short word rides with the next one", "в дороге ", cyrillic: true)

    reset(); type("pbvf b ktnj ")
    expect("auto: phrase", "зима и лето ", cyrillic: true)

    // Text before the typed word shows a Backspace too many.
    reset("abc def "); type("vjht"); hotkey()
    expect("hotkey on a word after text: the text stays", "abc def море", cyrillic: true)
    hotkey()
    expect("hotkey again: undo, the text stays", "abc def vjht", cyrillic: false)

    reset(); type("cjkywt"); hotkey()
    expect("hotkey: typed word converts", "солнце", cyrillic: true)
    click(); hotkey()
    expect("hotkey after a click: no undo", "солнце", settle: 800)

    // Learning by revert: a fix erased and its word retyped on Latin is kept, then and after.
    reset(); type("cnjk ")
    expect("auto: fix before the revert", "стол ", cyrillic: true)
    type(String(repeating: "\u{8}", count: 5))
    select(latin); type("cnjk ")
    expect("learning: the word retyped after the fix is kept", "cnjk ", cyrillic: false, settle: 800)
    reset(); type("cnjk ")
    expect("learning: and stays kept", "cnjk ", cyrillic: false, settle: 800)

    // A password field: the app asks UI Automation off its hook thread and keeps the
    // word out of auto-correct while the answer is on its way and after.
    reset(); click(password); setField("", selectAll: false, in: password); select(latin)
    type(hello.0 + " ")
    pause(400)   // the second word comes after the answer, not while it is pending
    type(hello.0 + " ")
    expect("auto: nothing in a password field", hello.0 + " " + hello.0 + " ", settle: 800, in: password)

    // The hotkey in a password field: nothing there is converted.
    reset(); click(password); setField(hello.0, selectAll: true, in: password); select(latin)
    hotkey()
    expect("hotkey: a selection in a password field stays", hello.0, cyrillic: false, settle: 1200, in: password)
    reset(); click(password); setField("", selectAll: false, in: password); select(latin)
    type(hello.0); hotkey()
    expect("hotkey: a word typed in a password field stays", hello.0, cyrillic: false, settle: 1200, in: password)

    // The auto-correct on/off hotkey is a tap of Right Ctrl (set by the runner): a tap
    // turns auto-correct off; a tap with a click in the middle is no tap.
    func tapRightCtrl(clickInside: Bool = false) {
        key(scanCtrl, down: true, extended: true)
        if clickInside { click() }
        key(scanCtrl, down: false, extended: true)
        pause(300)
    }
    reset(); tapRightCtrl(clickInside: true); type(world.0 + " ")
    expect("modifier tap: a click inside it is no tap", world.1 + " ", cyrillic: true)
    reset(); tapRightCtrl(); type(milk.0 + " ")
    expect("modifier tap: Right Ctrl turns auto-correct off", milk.0 + " ", settle: 800)
    reset(); tapRightCtrl(); type(milk.0 + " ")
    expect("modifier tap: and on again", milk.1 + " ", cyrillic: true)

    if spell {
        // "рука" (Russian and Ukrainian) on the Latin layout is short of the trigrams'
        // margin: the dictionary alone converts it.
        reset(); type("herf ")
        expect("spell: a word only the dictionary knows is converted", "рука ", cyrillic: true)
    }

    reset(); type(hello.0 + "\r")
    expect("enter: word above the new line is fixed", hello.1 + "\n", cyrillic: true)

    // Shift still held when the fix starts: it must neither capitalize the fix nor get lost
    // on the Return typed again (a plain one sends the message in a chat).
    reset(); type(world.0); key(scanRShift, down: true); type(" "); pause(400); key(scanRShift, down: false)
    expect("auto: Shift held over the fix", world.1 + " ", cyrillic: true)

    // The next word's capital, typed while the fix waits for that Shift.
    reset(); type("pbvf H"); type("b")
    expect("auto: a capital typed right after the word", "зима Ри", cyrillic: true)

    // Held for good: the word stays, the space is not lost.
    reset(); type(world.0); key(scanRShift, down: true); type(" "); pause(2600); key(scanRShift, down: false)
    expect("auto: Shift never released, word left alone", world.0 + " ", cyrillic: false)

    // The caret leaves while the fix waits: nothing is erased where it went.
    reset("ab "); type("ljhjuf"); key(scanRShift, down: true); type(" "); pause(100)
    key(scanHome, down: true, extended: true); key(scanHome, down: false, extended: true)
    pause(200); key(scanRShift, down: false)
    expect("auto: caret moved before the fix, text stays", "ab ljhjuf", cyrillic: false, settle: 800)

    reset(); returns = []
    type(milk.0); key(scanRShift, down: true); type("\r"); pause(600); key(scanRShift, down: false)
    expect("enter: Shift+Enter, word above is fixed", milk.1 + "\n", cyrillic: true)
    expectReturns("enter: Shift+Enter stays Shift+Enter", 2, shift: true)
    returns = []; hotkey()
    expect("enter: undo of the Shift+Enter fix", milk.0 + "\n", cyrillic: false)
    expectReturns("enter: undo keeps Shift+Enter", 1, shift: true)

    // Typed while the Enter fix waits for the field: a letter, then a shortcut, in that order.
    reset(); type("pbvf\rd"); key(scanCtrl, down: true); key(scans["a"]!, down: true); key(scans["a"]!, down: false)
    key(scanCtrl, down: false)
    expect("enter: Ctrl+A during the fix is no letter", "зима\nв", cyrillic: true, settle: 800)
    reset(); type("vbh\r"); key(scanCtrl, down: true); key(scans["a"]!, down: true); key(scans["a"]!, down: false)
    key(scanCtrl, down: false); type("\u{8}")
    expect("enter: Ctrl+A, Backspace during the fix clears the field", "", cyrillic: true, settle: 800)

    recorderScenarios()   // last: it changes the hotkey

    say(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return Int32(failures)
}

// MARK: - window

let wndProc: WNDPROC = { hwnd, msg, wParam, lParam in
    switch Int32(msg) {
    case WM_SIZE:
        var r = RECT()
        GetClientRect(hwnd, &r)
        MoveWindow(edit, 0, 0, r.right, r.bottom - 34, true)
        MoveWindow(password, 0, r.bottom - 30, r.right, 30, true)
        return 0
    case WM_SETFOCUS:
        SetFocus(edit)
        return 0
    case WM_DESTROY:
        PostQuitMessage(0)
        return 0
    default:
        return DefWindowProcW(hwnd, msg, wParam, lParam)
    }
}

uiThread = GetCurrentThreadId()
let className = Array("reLayoutE2E".utf16) + [0]
var wc = WNDCLASSW()
wc.lpfnWndProc = wndProc
wc.hInstance = GetModuleHandleW(nil)
wc.hbrBackground = HBRUSH(bitPattern: UInt(COLOR_WINDOW + 1))
className.withUnsafeBufferPointer { wc.lpszClassName = $0.baseAddress; RegisterClassW(&wc) }
mainWindow = className.withUnsafeBufferPointer { cls in
    "reLayout e2e - hands off the keyboard".withCString(encodedAs: UTF16.self) { title in
        CreateWindowExW(DWORD(WS_EX_TOPMOST), cls.baseAddress, title, DWORD(WS_OVERLAPPEDWINDOW) | DWORD(WS_VISIBLE),
                        200, 200, 560, 240, nil, nil, wc.hInstance, nil)
    }
}
LoadLibraryW(Array("Msftedit.dll".utf16) + [0])
edit = "RICHEDIT50W".withCString(encodedAs: UTF16.self) { cls in
    CreateWindowExW(0, cls, nil, DWORD(WS_CHILD) | DWORD(WS_VISIBLE) | DWORD(WS_VSCROLL) | DWORD(ES_MULTILINE) | DWORD(ES_AUTOVSCROLL),
                    0, 0, 540, 160, mainWindow, nil, wc.hInstance, nil)
}
password = "EDIT".withCString(encodedAs: UTF16.self) { cls in
    CreateWindowExW(DWORD(WS_EX_CLIENTEDGE), cls, nil, DWORD(WS_CHILD) | DWORD(WS_VISIBLE) | DWORD(ES_PASSWORD) | DWORD(ES_AUTOHSCROLL),
                    0, 170, 540, 30, mainWindow, nil, wc.hInstance, nil)
}
SendMessageW(edit, UINT(WM_SETFONT), WPARAM(UInt(bitPattern: Int(bitPattern: UnsafeRawPointer(GetStockObject(DEFAULT_GUI_FONT))))), 1)
ShowWindow(mainWindow, SW_SHOW)
SetForegroundWindow(mainWindow)
SetFocus(edit)

var worker: HANDLE? = CreateThread(nil, 0, { _ in
    let code = runScenarios()
    cleanup()
    ExitProcess(UINT(bitPattern: code))
    return 0
}, nil, 0, nil)
_ = worker

var msg = MSG()
while GetMessageW(&msg, nil, 0, 0) {
    if msg.message == UINT(WM_KEYDOWN), msg.wParam == WPARAM(VK_RETURN) {
        returns.append(GetKeyState(VK_SHIFT) < 0)
        if returns.last == true {   // a new line, as in a chat; RichEdit's own is a vertical tab
            "\r".withCString(encodedAs: UTF16.self) { _ = SendMessageW(edit, UINT(EM_REPLACESEL), 1, LPARAM(Int(bitPattern: $0))) }
            continue
        }
    }
    TranslateMessage(&msg)
    DispatchMessageW(&msg)
}
