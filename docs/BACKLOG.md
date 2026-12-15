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

**Gate:** only if the trace timings (`d058e50`: `timing:` and `timing fix:` lines, macOS) show fixes regularly losing the race to typing. If the long stalls are rare and come from the spell checker's guesses, cap those first (Windows already has a 50 ms suggestion budget) and drop this item.

**Steps:** collect a week of timings; count boundaries where keys were held (`hold` lines) and how long; decide; if it goes ahead, the pause detection and per-word re-decision belong in the engine (`AutoRun` in `Core/Auto.swift`) so both platforms share them.

## Dead keys: letters typed with two keystrokes

The engine takes every character for one keystroke, so a letter typed through a dead key ("ó" is ´ then o) converts wrong. It breaks languages that already ship a model (es, pt, fr) and blocks Greek, where nearly every word has an accent.

**Why:** measured 2026-12-15 with `Core/` over the macOS layouts (Russian or ABC to the target). Words without a dead key (`trabajo`, `für`) convert and auto-correct fine.
- The hotkey gives `habitaci´on`, `n~ao`, `m^eme`, "καλημ΄ερα"; auto-correct fixes none of the accented es/pt/fr words tried.
- Back from Greek, "καλημέρα" gives `kalhm⁄ra` instead of `kalhm;era`: "έ" is found on its Option key.
- Typed on its own layout, "habitación" is held as `habitaci´on`, one character longer than on screen, so by the code the hotkey would erase one character too many (not tried in the app); on Greek the word is cut to "ερα".

**Design:** each character carries a list of keystrokes instead of one: `h` → [H], `ó` → [´, O].
- The list belongs to the character, not to the word: `Core/` slices words by character (trailing punctuation, the half typed before a layout switch), and the erase counts characters on screen ("habitación" is 11 keystrokes, 10 characters).
- Conversion has two stages: flatten the characters into one keystroke sequence, then compose the target layout's characters from it. The character count may change: `ó` → [´, O] → "эщ" toward Russian, and "эщ" → [´, O] → `ó` back.
- Selected text has no recorded keys, so the layout tables hold sequences too: character → keystrokes, and (dead key, base key) → character.
- Thai: a mark that joins the Character before it now drops that Character's key, and it converts by the reverse map; with a list both keys can stay, which probably removes the special case (the Thai tests decide).

**Steps:**
1. Windows first, the riskiest part: find how to sample (dead key, base key) → letter. `WinLayout.build` skips dead keys (`ToUnicodeEx` < 0), and its no-state-change flag may rule out a second call that composes; the fallback is to compose the returned accent with the base letter through Unicode. macOS is checked: `UCKeyTranslate` without the no-dead-keys option returns the state, and the next key composes (mask the state with `0xFFFF`, the high half is not zero afterwards).
2. `Core/Engine.swift`: `layoutTables` also takes the pairs; `transliterate` does the two stages above. For a letter the dead-key pair wins over an Option key. An accent with no letter to join stays as typed.
3. `AutoRun` in `Core/Auto.swift`: the keystroke lists, and a pending dead key, which has no character yet and joins the next letter; decide what Backspace, a space, a layout switch and a word boundary do to it. This reopens the Thai decision (one key per Character, HISTORY "Thai layout: PR #5").
4. Word material: a key that is a dead key on another enabled layout must not end the word (`;` in `kalhm;era`), while `word;` followed by a space stays punctuation.
5. Tests in `Tests/ReLayoutCoreTests/` from the words above, both directions; e2e with a Spanish or Greek layout on both platforms, including text before the word that must survive the erase.

## Wide trigram model set

Generate trigram models for ~40–60 languages of any alphabetic script (Latin, Cyrillic, Greek, Hebrew, Armenian, Georgian, Arabic) from the Hermit Dave *FrequencyWords* corpus and commit them to `Resources/trigram/`, so auto-mode works for far more language pairs than the current 8 (`de en es fr pl pt ru uk`).

**Why low-cost:** the engine compares scripts (`Core/Script.swift`), so a pair such as Georgian ↔ English needs a model file, not a new rule; both apps load `trigram/<lang>.txt` lazily per enabled language, and both build scripts copy the whole folder. The task is a generation script, the model files, the threshold check and a docs note.

**Steps:**
1. Pilot with one new script, Georgian (corpus `ka_50k.txt`; no dead keys on the macOS layout, left to right, words split by spaces): build `ka.txt` with `gen.py`, add the Georgian key rows and a held-out word list to `calibrate.py` (its layouts are hardcoded: ru, uk, de, fr, es), and see whether the shared thresholds hold for ka ↔ en. Add an engine test for the pair. Go wide only if they do; otherwise per-script thresholds come first.
2. Write `scripts/trigram/build-all.sh`: a curated language list + alias map (e.g. macOS `nb` → FrequencyWords corpus `no`), download corpora to the gitignored `scripts/trigram/corpora/` (prefer `<code>_50k.txt`, fall back to `_full.txt`), run `gen.py` per language → `Resources/trigram/<lang>.txt`, skip-and-warn on a missing corpus, print a summary. Leave the shipped 8 as they are: `uk` is built from a filtered list (`Resources/trigram/NOTICE`).
3. Run it; sanity-check output format vs `ru.txt` (`# …` comment, `floor <n>`, sorted `trigram <logprob>` lines).
4. `swift test` + `./scripts/build.sh`; confirm the `.app` bundles the full `Contents/Resources/trigram/` set.
5. Update the language list in README's Auto-correct section and `NOTICE`.

**Caveats:**
- Auto-mode is **cross-script only** by default (same-script ru ↔ uk is an experimental opt-in, `autoSameScript`): Latin ↔ Latin pairs never auto-fire. Latin models serve as cross-script targets and as the check that a word is junk in its own language.
- The thresholds in `Core/Auto.swift` (`autoGarbage`, `autoMargin`, `autoPlausible`, `autoPunctPlausible`) are tuned for ru/uk ↔ en only; scripts with short words or no vowels (Hebrew, Arabic) are the likeliest to miss them.
- Out of scope: scripts that write vowels or tones as combining marks (Devanagari and other Indic scripts, Thai). `gen.py` keeps only words made of letters (category `L`), so it would drop most of their words; Thai also has no spaces between words, so there is no word boundary to fix at.
- Greek waits for "Dead keys: letters typed with two keystrokes" above, and so does any language whose layout types common letters through a dead key.
- Right-to-left text (Hebrew, Arabic) has never been tried with the erase-and-type fix.
- Size: 8 models take 916 KB, so 40–60 take about 5–7 MB in the repo and the app. At that size a compact binary model format is worth weighing.

## Windows: check the typed word against the field before erasing it

The hotkey's typed word is what the hook saw, not what the field took. A classic edit control that checks Thai sequences drops some keys (a mark with no consonant under it), so the two differ; for now Windows refuses a typed word that holds a script's own mark (`hasScriptMark` in `windows/main.swift`), which also refuses valid Thai words such as `ต่อ`.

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

**Steps:** winget first — the first manifest with `wingetcreate new` (x64 + arm64 installer URLs; Inno Setup and its silent switches are detected), tried locally with `winget install --manifest` in the VM (SmartScreen question answered there), then the PR; afterwards a CI step on `v*` tags (`vedantmgoyal9/winget-releaser`, a token for the `winget-pkgs` fork as a secret) opens the update PRs. Scoop next if wanted (bucket repo + `autoupdate`, or a CI push like the tap's). Chocolatey last. Signing (SignPath Foundation for open source, or Azure Trusted Signing) is a separate track and helps every channel.

## Typo repair in the right layout ("чтото" → "что-то")

The spell-check option today repairs one-letter typos only in words typed in the wrong layout (`spellRepairedTarget` in `Core/Auto.swift`). A word typed in the right layout with a typo is left alone. Measured 2026-11-25: `NSSpellChecker` (language `ru`) marks "чтото", "ктото", "какойто" misspelled and lists "что-то" / "кто-то" / "какой-то" first among its guesses; for "приввет" it does not guess "привет" at all, so the own doubled-letter / swap step in `repairedSpelling` stays necessary.

**Why:** the system dictionary is the allowed exception to "no word list"; the plumbing (spell check, guesses, retype in place, learning by revert) already exists, so the feature is a Core branch plus a setting, not a new subsystem.

**Steps:**
- New branch in `autoDecision` (`Core/Learned.swift`): word in the current layout, `spellOverrideMinLetters`+ letters, not capitalized, misspelled in its script → `repairedSpelling` candidate → retype in the same layout, no input-source switch.
- `repairedSpelling`: drop the `allSatisfy(\.isLetter)` filter for this path (hyphenated forms) and accept the first guess that is one edit away instead of demanding a single candidate ("чтото" has four guesses, one within one edit).
- Separate setting, default off, key in every `Resources/<lang>.lproj/Localizable.strings`; both apps read it.
- Tests in `Tests/ReLayoutCoreTests/`: "чтото" → "что-то", "ктото" → "кто-то", a correctly spelled word untouched, a capitalized word untouched.
- Check the Windows spell checker's guesses for the same words (depends on an installed Russian language pack); the feature may be macOS-only at first.
- Risk to weigh before shipping: this duplicates the OS autocorrect; false positives on slang and names are limited by the existing gates (length, single one-edit candidate, `RevertWatch`).

## macOS: warm the spell checker up at launch

With the spell-check option on, the first word after launch waits for `NSSpellChecker` to load its dictionaries: in the dev trace of 2026-12-12 the first decision took 981 ms, 944 of them in two spell checks; later words took 5 ms median, 62 ms p90. Windows already warms its checkers on a thread of their own (`warmSpellCheckers` in `windows/WinAuto.swift`); macOS does not.

**Why:** a first fix that lands a second late reads as a glitch, and the user may revert it, which then learns the word as kept (that very first word was reverted). Owner: not felt in use yet, low priority.

**Steps:** when auto-correct with spell check is on (at launch and when the option is switched on), check one word per language of the enabled layouts' scripts (`scriptLanguages`) off the main thread; confirm in the trace that the first `timing:` line drops to the warm range.
