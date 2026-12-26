import WinSDK
import ReLayoutCore
import RelayoutNative

// Swift side of the system spell checker (windows/native): the engine's
// `SpellCheck` for the auto-correct spell-check option.

/// Whether `w` is spelled right in `lang` (2-letter code); nil without a dictionary.
func isWord(_ w: String, _ lang: String) -> Bool? {
    let r = lang.withCString(encodedAs: UTF16.self) { l in
        w.withCString(encodedAs: UTF16.self) { relayout_spell_check(l, $0) }
    }
    if r < 0 { dwatch("spell: no answer for \(lang)") }
    return r < 0 ? nil : r == 1
}

/// Opens the dictionaries now (engine `spellWarmUp`): the first check of a language loads
/// its data, which must not happen inside the keyboard hook's time limit.
func warmSpellCheckers(_ words: [(lang: String, word: String)]) {
    for w in words {
        w.lang.withCString(encodedAs: UTF16.self) { l in
            w.word.withCString(encodedAs: UTF16.self) { relayout_spell_warm(l, $0) }
        }
    }
}

/// A layout language's system dictionary: there, installable (the Basic typing feature
/// `tag`), or not offered by Windows.
enum DictionaryState: Equatable {
    case installed(answers: Bool?)   // whether the checker auto-correct uses refuses a non-word; nil: not asked
    case missing(tag: String)
    case none
    case unknown   // the spell thread did not answer
}

/// One row per language of the installed layouts, in their order.
/// Slow (asks the spell thread): not for the keyboard hook.
/// `askRunning` also asks the checker auto-correct uses whether it refuses a non-word.
func dictionaryStates(_ layouts: [WinLayout], askRunning: Bool = false) -> [(name: String, state: DictionaryState)] {
    let words = askRunning ? spellWarmUp(layouts) : []
    warmSpellCheckers(words)   // a first load outlasts the check's time limit
    var seen = Set<String>(), rows: [(name: String, state: DictionaryState)] = []
    for l in layouts {
        guard let code = l.languageCode, seen.insert(code).inserted else { continue }
        let has = code.withCString(encodedAs: UTF16.self) { relayout_spell_installed($0) }
        let tag = l.localeName().flatMap(windowsBasicTypingTag)
        var answers: Bool?
        if has == 1, let w = words.first(where: { $0.lang == code }) {
            answers = isWord(w.word, code).map { !$0 }
        }
        rows.append((l.displayName, has == 1 ? .installed(answers: answers) : has < 0 ? .unknown : tag.map { .missing(tag: $0) } ?? .none))
    }
    return rows
}

/// Installs the Basic typing features `tags` from Windows Update: one elevated
/// `cmd /c dism … && dism …`, so one UAC prompt and no code of ours elevated.
/// Blocks until it ends; `tick` is called every 3 s meanwhile. Not for the UI thread.
/// - Returns: 0, or the exit code of the DISM that failed (3010: Windows wants a restart),
///   or the Win32 error that kept it from starting (1223: the prompt was declined).
func installDictionaries(_ tags: [String], owner: HWND?, tick: () -> Void) -> DWORD {
    var dir = [WCHAR](repeating: 0, count: 260)
    let n = GetSystemDirectoryW(&dir, UINT(dir.count))
    let system = String(decoding: dir.prefix(Int(min(n, UINT(dir.count)))), as: UTF16.self)
    guard let params = windowsDictionaryInstallParameters(system: system, tags: tags) else {
        return DWORD(ERROR_INVALID_PARAMETER)
    }
    CoInitializeEx(nil, DWORD(COINIT_APARTMENTTHREADED.rawValue))
    defer { CoUninitialize() }
    var info = SHELLEXECUTEINFOW()
    info.cbSize = DWORD(MemoryLayout<SHELLEXECUTEINFOW>.size)
    info.fMask = ULONG(0x40 /* SEE_MASK_NOCLOSEPROCESS */ | 0x100 /* SEE_MASK_NOASYNC */)
    info.nShow = SW_HIDE
    info.hwnd = owner
    var failure: DWORD = 0
    "runas".withCString(encodedAs: UTF16.self) { verb in
        "\(system)\\cmd.exe".withCString(encodedAs: UTF16.self) { file in
            params.withCString(encodedAs: UTF16.self) { p in
                system.withCString(encodedAs: UTF16.self) { cwd in
                    info.lpVerb = verb; info.lpFile = file; info.lpParameters = p; info.lpDirectory = cwd
                    if !ShellExecuteExW(&info) { failure = max(GetLastError(), 1) }
                }
            }
        }
    }
    guard failure == 0, let process = info.hProcess else { return failure == 0 ? DWORD(ERROR_INVALID_HANDLE) : failure }
    defer { CloseHandle(process) }
    while WaitForSingleObject(process, 3000) == DWORD(WAIT_TIMEOUT) { tick() }
    var code: DWORD = 0
    return GetExitCodeProcess(process, &code) ? code : GetLastError()
}
