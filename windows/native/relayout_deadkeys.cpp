// A layout's dead-key table, read from its DLL. Asking ToUnicodeEx instead means
// pressing the dead key for real: the pending accent is one for the whole session, so
// it would land on whatever the user types at that moment.

#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <kbd.h>
#include <stdio.h>
#include <stdlib.h>

#include "relayout_native.h"

namespace {

const wchar_t kLayouts[] = L"SYSTEM\\CurrentControlSet\\Control\\Keyboard Layouts";

bool readString(const wchar_t *klid, const wchar_t *name, wchar_t *out, DWORD cap) {
    wchar_t key[128];
    swprintf_s(key, L"%s\\%s", kLayouts, klid);
    DWORD bytes = cap * sizeof(wchar_t);
    return RegGetValueW(HKEY_LOCAL_MACHINE, key, name, RRF_RT_REG_SZ, nullptr, out, &bytes) == ERROR_SUCCESS;
}

// The layout's DLL name. An HKL names its registry key by the high word, or, when that
// starts with F, by the key's "Layout Id".
bool layoutFile(HKL hkl, wchar_t *file, DWORD cap) {
    WORD id = HIWORD(reinterpret_cast<ULONG_PTR>(hkl));
    wchar_t klid[16];
    if ((id & 0xF000) != 0xF000) {
        swprintf_s(klid, L"%08x", id);
        return readString(klid, L"Layout File", file, cap);
    }
    HKEY root;
    if (RegOpenKeyExW(HKEY_LOCAL_MACHINE, kLayouts, 0, KEY_READ, &root) != ERROR_SUCCESS) return false;
    bool found = false;
    DWORD len = 16;
    for (DWORD i = 0; !found && RegEnumKeyExW(root, i, klid, &len, nullptr, nullptr, nullptr, nullptr) == ERROR_SUCCESS; i++) {
        wchar_t value[16];
        found = readString(klid, L"Layout Id", value, 16) && wcstoul(value, nullptr, 16) == (id & 0x0FFFu)
            && readString(klid, L"Layout File", file, cap);
        len = 16;
    }
    RegCloseKey(root);
    return found;
}

}  // namespace

int32_t relayout_dead_pairs(void *hkl, uint16_t *out, int32_t cap) {
    wchar_t file[MAX_PATH];
    if (!out || !layoutFile(static_cast<HKL>(hkl), file, MAX_PATH)) return 0;
    HMODULE dll = LoadLibraryExW(file, nullptr, LOAD_LIBRARY_SEARCH_SYSTEM32);
    if (!dll) return 0;
    int32_t n = 0;
    using Descriptor = PKBDTABLES (*)();
    auto descriptor = reinterpret_cast<Descriptor>(GetProcAddress(dll, "KbdLayerDescriptor"));
    const KBDTABLES *tables = descriptor ? descriptor() : nullptr;
    for (const DEADKEY *d = tables ? tables->pDeadKey : nullptr; d && d->dwBoth != 0 && n < cap; d++) {
        if (d->uFlags & DKF_DEAD) continue;   // composes another dead key, not a character
        out[n * 3] = HIWORD(d->dwBoth);
        out[n * 3 + 1] = LOWORD(d->dwBoth);
        out[n * 3 + 2] = d->wchComposed;
        n++;
    }
    FreeLibrary(dll);
    return n;
}
