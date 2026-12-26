import WinSDK
import ReLayoutCore
import RelayoutNative

// "System dictionaries" window: which languages of the installed layouts have a
// Windows spelling dictionary, with a button in the row of a missing one that installs it. Opened
// from Settings, next to the spell-check option that uses them.

private let idDictHint:    Int = 401
private let idDictStatus:  Int = 402
private let idDictBar:     Int = 403
private let idDictDone:    Int = 405
private let idDictName:    Int = 420   // + row
private let idDictState:   Int = 460   // + row
private let idDictInstall: Int = 500   // + row, on a row whose dictionary can be installed
private let dictMaxRows = 40

private var dictHwnd: HWND?
private var dictClassW = Array("ReLayoutDictionariesWnd".utf16) + [0]
private var dictClassRegistered = false
private var dictDpi: Int32 = 96
private var dictColors = ThemeColors.current()
private var dictBrush: HBRUSH?
private let dictThemeTimer: UINT_PTR = 1
private var dictClientH: Int32 = 200
private var dictClientW: Int32 = 340   // wider when a language name needs it

private var dictRows: [(name: String, state: DictionaryState)] = []
private var dictInstalling = false   // outlives the window: the install runs on
private var dictInstallingTag = ""
private var dictListEndY: Int32 = 0, dictBottomH: Int32 = 0   // where the rows end; the bar and the message under them
private var dictBottomShown = false
private var dictBarRuns: Bool?       // what the bar was last told; nil for a new bar
private var dictMessage = ""
// Basic typing features Windows installed without a spelling dictionary showing up
// (the feature has one only for some languages). Until the app restarts: a dictionary
// Windows shows after its own restart is then found.
private var featuresWithoutDictionary = Set<String>()

private func withoutDictionary(_ row: (name: String, state: DictionaryState)) -> (name: String, state: DictionaryState) {
    if case .missing(let tag) = row.state, featuresWithoutDictionary.contains(tag) { return (row.name, .none) }
    return row
}

private func dsc(_ v: Int32) -> Int32 { scaled(v, dpi: dictDpi) }

@discardableResult
private func makeDictControl(_ cls: String, _ text: String, _ style: Int32,
                             _ x: Int32, _ y: Int32, _ w: Int32, _ h: Int32, _ parent: HWND?, _ id: Int) -> HWND? {
    createControl(cls, text, style, x, y, w, h, parent, id, dpi: dictDpi, font: uiFont(dpi: dictDpi), dark: dictColors.dark)
}

private func stateText(_ state: DictionaryState) -> String {
    switch state {
    case .installed(let answers):
        return L(answers == true ? "settings.dict.used" : answers == false ? "settings.dict.silent" : "settings.dict.installed")
    case .missing(let tag): return L(dictInstalling && tag == dictInstallingTag ? "settings.dict.installing" : "settings.dict.missing")
    case .none: return L("settings.dict.none")
    case .unknown: return ""
    }
}

private func missingTags() -> [String] {
    var tags: [String] = []
    for case .missing(let tag) in dictRows.map(\.state) where !tags.contains(tag) { tags.append(tag) }
    return tags
}

private func setText(_ hwnd: HWND?, _ id: Int, _ text: String) {
    text.withCString(encodedAs: UTF16.self) { _ = SetWindowTextW(GetDlgItem(hwnd, Int32(id)), $0) }
}

/// Places Done under the list, or under the bar and the message while there is one to show.
private func placeDictionaryBottom(_ hwnd: HWND?) {
    dictBottomShown = dictInstalling || !dictMessage.isEmpty
    let doneY = dictListEndY + (dictBottomShown ? dictBottomH : 0) + 12
    ShowWindow(GetDlgItem(hwnd, Int32(idDictStatus)), dictBottomShown ? SW_SHOW : SW_HIDE)
    var r = RECT()
    let done = GetDlgItem(hwnd, Int32(idDictDone))
    GetWindowRect(done, &r)
    var corner = POINT(x: r.left, y: r.top)
    ScreenToClient(hwnd, &corner)
    SetWindowPos(done, nil, corner.x, dsc(doneY), 0, 0, UINT(SWP_NOSIZE | SWP_NOZORDER))
    dictClientH = doneY + 28 + 16
}

/// Shows `dictRows`, the progress bar and the message as they are now.
private func showDictionaryStates(_ hwnd: HWND?) {
    for (i, row) in dictRows.enumerated() { setText(hwnd, idDictState + i, stateText(row.state)) }
    setText(hwnd, idDictStatus, dictMessage)
    if dictBottomShown != (dictInstalling || !dictMessage.isEmpty) {
        placeDictionaryBottom(hwnd)
        var window = RECT(), client = RECT()
        GetWindowRect(hwnd, &window)
        GetClientRect(hwnd, &client)
        let frame = (window.bottom - window.top) - client.bottom
        SetWindowPos(hwnd, nil, 0, 0, window.right - window.left, dsc(dictClientH) + frame, UINT(SWP_NOMOVE | SWP_NOZORDER))
        InvalidateRect(hwnd, nil, true)
    }
    // Only on a change: setting the marquee again restarts its run.
    if dictBarRuns != dictInstalling {
        dictBarRuns = dictInstalling
        let bar = GetDlgItem(hwnd, Int32(idDictBar))
        ShowWindow(bar, dictInstalling ? SW_SHOW : SW_HIDE)
        SendMessageW(bar, UINT(0x40A /* PBM_SETMARQUEE */), dictInstalling ? 1 : 0, 30)
    }
    for (i, row) in dictRows.enumerated() {
        var installable = false
        if case .missing = row.state { installable = true }
        let button = GetDlgItem(hwnd, Int32(idDictInstall + i))
        // Focus is not left on a button that goes away.
        if GetFocus() == button, dictInstalling || !installable { SetFocus(GetDlgItem(hwnd, Int32(idDictDone))) }
        ShowWindow(button, installable ? SW_SHOW : SW_HIDE)
        EnableWindow(button, installable && !dictInstalling)
    }
}

private func buildDictionaries(_ hwnd: HWND?) {
    dictColors = ThemeColors.current()
    if let b = dictBrush { DeleteObject(UnsafeMutableRawPointer(b)) }
    dictBrush = CreateSolidBrush(dictColors.background)
    applyTitleBarTheme(hwnd, dark: dictColors.dark)
    let font = uiFont(dpi: dictDpi)
    func textWidth(_ text: String) -> Int32 { uiTextWidth(text, hwnd, font: font, dpi: dictDpi) }
    let installW = textWidth(L("settings.dict.install")) + 20
    let stateW = [L("settings.dict.installed"), L("settings.dict.missing"), L("settings.dict.none"), L("settings.dict.installing"),
                  L("settings.dict.used"), L("settings.dict.silent")]
        .map(textWidth).max()! + 4
    let widestName = dictRows.prefix(dictMaxRows).map { textWidth($0.name) }.max() ?? 0
    dictClientW = min(max(340, 32 + widestName + 4 + 16 + installW + stateW), 560)
    let width = dictClientW - 32
    let hint = L("settings.dict.hint")
    let hintH = measureWrapped(hint, wrapWidth: dsc(width), hwnd, font: font).cy * 96 / dictDpi + 4
    makeDictControl("STATIC", hint, 0, 16, 16, width, hintH, hwnd, idDictHint)
    var y = 16 + hintH + 12
    // A row: the language, its Install button where one applies, the state flush right.
    let nameW = width - stateW - installW - 16
    for (i, row) in dictRows.prefix(dictMaxRows).enumerated() {
        makeDictControl("STATIC", row.name, Int32(0x4000 /* SS_ENDELLIPSIS */), 16, y + 3, nameW, 20, hwnd, idDictName + i)
        makeDictControl("BUTTON", L("settings.dict.install"), Int32(WS_TABSTOP), 16 + nameW + 8, y, installW, 24,
                        hwnd, idDictInstall + i)
        makeDictControl("STATIC", "", Int32(0x2 /* SS_RIGHT */), dictClientW - 16 - stateW, y + 3, stateW, 20,
                        hwnd, idDictState + i)
        y += 28
    }
    dictListEndY = y
    y += 8
    makeDictControl("msctls_progress32", "", Int32(0x08 /* PBS_MARQUEE */), 16, y, width, 6, hwnd, idDictBar)
    y += 14
    let statusH = measureWrapped(L("settings.dict.restart"), wrapWidth: dsc(width), hwnd, font: font).cy * 96 / dictDpi + 4
    makeDictControl("STATIC", "", 0, 16, y, width, statusH, hwnd, idDictStatus)
    y += statusH
    dictBottomH = y - dictListEndY
    y += 12
    let doneW = max(textWidth(L("settings.exc.done")) + 24, 80)
    makeDictControl("BUTTON", L("settings.exc.done"), Int32(WS_TABSTOP) | Int32(BS_DEFPUSHBUTTON),
                    dictClientW - 16 - doneW, y, doneW, 28, hwnd, idDictDone)
    dictBarRuns = nil
    placeDictionaryBottom(hwnd)
    showDictionaryStates(hwnd)
}

/// Re-reads the dictionaries on the calling thread, then shows them on the UI thread.
private func refreshDictionaryStates(askRunning: Bool = true, then: @escaping () -> Void = {}) {
    let fresh = dictionaryStates(WinLayout.installedList(), askRunning: askRunning)
    postToUI {
        let sameLanguages = fresh.map(\.name) == dictRows.map(\.name)
        var rows = fresh
        // Not asked this time: a row keeps the answer it had.
        if !askRunning, sameLanguages {
            for i in rows.indices {
                if case .installed = rows[i].state, case .installed = dictRows[i].state { rows[i].state = dictRows[i].state }
            }
        }
        dictRows = rows.map(withoutDictionary)
        then()
        guard let hwnd = dictHwnd else { return }
        if sameLanguages { return showDictionaryStates(hwnd) }
        destroyChildren(hwnd)   // row ids are by position
        buildDictionaries(hwnd)
        sizeCenteredOverOwner(hwnd, owner: GetWindow(hwnd, UINT(GW_OWNER)), clientWidth: dsc(dictClientW), clientHeight: dsc(dictClientH))
    }
}

private func startInstall(_ hwnd: HWND?, row: Int) {
    guard !dictInstalling, dictRows.indices.contains(row), case .missing(let tag) = dictRows[row].state else { return }
    let tags = [tag]
    dictInstalling = true
    dictInstallingTag = tag
    dictMessage = ""
    showDictionaryStates(hwnd)
    startThread {
        let code = installDictionaries(tags, owner: hwnd) { refreshDictionaryStates(askRunning: false) }
        relayout_spell_reset()   // the checkers in use predate the install: before they are asked again
        refreshDictionaryStates {
            dictInstalling = false
            let left = missingTags().filter(tags.contains)
            switch dictionaryInstallOutcome(code: code, missing: !left.isEmpty) {
            case .done: dictMessage = ""
            case .cancelled: dictMessage = L("settings.dict.cancelled")
            case .failed(let code): dictMessage = L("settings.dict.failed", "0x" + String(code, radix: 16))
            case .restart: dictMessage = L("settings.dict.restart")
            case .noDictionary:
                dictMessage = ""
                featuresWithoutDictionary.formUnion(left)
                dictRows = dictRows.map(withoutDictionary)
            }
            reloadAutoMode()
            refreshSettingsAuto()
        }
    }
}

private func dictionariesWndProc(_ hwnd: HWND?, _ msg: UINT, _ wParam: WPARAM, _ lParam: LPARAM) -> LRESULT {
    switch msg {
    case UINT(WM_COMMAND):
        switch Int(UInt(truncatingIfNeeded: wParam) & 0xFFFF) {
        case let id where (idDictInstall..<idDictInstall + dictMaxRows).contains(id): startInstall(hwnd, row: id - idDictInstall)
        case idDictDone, 2 /* IDCANCEL: Esc */: endModal(hwnd); DestroyWindow(hwnd)
        default: break
        }
    case UINT(WM_CTLCOLORSTATIC), UINT(WM_CTLCOLORBTN):
        let id = Int(GetDlgCtrlID(HWND(bitPattern: Int(lParam))))
        let state = (idDictState..<idDictState + dictMaxRows).contains(id)
        return paintControl(wParam, text: state ? dictColors.secondary : dictColors.text, dictColors, dictBrush)
    case UINT(WM_ERASEBKGND):
        return fillBackground(hwnd, wParam, dictBrush)
    case UINT(WM_SETTINGCHANGE):
        // A theme switch arrives as a burst of broadcasts: check once, after it.
        SetTimer(hwnd, dictThemeTimer, 300, nil)
    case UINT(WM_TIMER) where wParam == WPARAM(dictThemeTimer):
        KillTimer(hwnd, dictThemeTimer)
        guard appsUseDarkTheme() != dictColors.dark else { return 0 }
        rebuildWithoutFlicker(hwnd) {
            destroyChildren(hwnd)
            buildDictionaries(hwnd)
        }
        return 0
    case UINT(WM_NCHITTEST):
        return fixedHitTest(hwnd, wParam, lParam)
    case UINT(WM_CLOSE):   // the title bar's ✕, Alt+F4
        endModal(hwnd)
    case UINT(WM_DESTROY):
        endModal(hwnd)
        dictHwnd = nil
        if !dictInstalling { dictMessage = "" }   // an outcome that arrives later waits for the next opening
        if let b = dictBrush { DeleteObject(UnsafeMutableRawPointer(b)); dictBrush = nil }
    default:
        break
    }
    return DefWindowProcW(hwnd, msg, wParam, lParam)
}

/// The open System dictionaries window, for keyboard navigation in the message loop.
func dictionariesWindow() -> HWND? { dictHwnd }

func openDictionaries(owner: HWND?) {
    if let existing = dictHwnd {
        showAndFocus(existing)
        return
    }
    if !dictClassRegistered { dictClassRegistered = registerWindowClass(dictClassW, proc: dictionariesWndProc) }
    guard dictClassRegistered else { return }

    dictHwnd = createWindow(dictClassW, title: L("settings.dict.title"), width: 360, height: 300, owner: owner, popup: true)
    guard let hwnd = dictHwnd else { return }
    dictDpi = windowDpi(hwnd)
    buildDictionaries(hwnd)
    startThread {   // asked afresh at every opening, off the UI thread
        relayout_spell_reset()   // a dictionary installed outside the app is behind a checker opened before it
        refreshDictionaryStates()
    }
    sizeCenteredOverOwner(hwnd, owner: owner, clientWidth: dsc(dictClientW), clientHeight: dsc(dictClientH))
    beginModal(hwnd)
    showAndFocus(hwnd)
}
