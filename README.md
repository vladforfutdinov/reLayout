# reLayout

A tiny open-source menu-bar app that instantly retypes text typed in the wrong keyboard layout.

**Website:** [relayout.forfutdinov.com](https://relayout.forfutdinov.com/)

Typed `ghbdsn` instead of `привіт`? Press the hotkey — the word you just typed, or a selection, is retyped in the right layout, and the system input source switches too, so you can keep typing. Works with **any** installed layouts, not a hard-coded pair. macOS and Windows.

## Install

**macOS** (12 Monterey or later, Apple silicon or Intel):

```sh
brew install --cask vladforfutdinov/relayout/relayout
```

or download `reLayout.dmg` from the [latest release](https://github.com/vladforfutdinov/reLayout/releases/latest) and drag it to Applications (signed and notarized). On first launch, grant **Accessibility**: System Settings → Privacy & Security → Accessibility (on macOS 12: System Preferences → Security & Privacy → Privacy) → enable reLayout → relaunch.

**Windows:** each release has an installer (`reLayout-windows-<arch>-setup.exe`) and a portable `.exe` for x64 and arm64. They aren't code-signed yet, so SmartScreen asks once ("More info" → "Run anyway"). No auto-update yet — download a newer release to upgrade.

## Use

1. Select the mistyped text — or select nothing right after typing a word to fix that word.
2. Press the hotkey (default: **tap left Shift twice**).
3. Press again right away (before typing or clicking anything else) to try the next layout, and once there's none left, to undo.

Only words in the wrong layout are converted: `я сказал ghbdtn` → `я сказал привет`. A word split by a layout switch is fixed too: `ghj` + switch + `сто` → `просто`. Letters typed with an accent key convert both ways (`рфишефсшэщт` ↔ `habitación`), and so do the French é è ç à on the digit row (`2сщду` → `école`); numbers stay numbers.

Change the hotkey (combo, modifier tap, or tap sequence) in **rL → Settings…**.

## Auto-correct (optional, off by default)

Fixes wrong-layout words **as you type**, no hotkey:

- Between layouts of different scripts (Cyrillic, Latin, Greek, Hebrew, Georgian), judged by small on-device language models tuned for ≥99% precision. A layout takes part when its language has a model (the dictionary option below can also convert without one): be bg cs da de el en es et fi fr he hr hu is it ka kk lt lv nb nl pl pt ro ru sk sl sq sv tr uk.
- Experimental: between similar layouts of different languages (tuned for ru ↔ uk; other pairs are offered but not measured).
- **Use system dictionaries** — the dictionary and the trigrams each vote, and a word is converted when one is for it and the other is not against: a real word is never converted into junk, and a word the trigrams miss is converted when the dictionary knows only its other-layout reading (names typed in lowercase included). Off by default; uses the system's spell checker on macOS and Windows. **Dictionaries…** next to the option shows, for each of your layouts' languages, whether its dictionary is in use by reLayout right now. On Windows it also installs the missing ones from Windows Update (asks for administrator rights). On macOS the dictionaries come with the system; for a language that has none, **Add…** in that window takes a Hunspell dictionary (its `.aff` and `.dic` files, side by side) and copies it into `~/Library/Spelling` under the language code, and **Restart reLayout** then puts it to use. The [LibreOffice dictionaries](https://github.com/LibreOffice/dictionaries) repository has such files for many languages (each under its own licence), though not for every one; the window links to it. On macOS, opening reLayout again while it runs opens Settings.
- Skips password fields. Per app you choose whether auto-correct and the hotkey work (Settings → Exceptions…); terminals, code editors, VMs, remote desktops and Figma start with both off.
- Leaves abbreviations alone: a word typed in capitals (IBM, МФЦ) is never auto-corrected — the hotkey still converts it.
- Learns from you: undo a fix (with the hotkey, or just erase it and type the word again — erase and retype a word it left alone to have it fixed again; or fix a word it missed by hand, and it remembers), or correct the same word with the hotkey a few times, and auto-correct follows your choice.
- Optional second hotkey to switch it on and off (Settings → Auto-correct on/off; not set by default). A dot in the corner of the menu-bar or tray icon shows it is on.

How it decides: [ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Privacy

- **Your text never leaves the machine and is never written to disk.** No analytics, telemetry, or account. With **Use system dictionaries** on, reLayout passes typed words to the spell checker built into the system, and to nothing else. The only network call reLayout makes is the update check: [Sparkle](https://sparkle-project.org) on macOS (can be turned off), a look at the latest GitHub release on Windows (nothing is downloaded). **Install** in the Windows Dictionaries… window has Windows itself download the dictionary from Windows Update.
- **The clipboard is left untouched** when Accessibility can read the selection.
- **Password fields are skipped.** While macOS Secure Input is on (a password field or a terminal's Secure Keyboard Entry), the system hides your typing from reLayout: auto-correct does nothing, and the hotkey converts only selected text, and in a password field it does nothing at all. The mode covers every app, even when the one that turned it on is in the background; the menu-bar icon then dims and the menu names the app that probably holds it.
- Only settings and auto-correct's learned words are stored (Settings → Learned words to view or reset).

## Limitations

- Needs at least two keyboard layouts.
- Same-script layouts (e.g. ABC vs German) can't be told apart word by word.

## Build from source

**macOS** — requires only the Command Line Tools (they include Swift; full Xcode works too). The app runs on macOS 12+; no Xcode project and no dependencies, `build.sh` calls `swiftc` directly.

```sh
xcode-select --install   # one-time: Command Line Tools
./scripts/make-cert.sh   # one-time: keeps the Accessibility grant across rebuilds
./scripts/build.sh       # -> dist/ReLayout.app
```

**Windows** — requires Visual Studio Build Tools (MSVC + Windows SDK) and the [Swift toolchain](https://www.swift.org/install/windows/) (6.1+ on x64, 6.3.2+ on arm64). In PowerShell:

```powershell
winget install --id Microsoft.VisualStudio.2022.BuildTools -e --source winget --custom "--add Microsoft.VisualStudio.Component.Windows11SDK.22621 --add Microsoft.VisualStudio.Component.VC.Tools.x86.x64 --add Microsoft.VisualStudio.Component.VC.Tools.ARM64"
winget install --id Swift.Toolchain -e --source winget
# reopen PowerShell so PATH picks up swift, then:
scripts\build-windows.ps1   # -> dist\win\ReLayoutWin.exe
```

Architecture, the Windows port and diagnostics: [ARCHITECTURE.md](docs/ARCHITECTURE.md). Releasing (including from a fork): [RELEASING.md](docs/RELEASING.md).

## Credits

UI in 13 languages. Auto-correct models are built from [FrequencyWords](https://github.com/hermitdave/FrequencyWords) by Hermit Dave (content CC BY-SA 4.0, from OpenSubtitles), with the Ukrainian list filtered through [dict_uk](https://github.com/brown-uk/dict_uk); the Belarusian, Kazakh and Georgian ones from the [OPUS](https://opus.nlpl.eu) frequency lists of Wikimedia translations (CC BY-SA 4.0); only derived statistics ship, under the same CC BY-SA 4.0 ([`Resources/trigram/NOTICE`](Resources/trigram/NOTICE)). Updates via [Sparkle](https://sparkle-project.org) (MIT). The Windows build bundles the Swift runtime (Apache 2.0, [license](packaging/windows/LICENSE-Swift.txt)). Settings → Credits shows these notices on macOS; on Windows they ship as files next to the exe.

## License

[MIT](LICENSE) © 2026 Volodymyr Forfutdinov, except the trigram models in `Resources/trigram` (CC BY-SA 4.0, see above).
