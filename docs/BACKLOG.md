# reLayout — Backlog

Committed, repo-travelling backlog of planned-but-not-started work. Operational day-to-day state lives in the gitignored `docs/SNAPSHOT.md`; durable history in `docs/HISTORY.md`. Move an item out of here once it's in progress. One line per paragraph or bullet — no hard wraps.

## Remember the key layouts per app and per session (3+ layouts)

With three or more layouts enabled (ABC + Russian + Ukrainian) every switch is a cycle, and both the hotkey's press-again cycle and auto-correct's target choice guess from the text alone. Think through remembering which two layouts the user actually works with in a given app (and lately), so the first guess is right and the user is not walked through every layout.

**Why:** typing in Telegram is ru ↔ en, in a Ukrainian document uk ↔ en; the trigram models cannot separate ru from uk on common words, but the app and the recent history can. A remembered pair also means the hotkey converts straight into the usual layout and the cycle rarely goes past one press.

**Open questions:** what to key on (bundle id / exe, plus the layout the user left the app in, plus the last N manual switches); how a session decays (idle time? focus change? app restart?); whether a remembered pair is a strong prior (ranks the candidates) or a hard filter (hides the third layout); how it meets the learned-words store (both are "the user's own verdicts"); how it shows in Settings, if at all. Not a dictionary of languages, consistent with the no- dictionary rule. Measure before shipping: count how often the cycle goes past the first alternative today (a debug counter in the trace would do).

**Steps:** instrument first (per-app layout switches and cycle depth in the trace), look at a week of data, then design the prior; engine side stays in `Core/Auto.swift` as an input to `bestConversion`/`decideAutoTarget`, storage per platform like the learned words.

## Auto-correct waits for a typing pause (decide after the timing data)

Today auto-correct fixes a word at its boundary and holds the keys typed meanwhile, replaying them afterwards (in the layout the fix switched to, `d61b78a`). Consider the alternative: when the user types faster than a fix lands, wait for a pause and fix the whole typed run at once.

**Why:** no keys held mid-typing, so no felt stall; the run is fixed in one erase-and-type. With the whole run in hand, each word can be decided on its own — and with the layout recorded per key, a run where the user switched layout by hand mid-word (`j,` + switch + `новлен`) is still read correctly instead of being broken by a fix that landed in the middle of it. Against: the wrong text stays on screen longer, the user keeps typing in the wrong layout, and the erase grows with the run.

**Gate:** only if the trace timings (`d058e50`: `timing:` and `timing fix:` lines, macOS) show fixes regularly losing the race to typing.

**Steps:** collect a week of timings; count boundaries where keys were held (`hold` lines) and how long; decide; if it goes ahead, the pause detection and per-word re-decision belong in the engine (`AutoRun` in `Core/Auto.swift`) so both platforms share them.

## Trigram models: what the wide set left out

32 languages have a model (`scripts/trigram/languages.tsv`); these do not, each for its own reason.

- **Arabic, Persian.** The Arabic layout has a key that types two letters (لا), and the lists carry vowel marks `gen.py` drops; the same right-to-left question.
- **Armenian.** No FrequencyWords list; an OPUS one would do. The macOS layout follows QWERTY by sound, so expect a margin like Georgian's.
- **Serbian, Macedonian.** The Latin and the Cyrillic Serbian layout both report `sr`, so one model file cannot serve both; the lookup needs the script in the key first.
- **Cyrillic layouts that follow QWERTY by sound.** The margin is per script, and Cyrillic has none: measured against English at 0.5, Russian – QWERTY converts 0.27 % / 0.18 % of right words (the standard layout 0.03 %), Bulgarian – QWERTY 0.17 % / 0.20 %; at 0.9 both are under 0.1 % with 78–88 % fixed. Needs a margin per layout, or a way to tell such a layout from its keys.
- **Same-script pairs with the new models.** The experimental "between similar layouts" option is now offered for ru + bg, ru + be, en + it and so on (`hasSimilarLayouts`), at the default margin 1.5 that was never measured for them.
- **Size.** `Resources/trigram` is 4.2 MB of text, more than the rest of the app. A binary format, or fewer decimals, if the download size matters.
- **A key that types punctuation ends the word.** When a letter of the intended word sits on a key that is punctuation on the current layout, `AutoRun` starts a new word there, so the keys before it stay as typed: English on Hebrew 7.0 % of words ("what" → "׳hat", w is ׳), Icelandic on Russian 8.6 % (þ is "."), Lithuanian 3.4 %, Croatian 2.0 %, Slovenian 1.6 %, Kazakh on English 1.5 %, Hungarian 1.1 % (`calibrate.swift`, column "wrong"). `mapsToOtherScript` counts such a key as word material only toward a non-Latin layout, on purpose (German ö on ";"); it needs a rule that tells "׳ישא" from a word after real punctuation.
- **A word that changes script at a hyphen.** "facebook-ში", "ב-google", "google-а" typed with a layout switch at the hyphen can go through the mixed-word branch of `decideAutoTarget` and be rewritten ("ב-google" → "c-google"); Hebrew does it today, the other models are kept from it by the Latin words in their lists. Leave a word alone when its scripts meet at a connector.
- **The system dictionary on Windows.** The voting rule's quality (HISTORY) was measured on macOS dictionaries only; on Windows only its cost is measured. The quality run needs the dictionaries of the ten comparison languages and Russian in the VM (`calibrate.swift` with the Windows checker in place of `NSSpellChecker`; installing them over SSH is refused, "Access is denied", so through Settings → Dictionaries… or Windows Settings). Not checked either: whether the Windows Spell Checking API can report a language as supported and then pass any text, whether it passes any all-capitals string as `NSSpellChecker` does, whether a running process sees a dictionary installed meanwhile, and which languages with a "Basic typing" feature have no spelling dictionary in it; `e2e-win.ps1 -Spell` needs the "Basic typing" feature of Russian or Ukrainian installed in the VM. Lowercase abbreviations are still converted by mistake on both platforms ("мгу", "nba").
- **"º" and "ª" count as capitals.** `transliterate` re-cases by `Character.isUppercase`, true for both: Russian typed on the Portuguese layout comes out capitalised ("ºjhjij" → "Хорошо"), 3.7 % of words. The scalar's `properties.isUppercase` is false for them (not tried).

## Windows: check the typed word against the field before erasing it

The hotkey's typed word is what the hook saw, not what the field took. A classic edit control that checks Thai sequences drops some keys (a mark with no consonant under it), so the two differ; for now Windows refuses a typed word that holds a script's own mark (`hasScriptMark`, defined in `Core/Engine.swift`, called in `windows/main.swift`), which also refuses valid Thai words such as `ต่อ`.

**Why:** Thai typed on the Thai layout and meant as English works on macOS and by selection on Windows, but not as a typed word there.

**Steps:**
- Read the text before the caret through UI Automation (`TextPattern`, the range before the selection) and compare its tail with the typed word; erase only on a match, and by the field's count.
- Measure which controls drop keys: RichEdit does (e2e `-Thai`); EDIT, Chromium, WinUI are not measured.
- Then drop the `hasScriptMark` refusal where the check is available.

## Windows: a triple-clicked line counts as no selection

When UI Automation gives no text, Windows `readSelection` copies, and a copy that ends in a line break with no Chromium mark counts as "no selection": a line selected by triple click in such an app is ignored and the hotkey falls back to the typed word.

**Why:** the rule guards against editors that copy the whole line when nothing is selected. VS Code's `"isFromEmptySelection"` mark (Chromium custom data) is already read and decides first (`copiedFromEmptySelection`); the trailing-newline guess is the fallback for everything else.

**Steps:** also read the line-copy marks Scintilla (Notepad++) and Visual Studio put on the clipboard (`MSDEVLineSelect`, `VisualStudioEditorOperationsLineCutCopyClipboardTag`) and keep the newline guess only for apps with no mark; verify in Notepad++, VS Code and a plain editor in the VM.

## Windows package managers: winget, Scoop, Chocolatey

Today Windows users download the installer or portable exe from the release page. macOS has its own Homebrew tap; Windows has no equivalent yet.

**Why:** a one-line install and upgrade is what Windows users expect. Options, from the 2026-10-23 look:
- **winget** — in every Windows 10/11. Only through `microsoft/winget-pkgs` (free; a PR, the Microsoft CLA once, automated validation plus a moderator, hours to days; an unsigned exe may wait for manual review). No own-repo source short of hosting a REST service. Gives no signature: the manifest pins the GitHub URL and SHA-256. Whether an install through winget skips the SmartScreen prompt for the unsigned exe is unverified.
- **Scoop** — the brew-tap equivalent: an own bucket repo of JSON manifests, no review, per-user, no admin. Smaller audience.
- **Chocolatey** — community repo with the slowest moderation (validator, test VM, VirusTotal, a human; days to weeks for the first versions). Runs elevated, which fits our per-user installer badly (an elevation under another admin account installs into that account's profile).

**Steps:** winget first — the first manifest with `wingetcreate new` (x64 + arm64 installer URLs; Inno Setup and its silent switches are detected), tried locally with `winget install --manifest` in the VM (SmartScreen question answered there), then the PR; afterwards a CI step on `v*` tags (`vedantmgoyal9/winget-releaser`, a token for the `winget-pkgs` fork as a secret) opens the update PRs. Scoop next if wanted (bucket repo + `autoupdate`, or a CI push like the tap's). Chocolatey last. Signing (a paid certificate or Azure Trusted Signing) is a separate track and helps every channel.

## Typo repair in the right layout ("чтото" → "что-то")

The spell-check option repairs no typos: the repair of a wrong-layout word (`spellRepairedTarget`, `repairedSpelling`, `isOneEdit`, the platforms' suggestion calls) was removed with the voting rule (HISTORY) and is in git before that commit. A word typed in the right layout with a typo is left alone. Measured 2026-11-25: `NSSpellChecker` (language `ru`) marks "чтото", "ктото", "какойто" misspelled and lists "что-то" / "кто-то" / "какой-то" first among its guesses; for "приввет" it does not guess "привет" at all, so an own doubled-letter / swap step is necessary.

**Why:** the system dictionary is the allowed exception to "no word list"; the spell check, retype in place and learning by revert exist; the candidate search and the suggestion calls have to be restored from git.

**Steps:**
- New branch in `autoDecision` (`Core/Learned.swift`): word in the current layout, `spellOverrideMinLetters`+ letters, not capitalized, misspelled in its script → a repair candidate → retype in the same layout, no input-source switch.
- The candidate search: no `allSatisfy(\.isLetter)` filter (hyphenated forms), and accept the first guess that is one edit away instead of demanding a single candidate ("чтото" has four guesses, one within one edit).
- Separate setting, default off, key in every `Resources/<lang>.lproj/Localizable.strings`; both apps read it.
- Tests in `Tests/ReLayoutCoreTests/`: "чтото" → "что-то", "ктото" → "кто-то", a correctly spelled word untouched, a capitalized word untouched.
- Check the Windows spell checker's guesses for the same words (depends on an installed Russian language pack); the feature may be macOS-only at first.
- Risk to weigh before shipping: this duplicates the OS autocorrect; false positives on slang and names: the removed repair turned lowercase names into other words ("минск" → "финск", "урал" → "урла"), so names need a gate of their own.
