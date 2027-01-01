// End-to-end harness: opens a plain text window, types into it with synthetic
// physical key events, and checks what the running dev app made of the text.
// Driven by scripts/e2e.sh, which isolates the app's preferences around the run.
import AppKit
import Carbon

// US/ABC physical key codes; the app reads the key code, not the event's string.
let keyCodes: [Character: CGKeyCode] = [
    "a": 0, "s": 1, "d": 2, "f": 3, "h": 4, "g": 5, "z": 6, "x": 7, "c": 8, "v": 9, "b": 11,
    "q": 12, "w": 13, "e": 14, "r": 15, "y": 16, "t": 17, "o": 31, "u": 32, "[": 33, "i": 34,
    "p": 35, "l": 37, "j": 38, "'": 39, "k": 40, ";": 41, ",": 43, "n": 45, "m": 46, ".": 47,
    " ": 49, "\r": 36, "\t": 48, "1": 18, "2": 19, "3": 20, "9": 25, "0": 29, "\u{8}": 51,
]
/// Typed with Shift: the key it is on.
let shifted: [Character: Character] = ["!": "1"]
let kDelete: CGKeyCode = 51, kEquals: CGKeyCode = 24
let kShift: CGKeyCode = 56, kRightControl: CGKeyCode = 62
let leftShiftDeviceBit = CGEventFlags(rawValue: 0x02)   // NX_DEVICELSHIFTKEYMASK
let rightControlDeviceBit = CGEventFlags(rawValue: 0x2000)   // NX_DEVICERCTLKEYMASK

/// Reports the secure-field subrole without turning on the system's secure input:
/// the keys still reach the app, so only its own field check keeps the word.
final class MarkedSecureView: NSTextView {
    override func accessibilitySubrole() -> NSAccessibility.Subrole? { .secureTextField }
}

final class Harness: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    var text: NSTextView!
    var secure: NSSecureTextField!
    var marked: MarkedSecureView!
    var returns: [Bool] = []   // every Return the window got: was Shift down

    func applicationDidFinishLaunching(_ n: Notification) {
        let scroll = NSTextView.scrollableTextView()
        text = (scroll.documentView as! NSTextView)
        text.enabledTextCheckingTypes = 0   // no autocorrect or capitalisation in the way
        text.isAutomaticQuoteSubstitutionEnabled = false
        text.isAutomaticDashSubstitutionEnabled = false
        text.isAutomaticTextReplacementEnabled = false
        text.isAutomaticSpellingCorrectionEnabled = false
        text.isContinuousSpellCheckingEnabled = false
        text.font = .systemFont(ofSize: 18)
        window = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 520, height: 236),
                          styleMask: [.titled], backing: .buffered, defer: false)
        window.title = "reLayout e2e — hands off the keyboard"
        let content = NSView(frame: NSRect(x: 0, y: 0, width: 520, height: 236))
        scroll.frame = NSRect(x: 0, y: 76, width: 520, height: 160)
        secure = NSSecureTextField(frame: NSRect(x: 4, y: 42, width: 512, height: 28))
        marked = MarkedSecureView(frame: NSRect(x: 4, y: 6, width: 512, height: 28))
        marked.enabledTextCheckingTypes = 0
        marked.isAutomaticQuoteSubstitutionEnabled = false
        marked.isAutomaticTextReplacementEnabled = false
        marked.isAutomaticSpellingCorrectionEnabled = false
        marked.isContinuousSpellCheckingEnabled = false
        content.addSubview(scroll); content.addSubview(secure); content.addSubview(marked)
        window.contentView = content
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(text)
        NSApp.activate(ignoringOtherApps: true)
        NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 36 { self.returns.append(e.modifierFlags.contains(.shift)) }
            return e
        }
        Thread { exit(Int32(min(runScenarios(self), 125))) }.start()
    }
}

// MARK: - driver (background thread; UI and TIS calls hop to main)

let source = CGEventSource(stateID: .hidSystemState)

func onMain<T>(_ body: () -> T, line: Int = #line) -> T {
    let t0 = DispatchTime.now().uptimeNanoseconds
    var t1 = t0
    let r = DispatchQueue.main.sync { () -> T in t1 = DispatchTime.now().uptimeNanoseconds; return body() }
    let t2 = DispatchTime.now().uptimeNanoseconds
    if t2 - t0 > 300_000_000 { print("SLOW  main thread, line \(line): wait \((t1 - t0) / 1_000_000) ms, run \((t2 - t1) / 1_000_000) ms") }
    return r
}
func pause(_ ms: Int) { usleep(useconds_t(ms * 1000)) }
func fieldText(_ v: NSView) -> String {
    if let t = v as? NSTextView { return t.string }
    let f = v as! NSTextField
    return f.currentEditor()?.string ?? f.stringValue
}

func key(_ code: CGKeyCode, flags: CGEventFlags = []) {
    for down in [true, false] {
        let e = CGEvent(keyboardEventSource: source, virtualKey: code, keyDown: down)!
        e.flags = flags
        e.post(tap: .cghidEventTap)
        pause(down ? 8 : 30)
    }
}

func type(_ s: String) {
    for c in s {
        let base = shifted[c] ?? Character(c.lowercased())
        guard let code = keyCodes[base] else { fatalError("no key code for \(c)") }
        key(code, flags: c.isUppercase || shifted[c] != nil ? .maskShift : [])
    }
}

/// The default retype hotkey: two clean taps of left Shift.
func hotkey() {
    for _ in 0..<2 {
        for flags in [CGEventFlags.maskShift.union(leftShiftDeviceBit), []] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: kShift, keyDown: !flags.isEmpty)!
            e.type = .flagsChanged
            e.flags = flags
            e.post(tap: .cghidEventTap)
            pause(60)
        }
    }
}

/// - Parameter field: nil for the main text view.
func click(_ h: Harness, _ field: NSView? = nil) {
    let p: CGPoint = onMain {
        let v: NSView = field ?? h.text
        let r = h.window.convertToScreen(v.convert(v.bounds, to: nil))
        let top = NSScreen.screens[0].frame.maxY   // CG coordinates run top-down from the primary screen
        return CGPoint(x: r.midX, y: top - r.maxY + min(20, r.height / 2))
    }
    for t in [CGEventType.leftMouseDown, .leftMouseUp] {
        let e = CGEvent(mouseEventSource: source, mouseType: t, mouseCursorPosition: p, mouseButton: .left)!
        e.flags = []   // a click while Control is held would open the context menu
        e.post(tap: .cghidEventTap)
        pause(40)
    }
}

/// - Parameter installed: every installed layout, not only the enabled ones.
func enabledLayouts(installed: Bool = false) -> [(id: String, source: TISInputSource)] {
    let filter = [kTISPropertyInputSourceType: kTISTypeKeyboardLayout] as CFDictionary
    let list = TISCreateInputSourceList(filter, installed).takeRetainedValue() as! [TISInputSource]
    return list.compactMap { s in
        guard let p = TISGetInputSourceProperty(s, kTISPropertyInputSourceID) else { return nil }
        return (Unmanaged<CFString>.fromOpaque(p).takeUnretainedValue() as String, s)
    }
}

func currentLayoutID() -> String {
    onMain {
        let s = TISCopyCurrentKeyboardInputSource().takeRetainedValue()
        return Unmanaged<CFString>.fromOpaque(TISGetInputSourceProperty(s, kTISPropertyInputSourceID))
            .takeUnretainedValue() as String
    }
}

// MARK: - scenarios

var latin = "", cyrillic = ""
var failures = 0
/// Run before an abort exits: `exit` skips `defer`.
var cleanup: () -> Void = {}

func select(_ id: String) {
    onMain { _ = enabledLayouts().first { $0.id == id }.map { TISSelectInputSource($0.source) } }
    pause(150)
}

/// Stops the run rather than type into whatever app has focus instead.
func requireFocus(_ h: Harness) {
    for _ in 0..<100 {
        if onMain({ NSApp.isActive && h.window.isKeyWindow }) { return }
        onMain { NSApp.activate(ignoringOtherApps: true); h.window.makeKeyAndOrderFront(nil) }
        pause(50)
    }
    print("ABORT the test window lost focus; nothing more is typed")
    cleanup()
    exit(3)
}

/// Titles in the app's menu-bar menu, read through accessibility.
func appMenuTitles() -> [String] {
    func attr(_ e: AXUIElement, _ name: String) -> CFTypeRef? {
        var v: CFTypeRef?
        return AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success ? v : nil
    }
    func children(_ e: AXUIElement) -> [AXUIElement] { attr(e, kAXChildrenAttribute) as? [AXUIElement] ?? [] }
    guard let app = NSWorkspace.shared.runningApplications.first(where: { $0.executableURL?.lastPathComponent == "ReLayout" }),
          let bar = attr(AXUIElementCreateApplication(app.processIdentifier), "AXExtrasMenuBar") else { return [] }
    // macOS 12 lists a menu's items only while it is open: the icon's tooltip says the same.
    let icons = children(bar as! AXUIElement)
    return (icons.flatMap(children).flatMap(children).compactMap { attr($0, kAXTitleAttribute) as? String }
            + icons.compactMap { attr($0, kAXHelpAttribute) as? String } + icons.map { _ in "icon" })
        .filter { !$0.isEmpty }
}

func expectMenu(_ name: String, hint: Bool) {
    var titles: [String] = []
    for _ in 0..<100 {
        titles = appMenuTitles()
        if !titles.isEmpty, titles.contains(where: { $0.contains("Secure Input") }) == hint { print("PASS  \(name)"); return }
        pause(50)
    }
    failures += 1
    print("FAIL  \(name)\n      menu: \(titles)")
}

/// Fresh field: a click ends the app's word buffer and undo window, then the text
/// is set (optionally selected) and the Latin layout made current.
func reset(_ h: Harness, _ s: String = "", selectAll: Bool = false) {
    requireFocus(h)
    click(h)
    onMain {
        h.text.string = s
        let n = s.utf16.count
        h.text.setSelectedRange(selectAll ? NSRange(location: 0, length: n) : NSRange(location: n, length: 0))
    }
    select(latin)
}

/// Waits until the field reads `want` (up to `timeout`), or for `settle` ms when
/// the point is that nothing changes.
func expect(_ h: Harness, _ name: String, _ want: String, layout: String? = nil,
            offLatin: Bool = false, timeout: Int = 2500, settle: Int = 0,
            in field: NSView? = nil) {
    if settle > 0 { pause(settle) }
    var got = ""
    for _ in 0..<(timeout / 50) {
        got = onMain { fieldText(field ?? h.text) }
        if got == want { break }
        pause(50)
    }
    pause(150)   // let the layout switch land
    let lay = currentLayoutID()
    if got == want, layout.map({ $0 == lay }) ?? true, !offLatin || lay != latin {
        print("PASS  \(name)")
    } else {
        failures += 1
        print("FAIL  \(name)\n      want \(want.debugDescription)\(layout.map { " on \($0)" } ?? "")\(offLatin ? " off \(latin)" : "")"
              + "\n      got  \(got.debugDescription) on \(lay)")
    }
}

func expectReturns(_ h: Harness, _ name: String, _ count: Int, shift: Bool) {
    let got = onMain { h.returns }
    if got == Array(repeating: shift, count: count) { return print("PASS  \(name)") }
    failures += 1
    print("FAIL  \(name)\n      want \(count) with Shift \(shift)\n      got  \(got)")
}

/// Types `text` and a space, then waits until the field has not changed for `quiet`
/// ms. Returns the ms from the space's key-down to the field's last change (0 when
/// it was done before) and whether the field ended up other than the keys typed.
/// After a fix switches the layout the rest of a phrase types right, so for a phrase
/// this is the tail of the work: the first word's fix and the keys held meanwhile.
func timedFix(_ h: Harness, _ text: String, quiet: Int = 400, limit: Int = 3000) -> (ms: Int, changed: Bool) {
    reset(h); type(text)
    let start = DispatchTime.now().uptimeNanoseconds
    type(" ")
    var last = onMain { h.text.string }, changed = start
    while true {
        pause(2)
        let now = DispatchTime.now().uptimeNanoseconds
        let cur = onMain { h.text.string }
        if cur != last { last = cur; changed = now }
        if Int((now - changed) / 1_000_000) >= quiet || Int((now - start) / 1_000_000) >= limit { break }
    }
    return (Int((changed - start) / 1_000_000), last != text + " ")
}

// Russian words, each typed once: a word fixed and typed again after the field is
// reset reads as reverting the fix and is learned as kept, which a timing must avoid.
let perfWords = """
    привет книга слово дорога работа город время человек жизнь рука место вопрос ответ страна сейчас
    может хорошо всегда сегодня завтра вечер утро письмо машина деньги погода музыка история неделя правда
    солнце дерево окно стол улица море небо голос школа друг семья ночь дождь ветер поле
    мама папа брат сестра собака кошка лето зима осень весна река гора лес цветок птица
    """.split(whereSeparator: \.isWhitespace).map(String.init)
let ruKeys: [Character: Character] = [
    "й": "q", "ц": "w", "у": "e", "к": "r", "е": "t", "н": "y", "г": "u", "ш": "i", "щ": "o", "з": "p", "х": "[",
    "ф": "a", "ы": "s", "в": "d", "а": "f", "п": "g", "р": "h", "о": "j", "л": "k", "д": "l", "ж": ";", "э": "'",
    "я": "z", "ч": "x", "с": "c", "м": "v", "и": "b", "т": "n", "ь": "m", "б": ",", "ю": ".",
]
/// A Russian word as typed on the Latin keys.
func onLatinKeys(_ word: String) -> String { String(word.map { ruKeys[$0] ?? $0 }) }

/// RELAYOUT_E2E_PERF=n: times auto-correct instead of checking it — up to n
/// wrong-layout words and n three-word phrases (Russian, each word once), each from
/// the last space's key-down to a still field.
func runPerf(_ h: Harness, _ n: Int) -> Int {
    func run(_ name: String, _ texts: [String]) {
        let runs = texts.map { timedFix(h, $0) }
        let s = runs.filter(\.changed).map(\.ms).sorted()
        guard !s.isEmpty else { print("PERF  \(name): nothing fixed in \(texts.count)"); return }
        print("PERF  \(name): fixed \(s.count)/\(texts.count) median=\(s[s.count / 2]) p90=\(s[s.count * 9 / 10]) max=\(s.last!) ms")
    }
    let words = perfWords.map(onLatinKeys)
    let count = min(n, words.count / 4)
    run("word fix", Array(words.prefix(count)))
    run("phrase fix", (0..<count).map { i in words[count + 3 * i ..< count + 3 * i + 3].joined(separator: " ") })
    return 0
}

/// Leaves two layouts enabled until `cleanup`, which puts the ones in `ids` back.
func enableOnly(_ a: String, _ b: String, insteadOf ids: [String]) -> Bool {
    let back = latin, keep = [a, b]
    func enable(_ id: String, _ on: Bool) {
        onMain {
            _ = enabledLayouts(installed: true).first { $0.id == id }
                .map { on ? TISEnableInputSource($0.source) : TISDisableInputSource($0.source) }
        }
    }
    keep.forEach { enable($0, true) }
    select(a)
    ids.filter { !keep.contains($0) }.forEach { enable($0, false) }
    cleanup = {
        ids.forEach { enable($0, true) }
        select(back)
        keep.filter { !ids.contains($0) }.forEach { enable($0, false) }
    }
    pause(800)   // the app re-reads its layouts on the system's notification
    let now = onMain { enabledLayouts().map(\.id) }
    guard Set(now) == Set(keep) else { print("SKIP  could not get \(a) + \(b) alone; have \(now)"); return false }
    print("using \(a) + \(b)")
    return true
}

/// Letters typed with a dead key (´ then o), with Spanish and Russian as the only
/// layouts (RELAYOUT_E2E_SPANISH). Both put ´ / э on the ' key.
func runSpanish(_ h: Harness, _ ids: [String]) -> Int {
    let es = "com.apple.keylayout.Spanish-ISO", ru = "com.apple.keylayout.Russian"
    defer { cleanup() }
    guard enableOnly(es, ru, insteadOf: ids) else { return 1 }
    latin = es

    reset(h); select(ru); type("habitaci'on ")
    expect(h, "spanish: accented word is fixed", "habitación ", layout: es)
    hotkey()
    expect(h, "spanish: its undo", "рфишефсшэщт ", layout: ru)

    reset(h, "ab "); select(ru); type("canci'on"); hotkey()
    expect(h, "spanish: hotkey, text before it kept", "ab canción", layout: es)
    hotkey()
    expect(h, "spanish: its undo, text before it kept", "ab сфтсшэщт", layout: ru)

    reset(h, "ab "); type("habitaci'on"); hotkey()
    expect(h, "spanish: ó typed with two keys is one character", "ab рфишефсшэщт", layout: ru)
    hotkey()
    expect(h, "spanish: and its undo", "ab habitación", layout: es)

    reset(h, "ab "); type("coraz'o\u{8}'on"); hotkey()
    expect(h, "spanish: Backspace takes ó whole", "ab сщкфяэщт", layout: ru)

    reset(h, "ab "); type("ho'\u{8}la"); hotkey()
    expect(h, "spanish: Backspace takes a waiting accent", "ab рщдф", layout: ru)

    reset(h, "x "); type("a' "); hotkey()
    expect(h, "spanish: nothing is erased over a released accent", "x a´", layout: es, settle: 700)

    reset(h, "ab "); type("rfyj'"); hotkey()
    expect(h, "spanish: hotkey on a word ending in an accent key", "ab каноэ", layout: ru)

    reset(h, "ab "); type("gthtdjp'"); hotkey()
    expect(h, "spanish: longer word ending in an accent key", "ab перевозэ", layout: ru)
    hotkey()
    expect(h, "spanish: its undo, text before it kept", "ab gthtdjp´", layout: es)

    reset(h, "ab "); type("ca''o"); hotkey()
    expect(h, "spanish: nothing is erased after two accents", "ab ca´ó", settle: 700)

    reset(h); type("gthtdjl ")
    expect(h, "spanish: Russian word typed on Spanish is fixed", "перевод ", layout: ru)

    reset(h); type("tambi'en ")
    expect(h, "spanish: right word stays", "también ", layout: es, settle: 700)

    reset(h); select(ru); type("situaci'on est'a ")
    expect(h, "spanish: an accent typed during a fix", "situación está ", layout: es)

    reset(h, "habitación", selectAll: true); hotkey()
    expect(h, "spanish: selection converts", "рфишефсшэщт", layout: ru)
    hotkey()
    expect(h, "spanish: selection pressed again goes back", "habitación", layout: es)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

/// French letters on the digit row (é è ç à are 2 7 9 0), with French and Russian as the
/// only layouts, then with ABC too (RELAYOUT_E2E_FRENCH).
func runFrench(_ h: Harness, _ ids: [String]) -> Int {
    let fr = "com.apple.keylayout.French", ru = "com.apple.keylayout.Russian", abc = latin
    defer { cleanup() }
    guard enableOnly(fr, ru, insteadOf: ids) else { return 1 }
    latin = fr

    reset(h); select(ru); type("2cole ")
    expect(h, "french: é on the 2 key is fixed", "école ", layout: fr)
    hotkey()
    expect(h, "french: its undo", "2сщду ", layout: ru)
    reset(h); select(ru); type("frqn9qis ")
    expect(h, "french: ç inside a word is fixed", "français ", layout: fr)
    reset(h, "ab "); select(ru); type("d2j0"); hotkey()
    expect(h, "french: hotkey, é and à, text before it kept", "ab déjà", layout: fr)
    hotkey()
    expect(h, "french: its undo, text before it kept", "ab в2о0", layout: ru)
    reset(h, "ab "); select(ru); type("2t2"); hotkey()
    expect(h, "french: hotkey on a word with one letter", "ab été", layout: fr)
    reset(h); select(ru); type("2vu ")
    expect(h, "french: a number with its unit stays", "2мг ", layout: ru, settle: 800)
    reset(h); select(ru); type("20 "); hotkey()
    expect(h, "french: a number alone stays", "20 ", layout: ru, settle: 1200)
    reset(h); select(ru); type("32vendre ")
    expect(h, "french: a number before a word keeps its digits", "32vendre ", layout: fr)
    reset(h); type("2cole ")
    expect(h, "french: right word stays", "école ", layout: fr, settle: 800)
    reset(h); type("ghbdtn ")
    expect(h, "french: Russian word typed on French is fixed", "привет ", layout: ru)
    // A, Q, Z, W and M are on other keys than on a QWERTY layout.
    reset(h); type("rjnjhsq ")
    expect(h, "french: Russian й is the A key", "который ", layout: ru)
    reset(h); select(ru); type("se;qine ")
    expect(h, "french: A and M are on their AZERTY keys", "semaine ", layout: fr)
    reset(h); select(ru); type("2tqge de;qin ")
    expect(h, "french: a word typed while the first is being fixed", "étage demain ", layout: fr)
    reset(h, "école", selectAll: true); hotkey()
    expect(h, "french: selection converts", "2сщду", layout: ru)
    hotkey()
    expect(h, "french: selection pressed again goes back", "école", layout: fr)

    // With English enabled, a number next to its word is a number.
    onMain { _ = enabledLayouts(installed: true).first { $0.id == abc }.map { TISEnableInputSource($0.source) } }
    pause(800)
    reset(h); select(ru); type("2glise ")
    expect(h, "french: with English too, é is still fixed", "église ", layout: fr)
    reset(h); select(ru); type("200items ")
    expect(h, "french: with English too, a number before its word stays", "200items ", layout: abc)
    reset(h); select(ru); type("test2 ")
    expect(h, "french: with English too, a word with a number is left alone", "еуые2 ", layout: ru, settle: 800)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

/// The hotkey with ABC and Thai as the only layouts (RELAYOUT_E2E_THAI).
func runThai(_ h: Harness, _ ids: [String]) -> Int {
    let thai = "com.apple.keylayout.Thai"
    defer { cleanup() }
    guard enableOnly(latin, thai, insteadOf: ids) else { return 1 }

    reset(h); type("9jv"); hotkey()
    expect(h, "thai: typed 9jv becomes its Thai word", "ต่อ", layout: thai)
    hotkey()
    expect(h, "thai: undo erases the mark as its own key", "9jv", layout: latin)

    reset(h); select(thai); type("hello"); hotkey()
    expect(h, "thai: mark-first word typed on Thai becomes hello", "hello", layout: latin)
    hotkey()
    expect(h, "thai: undo puts the Thai keys back", "้ำสสน", layout: thai)

    reset(h); select(thai); type("9j"); key(kDelete); type("v"); hotkey()
    expect(h, "thai: Backspace takes the mark alone", "9v", layout: latin)

    reset(h); select(thai); type("1"); key(kEquals, flags: .maskShift); type("2"); hotkey()
    expect(h, "thai: a Thai digit stays in the word", "1+2", layout: latin)

    reset(h, "ต่อ", selectAll: true); select(thai); hotkey()
    expect(h, "thai: selection converts", "9jv", layout: latin)
    hotkey()
    expect(h, "thai: selection pressed again goes back", "ต่อ", layout: thai)

    // Thai keys (Kedmanee): w ไ, f ด, h ้, m ท, u ี, j ่, d ก, o น, g เ, 9 ต, v อ.
    // Text before the word shows a Backspace too many; a mark left behind, one too few.
    reset(h, "ab "); type("wfh"); hotkey()
    expect(h, "thai: word ending in a mark, text before it kept", "ab ได้", layout: thai)
    hotkey()
    expect(h, "thai: its undo erases the end mark alone", "ab wfh", layout: latin)

    reset(h, "ab "); type("muj"); hotkey()
    expect(h, "thai: two marks in a row", "ab ที่", layout: thai)
    hotkey()
    expect(h, "thai: their undo erases each mark", "ab muj", layout: latin)

    reset(h, "ab "); select(thai); type("9j\u{8}v"); hotkey()
    expect(h, "thai: Backspace on a mark, then the hotkey", "ab 9v", layout: latin)
    hotkey()
    expect(h, "thai: and its undo", "ab ตอ", layout: thai)

    reset(h, "ab "); select(thai); type("dog"); hotkey()
    expect(h, "thai: a word with no mark typed on Thai", "ab dog", layout: latin)
    hotkey()
    expect(h, "thai: its undo", "ab กนเ", layout: thai)

    reset(h, "ab "); type("9jv "); hotkey()
    expect(h, "thai: word and space after it", "ab ต่อ ", layout: thai)
    hotkey()
    expect(h, "thai: undo keeps the space", "ab 9jv ", layout: latin)

    reset(h, "9jv", selectAll: true); hotkey()
    expect(h, "thai: Latin selection converts", "ต่อ", layout: thai)
    hotkey()
    expect(h, "thai: Latin selection pressed again goes back", "9jv", layout: latin)

    reset(h, "\u{0E49}\u{0E33}สสน", selectAll: true); select(thai); hotkey()
    expect(h, "thai: a mark-first selection converts", "hello", layout: latin)

    reset(h); type("hello ")
    expect(h, "thai: no auto-fix without a Thai model", "hello ", layout: latin, settle: 700)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

/// Auto-correct and the hotkey with ABC and Hebrew as the only layouts: the erase and the
/// retype in right-to-left text (RELAYOUT_E2E_HEBREW). Hebrew keys: a ש, k ל, u ו, o ם.
/// A word per scenario: one fixed, then typed again after a click, is learned as kept.
func runHebrew(_ h: Harness, _ ids: [String]) -> Int {
    let hebrew = "com.apple.keylayout.Hebrew"
    defer { cleanup() }
    guard enableOnly(latin, hebrew, insteadOf: ids) else { return 1 }

    reset(h); type("akuo ")
    expect(h, "hebrew: a word typed on ABC is fixed", "שלום ", layout: hebrew)
    reset(h, "אני "); type("cceav ")
    expect(h, "hebrew: fixed after Hebrew text", "אני בבקשה ", layout: hebrew)
    reset(h, "ab "); type("njac ")
    expect(h, "hebrew: fixed after Latin text", "ab מחשב ", layout: hebrew)

    reset(h); select(hebrew); type("hello ")
    expect(h, "hebrew: English typed on Hebrew is fixed", "hello ", layout: latin)
    reset(h, "אני "); select(hebrew); type("through ")
    expect(h, "hebrew: English fixed after Hebrew text", "אני through ", layout: latin)

    reset(h); select(hebrew); type("vhuo ")
    expect(h, "hebrew: a Hebrew word typed right stays", "היום ", layout: hebrew, settle: 700)
    reset(h); type("thing ")
    expect(h, "hebrew: an English word typed right stays", "thing ", layout: latin, settle: 700)

    reset(h, "אני "); type("hkso"); hotkey()
    expect(h, "hebrew: the hotkey converts the typed word", "אני ילדם", layout: hebrew)
    hotkey()
    expect(h, "hebrew: its undo", "אני hkso", layout: latin)
    reset(h, "שלום", selectAll: true); select(hebrew); hotkey()
    expect(h, "hebrew: a selection converts", "akuo", layout: latin)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

/// Auto-correct and the hotkey with ABC and Greek as the only layouts (RELAYOUT_E2E_GREEK).
/// Greek keys: g γ, e ε, i ι, a α, u θ, l λ, v ω, s σ, h η, m μ, r ρ, k κ.
func runGreek(_ h: Harness, _ ids: [String]) -> Int {
    let greek = "com.apple.keylayout.Greek"
    defer { cleanup() }
    guard enableOnly(latin, greek, insteadOf: ids) else { return 1 }

    reset(h); type("geia ")
    expect(h, "greek: a word typed on ABC is fixed", "γεια ", layout: greek)
    reset(h, "ab "); type("uelv ")
    expect(h, "greek: fixed after Latin text", "ab θελω ", layout: greek)
    reset(h); select(greek); type("through ")
    expect(h, "greek: English typed on Greek is fixed", "through ", layout: latin)

    reset(h); select(greek); type("shmera ")
    expect(h, "greek: a Greek word typed right stays", "σημερα ", layout: greek, settle: 700)
    reset(h); type("thing ")
    expect(h, "greek: an English word typed right stays", "thing ", layout: latin, settle: 700)

    reset(h); type("kalhmera"); hotkey()
    expect(h, "greek: the hotkey converts the typed word", "καλημερα", layout: greek)
    hotkey()
    expect(h, "greek: its undo", "kalhmera", layout: latin)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

func runScenarios(_ h: Harness) -> Int {
    requireFocus(h)
    pause(300)
    let ids = onMain { enabledLayouts().map(\.id) }
    func asked(_ name: String) -> Bool { ProcessInfo.processInfo.environment[name].map { !$0.isEmpty } ?? false }
    if let l = ids.first(where: { ["com.apple.keylayout.ABC", "com.apple.keylayout.US"].contains($0) }) {
        latin = l
        if asked("RELAYOUT_E2E_THAI") { return runThai(h, ids) }
        if asked("RELAYOUT_E2E_SPANISH") { return runSpanish(h, ids) }
        if asked("RELAYOUT_E2E_FRENCH") { return runFrench(h, ids) }
        if asked("RELAYOUT_E2E_HEBREW") { return runHebrew(h, ids) }
        if asked("RELAYOUT_E2E_GREEK") { return runGreek(h, ids) }
    }
    guard let l = ids.first(where: { ["com.apple.keylayout.ABC", "com.apple.keylayout.US"].contains($0) }),
          let c = ids.first(where: { $0.contains("Russian") || $0.contains("Ukrainian") }) else {
        print("SKIP  need ABC or U.S. and a Russian or Ukrainian layout enabled; have \(ids)")
        return 1
    }
    latin = l; cyrillic = c
    // (typed on Latin keys, what it reads as in the Cyrillic layout)
    let hello = c.contains("Russian") ? ("ghbdtn", "привет") : ("ghbdsn", "привіт")
    let word = ("ckjdj", "слово")   // its undo below learns it as kept: later scenarios use `book`
    let book = ("rybuf", "книга")
    // Each fixed word is used once more at most: retyping a just-fixed word after a
    // click reads as reverting the fix (learning by revert) and is then kept.
    let world = c.contains("Russian") ? ("cdtn", "свет") : ("cdsn", "світ")
    print("using \(l) + \(c)")
    if let n = Int(ProcessInfo.processInfo.environment["RELAYOUT_E2E_PERF"] ?? "") {
        return runPerf(h, n)
    }

    reset(h); type(hello.0 + " ")
    expect(h, "auto: wrong-layout word is fixed", hello.1 + " ", layout: cyrillic)

    reset(h); type("hello ")
    expect(h, "auto: right-layout word stays", "hello ", layout: latin, settle: 700)

    reset(h, hello.0, selectAll: true); hotkey()
    expect(h, "hotkey: selection is converted", hello.1, layout: cyrillic)
    // With Russian enabled too, Ukrainian "ghbdsn" has a second reading: the press
    // after the conversion types it, and the next one undoes (three layouts cycle).
    if c.contains("Ukrainian"), let ru = ids.first(where: { $0.contains("Russian") }) {
        hotkey()
        expect(h, "hotkey again: next reading", "привыт", layout: ru)
    }
    hotkey()
    expect(h, "hotkey again: conversion is undone", hello.0, layout: latin)
    // The second press comes while the first conversion is still being typed.
    reset(h); type("ltym"); hotkey(); hotkey()
    expect(h, "hotkey twice with no pause: conversion is undone", "ltym", layout: latin)

    reset(h); type(word.0 + " "); expect(h, "auto: fix before the undo", word.1 + " ")
    hotkey()
    expect(h, "hotkey after auto-fix: fix is undone", word.0 + " ", layout: latin)

    reset(h); type(hello.0 + " ")
    expect(h, "auto: fix before typing on", hello.1 + " ")
    type("rfr"); hotkey()   // "как", typed after the fix: the hotkey converts it, not undo
    expect(h, "hotkey after typing: new word converts", hello.1 + " rfr", layout: latin)

    // Keys typed while a fix runs are held, then replayed through the word buffer.
    reset(h); type(world.0 + " rfr ")
    expect(h, "auto: keys typed during a fix land in the new layout", world.1 + " как ")

    reset(h); type("d\t" + book.0 + " ")   // a Tab may move focus: no fix reaches back across it
    expect(h, "auto: short word before a Tab is left alone", "d\t" + book.1 + " ")

    reset(h); type(hello.0 + "\r")
    expect(h, "enter: word above the new line is fixed", hello.1 + "\n", layout: cyrillic)

    // A letter on two keys (Ukrainian-PC: ґ on ` and on Option+U, which is ¨ on US):
    // the typed word converts through the key pressed, a selection through the plain key.
    if cyrillic == "com.apple.keylayout.Ukrainian-PC" {
        reset(h); select(cyrillic); for _ in 0..<3 { key(50) }; hotkey()
        expect(h, "hotkey on typed ґґґ: the key pressed", "```", layout: latin)
        reset(h, "ґґґ", selectAll: true); select(cyrillic); hotkey()
        expect(h, "hotkey on selected ґґґ: the plain key", "```", layout: latin)
        // A mid-word layout switch: "ghj" on Latin keys, then "сто" on the Cyrillic ones.
        reset(h); type("ghj"); select(cyrillic); type("cnj ")
        expect(h, "auto: mixed word fixed through the keys pressed", "просто ", layout: cyrillic)
    }

    if cyrillic.contains("Russian"), let uk = ids.first(where: { $0.contains("Ukrainian") }) {
        let ru = cyrillic
        // Three layouts: each press takes the next reading, and the press after the last undoes.
        reset(h, "ghbdsn", selectAll: true); hotkey()
        expect(h, "hotkey: best reading first", "привіт", layout: uk)
        hotkey()
        expect(h, "hotkey again: next reading", "привыт", layout: ru)
        hotkey()
        expect(h, "hotkey third time: conversion is undone", "ghbdsn", layout: latin)
    }

    // From here every wrong-layout word is new: none follows its own fix (learning by revert).
    reset(h); type("ljhjuff\u{8} ")
    expect(h, "auto: Backspace inside the word before the fix", "дорога ", offLatin: true)

    reset(h); type("ujhjll\u{8}"); hotkey()
    expect(h, "hotkey: Backspace inside the typed word", "город", offLatin: true)

    reset(h); type("Vfibyf ")
    expect(h, "auto: capitalised word is fixed", "Машина ", offLatin: true)

    reset(h); type("UJHJL ")
    expect(h, "auto: word in capitals stays", "UJHJL ", layout: latin, settle: 700)

    reset(h); type("hf,jnf ")   // "," is б on the Cyrillic layout: word material
    expect(h, "auto: punctuation key inside the word", "работа ", offLatin: true)

    reset(h); type("ltkfq! ")   // "!" is not a letter there: it trails the word
    expect(h, "auto: punctuation after the word", "делай! ", offLatin: true)

    for (name, flags, pair) in [("Return", CGEventFlags(), ("gjujlf", "погода")),
                                ("Shift+Return", .maskShift, ("rfhnf", "карта"))] {
        reset(h); onMain { h.returns = [] }
        type(pair.0); key(36, flags: flags)
        expect(h, "enter: \(name), word above is fixed", pair.1 + "\n", offLatin: true)
        expectReturns(h, "enter: \(name) typed again as it was", 2, shift: !flags.isEmpty)
        onMain { h.returns = [] }; hotkey()
        expect(h, "enter: undo after \(name)", pair.0 + "\n", layout: latin)
        expectReturns(h, "enter: undo types a real \(name)", 1, shift: !flags.isEmpty)
    }

    reset(h); type("d ljhjut ")
    expect(h, "auto: short word rides with the next one", "в дороге ", offLatin: true)

    reset(h); type("pbvf b ktnj ")
    expect(h, "auto: phrase", "зима и лето ", offLatin: true)

    // Text before the typed word shows a Backspace too many.
    reset(h, "abc def "); type("vjht"); hotkey()
    expect(h, "hotkey on a word after text: the text stays", "abc def море", offLatin: true)
    hotkey()
    expect(h, "hotkey again: undo, the text stays", "abc def vjht", layout: latin)

    reset(h); type("cjkywt"); hotkey()
    expect(h, "hotkey: typed word converts", "солнце", offLatin: true)
    click(h); hotkey()
    expect(h, "hotkey after a click: no undo", "солнце", settle: 700)

    // Learning by revert: a fix erased and its word retyped on Latin is kept, then and after.
    reset(h); type("cnjk ")
    expect(h, "auto: fix before the revert", "стол ", offLatin: true)
    for _ in 0..<5 { key(kDelete) }
    select(latin); type("cnjk ")
    expect(h, "learning: the word retyped after the fix is kept", "cnjk ", layout: latin, settle: 700)
    reset(h); type("cnjk ")
    expect(h, "learning: and stays kept", "cnjk ", layout: latin, settle: 700)

    // A password field: secure input hides the keys from the app; nothing is fixed.
    reset(h); click(h, h.secure); onMain { h.secure.stringValue = "" }; select(latin)
    type(hello.0 + " "); pause(400); type(hello.0 + " ")
    expect(h, "auto: nothing in a password field", hello.0 + " " + hello.0 + " ", settle: 800, in: h.secure)

    reset(h); click(h, h.marked); onMain { h.marked.string = "" }; select(latin)
    type(hello.0 + " "); pause(400); type(hello.0 + " ")
    expect(h, "auto: nothing in a field that says it is secure", hello.0 + " " + hello.0 + " ",
           settle: 800, in: h.marked)

    // The hotkey in a password field: nothing there is converted.
    reset(h); click(h, h.secure)
    onMain { h.secure.stringValue = hello.0; h.secure.currentEditor()?.selectAll(nil) }; select(latin)
    hotkey()
    expect(h, "hotkey: a selection in a password field stays", hello.0, layout: latin, settle: 1200, in: h.secure)
    reset(h); click(h, h.secure); onMain { h.secure.stringValue = "" }; select(latin)
    type(hello.0); pause(700); hotkey()   // past the window in which a tap after a hidden key is dropped
    expect(h, "hotkey: a word typed in a password field stays", hello.0, layout: latin, settle: 1200, in: h.secure)
    reset(h); click(h, h.marked)
    onMain { h.marked.string = hello.0; h.marked.setSelectedRange(NSRange(location: 0, length: hello.0.utf16.count)) }
    select(latin); hotkey()
    expect(h, "hotkey: a selection in a field that says it is secure stays", hello.0, layout: latin, settle: 1200, in: h.marked)
    reset(h); click(h, h.marked); onMain { h.marked.string = "" }; select(latin)
    type(hello.0); hotkey()
    expect(h, "hotkey: a word typed in a field that says it is secure stays", hello.0, layout: latin, settle: 1200, in: h.marked)

    // The auto-correct on/off hotkey is a tap of Right Control (set by e2e.sh): a tap
    // turns auto-correct off; a tap with a click in the middle is no tap.
    func tapRightControl(clickInside: Bool = false, keyInside: Bool = false) {
        for flags in [CGEventFlags.maskControl.union(rightControlDeviceBit), []] {
            let e = CGEvent(keyboardEventSource: source, virtualKey: kRightControl, keyDown: !flags.isEmpty)!
            e.type = .flagsChanged
            e.flags = flags
            e.post(tap: .cghidEventTap)
            pause(60)
            if clickInside, !flags.isEmpty { click(h) }
            if keyInside, !flags.isEmpty { key(kDelete) }
        }
        pause(300)
    }
    let milk = ("vjkjrj", "молоко")
    reset(h); tapRightControl(clickInside: true); type(world.0 + " ")
    expect(h, "modifier tap: a click inside it is no tap", world.1 + " ", offLatin: true)
    reset(h); tapRightControl(); type(milk.0 + " ")
    expect(h, "modifier tap: Right Control turns auto-correct off", milk.0 + " ", settle: 800)
    reset(h); tapRightControl(); type(milk.0 + " ")
    expect(h, "modifier tap: and on again", milk.1 + " ", offLatin: true)

    // Secure Input hides the key inside the press from the app, but not the modifier.
    reset(h); onMain { _ = EnableSecureEventInput() }; pause(200)
    tapRightControl(keyInside: true); pause(700)   // a tap is decided 0.6 s after its release
    onMain { _ = DisableSecureEventInput() }; pause(200)
    type("ntktajy ")
    expect(h, "modifier tap: a key inside it under Secure Input is no tap", "телефон ", offLatin: true)
    reset(h); tapRightControl(); type("ntktajy ")
    expect(h, "modifier tap: Right Control still works after Secure Input", "ntktajy ", settle: 800)

    // The hotkey under Secure Input: a selection converts; a word typed before it does not.
    reset(h, hello.0, selectAll: true); onMain { _ = EnableSecureEventInput() }; pause(200)
    hotkey()
    expect(h, "hotkey under Secure Input: selection is converted", hello.1, offLatin: true)
    onMain { _ = DisableSecureEventInput() }; pause(200)
    reset(h); type("yjxm"); onMain { _ = EnableSecureEventInput() }; pause(200)
    type(" abc"); pause(700); hotkey()
    expect(h, "hotkey under Secure Input: a word typed before it stays", "yjxm abc", settle: 1500)

    // An app left without letting go of Secure Input is named in the menu until it does.
    expectMenu("Secure Input hint: none while its holder is in front", hint: false)
    // The test window steps back: whatever comes forward, the holder is no longer in front.
    // Bringing Finder forward instead opened a window (`open -a`) or failed on macOS 12.
    onMain { NSApp.hide(nil) }
    for _ in 0..<60 where onMain({ NSApp.isActive }) { pause(50) }
    if onMain({ NSApp.isActive }) { failures += 1; print("FAIL  Secure Input hint: the test window stayed in front") }
    expectMenu("Secure Input hint: shown once the holder is left", hint: true)
    onMain { _ = DisableSecureEventInput() }
    expectMenu("Secure Input hint: gone when the mode ends", hint: false)

    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
    return failures
}

guard AXIsProcessTrusted() else {
    print("SKIP  this terminal has no Accessibility permission to post key events "
          + "(System Settings → Privacy & Security → Accessibility)")
    exit(2)
}
let app = NSApplication.shared
app.setActivationPolicy(.regular)
let delegate = Harness()
app.delegate = delegate
app.run()
