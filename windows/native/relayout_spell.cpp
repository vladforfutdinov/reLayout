// Windows Spell Checking API (spellcheck.h) — the system dictionary behind the
// auto-correct spell-check option, the counterpart of NSSpellChecker on macOS.
// COM, so it lives here with the UI Automation reader.
//
// The checker is an out-of-process COM server, and an outgoing COM call from
// inside a low-level keyboard hook fails (RPC_E_CANTCALLOUT_ININPUTSYNCCALL: the
// hook is an input-synchronous call). So every call runs on a worker thread of its
// own (MTA), which owns all spell objects; callers wait for it, with a timeout.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <objbase.h>
#include <spellcheck.h>
#include <wchar.h>
#include <stdlib.h>

#include "include/relayout_native.h"

namespace {

// CLSID_SpellCheckerFactory, spelled out so nothing depends on which import
// library carries it.
const CLSID kSpellCheckerFactory =
    {0x7ab36653, 0x1796, 0x484b, {0xbd, 0xfa, 0xe7, 0x4f, 0x1d, 0xb7, 0xc1, 0xdc}};

// --- the worker thread's side: only the worker touches these ---

ISpellCheckerFactory *cachedFactory = nullptr;
bool triedFactory = false;

ISpellCheckerFactory *factory() {
    if (!triedFactory) {
        triedFactory = true;
        if (FAILED(CoCreateInstance(kSpellCheckerFactory, nullptr, CLSCTX_INPROC_SERVER,
                                    IID_PPV_ARGS(&cachedFactory)))) cachedFactory = nullptr;
    }
    return cachedFactory;
}

bool supported(ISpellCheckerFactory *f, const wchar_t *tag) {
    BOOL ok = FALSE;
    return SUCCEEDED(f->IsSupported(tag, &ok)) && ok;
}

// The dictionary tag for a 2-letter code: the code itself, else the first
// supported "<code>-…" tag ("en" -> "en-US"). False when there is none.
bool resolveTag(ISpellCheckerFactory *f, const wchar_t *code, wchar_t *out, size_t cap) {
    if (supported(f, code)) return wcsncpy_s(out, cap, code, _TRUNCATE) == 0;
    size_t n = wcslen(code);
    bool found = false;
    IEnumString *tags = nullptr;
    if (SUCCEEDED(f->get_SupportedLanguages(&tags)) && tags) {
        LPOLESTR tag = nullptr;
        while (!found && tags->Next(1, &tag, nullptr) == S_OK) {
            if (tag && _wcsnicmp(tag, code, n) == 0 && tag[n] == L'-') {
                found = wcsncpy_s(out, cap, tag, _TRUNCATE) == 0;
            }
            CoTaskMemFree(tag);
            tag = nullptr;
        }
        tags->Release();
    }
    return found;
}

// One checker per language code, created on first use; a null checker = no
// dictionary. Plain arrays, no STL: a handful of languages at most.
struct Entry {
    wchar_t code[16];
    ISpellChecker *checker;
};
Entry cache[32];
int cacheCount = 0;

ISpellChecker *checker(const wchar_t *code) {
    for (int i = 0; i < cacheCount; i++) {
        if (wcscmp(cache[i].code, code) == 0) return cache[i].checker;
    }
    ISpellChecker *made = nullptr;
    wchar_t tag[LOCALE_NAME_MAX_LENGTH] = {0};
    if (ISpellCheckerFactory *f = factory()) {
        if (!resolveTag(f, code, tag, LOCALE_NAME_MAX_LENGTH) ||
            FAILED(f->CreateSpellChecker(tag, &made))) made = nullptr;
    }
    if (cacheCount < 32) {
        wcsncpy_s(cache[cacheCount].code, 16, code, _TRUNCATE);
        cache[cacheCount].checker = made;
        cacheCount++;
    }
    return made;
}

// Asks a factory of its own, so a dictionary installed since the cached one was made
// is seen and the opened checkers stay as they are.
int32_t installedNow(const wchar_t *code) {
    ISpellCheckerFactory *f = nullptr;
    if (FAILED(CoCreateInstance(kSpellCheckerFactory, nullptr, CLSCTX_INPROC_SERVER, IID_PPV_ARGS(&f))) || !f) return -1;
    wchar_t tag[LOCALE_NAME_MAX_LENGTH] = {0};
    bool found = resolveTag(f, code, tag, LOCALE_NAME_MAX_LENGTH);
    f->Release();
    return found ? 1 : 0;
}

// Forgets every checker and the factory: a dictionary installed since is then found.
void reset() {
    for (int i = 0; i < cacheCount; i++) {
        if (cache[i].checker) cache[i].checker->Release();
    }
    cacheCount = 0;
    if (cachedFactory) cachedFactory->Release();
    cachedFactory = nullptr;
    triedFactory = false;
}

int32_t check(const wchar_t *lang, const wchar_t *word) {
    ISpellChecker *c = checker(lang);
    if (!c) return -1;
    IEnumSpellingError *errors = nullptr;
    if (FAILED(c->Check(word, &errors)) || !errors) return -1;
    ISpellingError *error = nullptr;
    HRESULT hr = errors->Next(&error);
    errors->Release();
    if (hr == S_OK && error) {
        error->Release();
        return 0;
    }
    return hr == S_FALSE ? 1 : -1;   // S_FALSE: no error left, the word is spelled right
}

// --- the hand-off: one request at a time ---

enum Kind { kCheck, kWarm, kReset, kInstalled };

// Everything the worker reads is copied in, so a caller that stops waiting leaves
// nothing dangling; whoever drops the last reference frees it.
struct Request {
    Kind kind;
    wchar_t lang[16];
    wchar_t *word;          // a copy; null but for kCheck and kWarm
    int32_t result;
    HANDLE done;            // manual-reset, set by the worker
    volatile LONG refs;     // caller + worker
};

void release(Request *r) {
    if (InterlockedDecrement(&r->refs) == 0) {
        CloseHandle(r->done);
        free(r->word);
        free(r);
    }
}

INIT_ONCE started = INIT_ONCE_STATIC_INIT;
HANDLE wake = nullptr;              // auto-reset: `pending` holds a request
Request *volatile pending = nullptr;
volatile LONG busy = 0;             // the worker has a request (maybe one its caller gave up on)

DWORD WINAPI worker(void *) {
    CoInitializeEx(nullptr, COINIT_MULTITHREADED);
    for (;;) {
        WaitForSingleObject(wake, INFINITE);
        Request *r = pending;
        switch (r->kind) {
        case kCheck: case kWarm: r->result = check(r->lang, r->word); break;
        case kReset: reset(); r->result = 1; break;
        case kInstalled: r->result = installedNow(r->lang); break;
        }
        InterlockedExchange(&busy, 0);
        SetEvent(r->done);
        release(r);
    }
}

BOOL CALLBACK start(PINIT_ONCE, PVOID, PVOID *) {
    wake = CreateEventW(nullptr, FALSE, FALSE, nullptr);
    HANDLE t = wake ? CreateThread(nullptr, 0, worker, nullptr, 0, nullptr) : nullptr;
    if (t) CloseHandle(t);
    return t != nullptr;
}

// Runs a request on the worker and waits up to `timeoutMs`; -1 when the worker
// is still on an earlier request (a check does not wait for it), did not answer in time, or could not start.
int32_t run(Kind kind, const uint16_t *lang, const uint16_t *word, DWORD timeoutMs) {
    if (!lang || ((kind == kCheck || kind == kWarm) && !word)) return -1;
    const wchar_t *code = reinterpret_cast<const wchar_t *>(lang);
    if (wcslen(code) >= 16 || !InitOnceExecuteOnce(&started, start, nullptr, nullptr)) return -1;
    ULONGLONG giveUp = GetTickCount64() + timeoutMs;
    while (InterlockedCompareExchange(&busy, 1, 0) != 0) {
        // Only the slow kinds queue up: Settings asks for dictionaries while a warm-up runs.
        if (kind == kCheck || GetTickCount64() >= giveUp) return -1;
        Sleep(5);
    }
    Request *r = static_cast<Request *>(calloc(1, sizeof(Request)));
    if (!r) { InterlockedExchange(&busy, 0); return -1; }
    r->kind = kind;
    wcsncpy_s(r->lang, 16, code, _TRUNCATE);
    r->word = word ? _wcsdup(reinterpret_cast<const wchar_t *>(word)) : nullptr;
    r->done = CreateEventW(nullptr, TRUE, FALSE, nullptr);
    r->refs = 2;
    if ((word && !r->word) || !r->done) {
        if (r->done) CloseHandle(r->done);
        free(r->word); free(r);
        InterlockedExchange(&busy, 0);
        return -1;
    }
    pending = r;
    SetEvent(wake);
    int32_t result = -1;
    if (WaitForSingleObject(r->done, timeoutMs) == WAIT_OBJECT_0) result = r->result;
    release(r);
    return result;
}

}  // namespace

// Opening a dictionary is slow: a generous wait.
void relayout_spell_warm(const uint16_t *lang, const uint16_t *word) {
    run(kWarm, lang, word, 5000);
}

int32_t relayout_spell_installed(const uint16_t *lang) {
    return run(kInstalled, lang, nullptr, 5000);
}

void relayout_spell_reset(void) {
    static const uint16_t none[1] = {0};
    run(kReset, none, nullptr, 5000);
}

// Asked inside the keyboard hook: a short wait, past which the answer is "unknown".
int32_t relayout_spell_check(const uint16_t *lang, const uint16_t *word) {
    return run(kCheck, lang, word, 40);
}
