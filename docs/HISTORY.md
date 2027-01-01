# reLayout — History

Append-only chronology. Newest milestone on top. One block per coherent unit of work (not per commit). One line per paragraph or bullet — no hard wraps. Operational "where are we right now" lives in [`SNAPSHOT.md`](SNAPSHOT.md), not here.

---

## After v1.7.0 — the hotkey leaves a password field alone

- A check of the landing page against the release (a reviewer, read-only) found the sizes stale (2.5 and 3.5 MB; the v1.7.0 DMG is 5.27 MB, the Windows exe 4.69 MB), the Exceptions… button called "Apps…", and the promise "Secure text fields are always left alone, hotkey and auto-correct both" not backed by code: the hotkey path had no password-field check on either platform. Landing fixed in `a339494` (gh-pages).
- Typed for real in the macOS VM (`347b43a`): in an `NSSecureTextField` the hotkey changed nothing, selection or typed word — the system does not let the text be read or copied. In a field that reports the secure subrole without Secure Input the selection was converted (`ghbdtn` → `привет`); auto-correct already skipped such a field.
- Fix (`76a0a1f`): `hotkeyActivated` on macOS and `performRetype` on Windows return before anything is read or erased when the focused field is a password field. On Windows the two new scenarios (`5f16404`) passed before the fix too — an `ES_PASSWORD` edit gives up neither its selection nor its typed word — so there they were never red; the trace after the fix shows the new check firing.
- Review (one reviewer, by code): the check sits before every read (press-again, undo, clipboard probe, delayed modifier taps come after it) and leaves no state dirty. Its findings taken (`ec6098b`, `d4b0375`): the typed-word scenario passed for another reason (a tap right after hidden keys is dropped) and now waits 700 ms; a typed word in the marked field added; a trace line that could never print removed; README said the hotkey converts a selection under Secure Input and named a password field.
- Mutation, after the fix: the macOS check removed in a throwaway copy — the two scenarios in the marked field went red on their own assertion (`ghbdtn` → `привет`), the two in a real `NSSecureTextField` stayed green (the system protects it, not the check). On Windows the commit before the fix is the mutant and stays green: no scenario there proves the check, only the trace line does. The mutant run also failed "auto: keys typed during a fix land in the new layout" once (`свет акк`), a path the removed line is not on; not repeated.
- Left as is: the check fails open — an AX timeout (100 ms) on macOS or a control UI Automation cannot describe on Windows counts as not a password. No reproduction for either.
- Runs: macOS base pass 54 of 54 on `d4b0375` (an earlier try aborted on lost focus before the password scenarios); Windows base pass 47 of 47 on `5f16404` and on `76a0a1f`; `run-tests.sh` 61 passed.

## v1.7.0 — released; a Greek e2e pass, the helper process measured

- Bench run before the release on `06561de`, both VMs. macOS e2e: base 50, Thai 22, Spanish 18, French 19, Hebrew 10 scenarios, all exit 0; the first two base tries and the first Thai try failed while another session clicked in the same VM (its window on top), and passed alone. Windows e2e: base 45, spell 46, Thai 22, Spanish 17, French 19, all exit 0 on the first try.
- The Add button with a real Georgian Hunspell dictionary (`wooorm/dictionaries`, `ka`, 143 020 words) in the macOS VM: the pair is copied as `ka.aff`/`ka.dic`, the row reads "Needs a restart", and after Restart reLayout it reads "In use" at once (`asked=en,ru,uk,ka answering=en,ka,ru,uk`, first warm-up 263 ms); System Settings need not be reopened. A hand-made pair of 20 words read "Not answering" the day before; an earlier 20-word pair had worked, so the cause is not known.
- Killing `AppleSpell` and restarting the app at once dropped Ukrainian from one warm-up (`answering=en,ka,ru`). Forced condition, not repeated.
- A helper process for the spell checker was measured as a prototype and written to BACKLOG (`608bf31`): a process sees a new dictionary only when started after the copy and with `NSApplication`; the app's own binary as the helper counts as a second instance (`open` fails with -600, the app does not start next to an orphan), a nested bundle with its own id works; the timeout needs only a thread, as on Windows. Not in this release: the button stays (owner).
- Starting the macOS VM while the Mac was locked, on the owner's word that UTM always works: the restore failed again with "permission denied", the next start was a cold boot and the owner logged in to the guest.
- Docs against the code before the tag (`84286bb`): `resign-appcast` signs only with `SPARKLE_ED_PRIVATE_KEY_NEXT` and has no `key` input, the public key pairs with that secret, the warm-up also runs on the first key after 3 s.
- Greek e2e pass on macOS (`1c3d5d6`, `RELAYOUT_E2E_GREEK=1`, ABC + Greek): the release notes' example was wrong as first written and was then typed for real — auto-correct both ways, words typed right, the hotkey with its undo; 7 of 7 in the VM. The pass was never seen red.
- Release: notes for macOS and Windows (`61969ca`), tag `v1.7.0`, `main` pushed. The macOS `build` job was cancelled twice ("The job was not acquired by Runner of type hosted", macOS arm64 capacity) and passed on the third rerun; code and tag unchanged. Release with six files, both note sections in the body, one signed appcast item 1.7.0. The two landing commits were rebased onto the appcast commit `c1575dc` and pushed (`5d07b8e`, `d05e413`); the live page and the live appcast were read back.
- Cleanup: worktrees `dead-keys`, `dict-check`, `relayout-niche-promotion-97d6f7` removed; merged local branches `universal-build`, `dict-check`, `worktree-relayout-niche-promotion-97d6f7`, `chore/ci-hardening`, `dead-keys`, `e2e-french`, `hotkey-and-digits` deleted; `chore/guardrails-ci` (`ebf39c2`, redone as `337db6b` without the baseline) deleted by force; `universal-build` deleted on GitHub.
- Not verified: a Sparkle update from 1.6.0 on a live install, the released DMG and the Windows installers, the Windows dictionary install through UAC (promised in the notes), live conversion of Georgian words with the added dictionary, the Homebrew cask bump.

## 2026-12-31 — CLAUDE.md: e2e with behavior, layouts by enumeration, hints next to the switch

- Three rules from repeated corrections. «и не забудь юнит и e2e тесты»: CLAUDE.md asked only for a unit test, and the «ґ» case in auto mode had no e2e. Going through 268 real layouts disproved two premises of a refactoring brief that held on the test tables. «нельзя показывать в меню… иконка, скорее всего, будет скрыта»: a dictionary's state was shown only in a modal.

## After v1.6.0 — a dictionary added from the sheet (macOS); Hunspell and the pause before a call measured

- Checked before the tag, 2026-12-29. The warm-up after a pause works: on 12-28 it took 580 ms in the background at 10:37 and the first fix at 10:40 was decided in 61 ms. e2e from `2abbb9a`: macOS VM plain 50, Spanish 18, Thai, French and Hebrew passed, the plain pass only after the Georgian layout left in the VM was switched off (press-again cycled into it), Spanish failed "selection converts" once in three runs. Windows VM: `-Spell`, `-Thai`, `-Spanish` passed; plain failed "recorder: no Settings window" and `-French` failed "é on the 2 key" and "ç inside a word", and both passed when repeated, this time with no other VM running. Cause not looked for. Not checked: the Windows install through UAC and "Not answering".
- The macOS sheet said how to add a dictionary and not where to get one or what to call the files. `e0ebb1c` named the files; `cac230e` replaced the instruction with a button: a language with no dictionary gets Add…, the picked `.aff`/`.dic` pair is copied into `~/Library/Spelling` under the language code, nothing there is replaced, and the row asks for a restart. Modelled on LibreOffice, where a dictionary is an extension the user downloads and adds, followed by a restart. A link opens the LibreOffice dictionaries repository. Two review rounds: the sheet rebuilt its rows every 2 s and took the focus off the button, a stale lone file gave a message blaming the picked files, a linked file was copied as a link; all three fixed. Not seen in the running app: this Mac has a dictionary for both of its layouts, so the button does not show here.
- Hunspell against the system checkers, for Windows: numbers and the decision to stay with the system dictionaries are in BACKLOG (`095cbe7`).
- Why a spell check takes 3 ms (median) and 26 ms (one in ten) in the app's log when a word checked in a row takes 0.15 ms: the pause before the call. Measured on this Mac, ten calls per pause, median and worst. `NSSpellChecker`, English then Ukrainian: no pause 0.2 and 0.9 ms; after 5 s 2.7 ms (worst 6.5); after 20 s 10.9 ms (worst 124); after 60 s 14.7 ms (worst 172). Hunspell 1.7.6 in the same loop, the Ukrainian dictionary: no pause 0.01 ms; after 5 s 0.4 ms (worst 2.8); after 20 s 6.4 ms (worst 71); after 60 s 10.7 ms (worst 32); the Russian one 2 ms after 60 s. So the engine is not what makes a decision slow: auto-correct asks a dictionary only for a word it may convert, minutes apart, and by then either engine has gone cold. What goes cold was not established, and both programs were command-line ones, not the app.
- `1fdafcc`: the warm-up now starts on the first key after 3 s without typing, not 5 minutes, so a dictionary is warm by the time the word ends. The dev build's log, 2026-12-27…29 with 5 minutes against 12-29…31 with 3 s: a spell call 9.2 → 2.4 ms median and 32 → 5.4 ms for one in ten, a decision 30 → 11 ms median, decisions over 50 ms 20 of 54 → 0 of 23. Price: 194 background warm-ups in two days, 36 ms median, one of 1.1 s.
- Same log, two days: 18 auto fixes, 522 words left. The hotkey was pressed 11 times, every time for a word typed on the Ukrainian layout that was meant in Latin, 2–7 letters; three of them auto-correct had seen and left. One false fix of a three-letter Latin word, taken back by hand.
- The masked log could not say why those words were left: one line, `left (excluded/learned/no candidate/waits)`, stood for every reason, and the letters are masked because a terminal password is ordinary text to the system. Rather than log words, the engine now reports the reason: an optional `note` through the decision chain, written on macOS as a `why:` line (gate, trigram scores, language codes, the dictionary's answers). A test holds that no note carries the word. Review: 40 000 random words through the old chain and the new one gave the same decisions and the same dictionary calls; it found the privacy test reaching few branches, a score printed from the wrong language and a note calling a learned conversion the trigrams' — fixed, the fixes not reviewed again. Windows does not write the notes yet. Logging the words themselves under a flag, never in terminals, was discussed and left until the reasons prove not enough.

## After v1.6.0 — dictionaries warmed again after a pause (macOS)

- Measured on the dev build's log of 2026-12-23…27, 18 auto fixes: a word left alone is decided in about 2 ms, a fix with a loaded dictionary in 10–60 ms, and the first fix after a night in 590 and 718 ms, all of it inside the spell check. The warm-up ran only at launch, on a change of the layout set and on a mode switch.
- `31eaed8`: the first key after 5 minutes without typing starts the warm-up in the background; the pause is taken from the wall clock so that sleep counts. The 5 minutes are a guess: when the system unloads a dictionary was not looked up.
- Not verified: that the warm-up non-word wakes the service fully (the next morning's first fix in the log will show). Windows was neither measured nor changed.
- Seen in the same log, left as it is by the owner's word: an arrow key resets the typed word, so a word left with an arrow before its space is not converted.

## After v1.6.0 — docs and the landing page brought up to the dictionary work

- Docs audited against the code at `37ceeea` by a separate reviewer and fixed (`a4c9118`, merged `9891aef`). README's Privacy now names the system spell checker and the Windows Update download behind Install; the dictionary option is no longer called experimental; a script without a trigram model is converted by the dictionary's vote only, not left alone; Windows asks every dictionary it can open, and "Not answering" is shown but not required; reopening the app opens Settings on macOS only. The maps got `Core/Dictionaries.swift`, `WinSpell.swift`, `WinDictionaries.swift`, the Hebrew e2e pass and `-Spell`; BACKLOG's Windows-dictionary item is cut to what is left.
- Landing (`gh-pages`, `29abe1c`, local only, to be pushed with the release): on-device models for 32 languages and the system dictionaries' vote, left Shift as the default on both systems, left and right modifier keys apart.
- Not done: `docs/ADR.md` is 9858 characters and the project map's `manage_adr` refuses over 8000, so the map's copy is stale.
- Seen on the way, left alone: the "Between similar layouts" tooltip promises "yeit" → "zeit", and the reviewer's run of Core with the shipped en/de models left "yeit" alone and turned "zeit" typed on ABC into "yeit" (code unchanged since v1.6.0; not reproduced a second time). `scripts/trigram/layouts.swift` says it matches an id substring and matches whole ids.

## After v1.6.0 — the dictionaries window says what the program can use; a restart button on macOS

- Owner's ask: show what the system has and what the program sees and can use, check the install flow again, and add a restart button if a restart is really needed. Measured on macOS 27.3 with a probe: a process started before a Hunspell pair appears in `~/Library/Spelling` does not list it 36 s later, a process started after lists it at once. So macOS gets a Dictionaries sheet (engine `dictionaryCheck`: in use, not answering, needs a restart, none) with a Restart reLayout button shown only for the third state; Windows needs no restart, its window resets the checkers at opening and says "In use" or "Not answering" for an installed dictionary.
- Review, two rounds. First: the restart did not quit the app (a sheet refuses the app's termination, reproduced with a script; the sheet is ended first now), the cached sheet kept the old UI language, a dictionary installed outside the app read "Not answering" on Windows, a three-letter language never left "Needs a restart" (the macOS key was the id's first two letters), timers stacked on a quick reopen. Second: "no answer" read as "Not answering", the reset left the common languages cold, rows changed label during an install. The three fixes of the second round were not reviewed again.
- macOS VM, live: English, Russian, Ukrainian "In use", Georgian "No dictionary"; with a 20-word `ka` pair added, "Needs a restart" and the button; after the button a new process and Georgian "In use" (warm-up trace: asked and answering `en,ka,ru,uk`). Windows VM: the build passes, the window shows "In use" for the three installed dictionaries in both themes. Not exercised: "Not answering" and the install flow on Windows (every dictionary is installed there, and the UAC prompt cannot be pressed over SSH); the e2e passes were not run on this change.
- On the way: launching the running macOS app again opens Settings (the script in the VM needed a way in, and the menu-bar icon can be hidden). `build-windows.ps1` fails in a repository without an `origin` remote. Cmd+Q does nothing while a Settings sheet is open (same cause as the restart defect, on the base).

---

## After v1.6.0 — the dictionary work checked end to end and merged

- End-to-end passes from `960a34f`. macOS VM: plain, Thai, Spanish, French and Hebrew all passed. Windows VM: `-Spell`, `-Thai` and `-Spanish` passed; plain and `-French` each failed two scenarios while the macOS VM ran its passes next to them ("keys typed during a fix land in the new layout", "enter: word above the new line is fixed"; "é on the 2 key is fixed" and its undo) and passed when repeated alone. Whether the two French scenarios depend on timing was not established.
- `win-shots.sh` took the Settings, Per-app features, Learned and Dictionaries windows in both themes; the owner looks at them, the session could not read `dist/`.
- `wide-trigrams` merged into the local `main` (`77527c2`). Not exercised live: the dictionaries window's declined-UAC, failure and restart outcomes; the quality of the ten comparison languages on Windows (their dictionaries are not installed in the VM); the ja, ko, th and zh strings are unread by a speaker.

---

## After v1.6.0 — Windows: the Russian dictionary measured, the dictionaries window reviewed again

- With the Russian dictionary installed in the VM through the new window (English, Russian and Ukrainian answering, the ten comparison languages still without one), `calibrate.swift` with `relayout_spell_check`: "ru on en" 97.9 right / 0.0 wrong / 2.1 left / 0.00 false against 97.7 / 0.0 / 2.3 / 0.02 for the trigrams alone, "en on ru" 98.7 / 0.0 / 1.3 / 0.00 against 98.3 / 0.0 / 1.7 / 0.00. What the dictionary adds are short real words the trigrams leave ("куда", "туда", "суд", "рука"; "where", "city", "duty"). The directions between Russian and the ten languages move by 0.1 at most, as only the Russian side has a dictionary.
- Cost with three dictionaries: 390 104 calls, mean 0.055 ms, p99 0.125 ms, the slowest 7.0 ms, none without an answer; a word that asks makes 2.98 calls (6 at most) and takes 0.165 ms on average, 9.6 ms at most; the first call after 60 s of idling took 17 ms once.
- Review of the reworked window (third and last round): the window was 340 wide whatever the language, and a row reserves the widest state and the Install button, which left 35–75 units for the language name in German, Ukrainian, Japanese, Belarusian and Russian ("Ukrai…"); its width now follows the widest name, 340 to 560. An outcome that arrived while the window was closed was wiped at the next opening; the message is now cleared when the window closes with no install running. Unconfirmed and left: a reopening that races the end of an install can offer Install once more until the next opening; Enter held on Install moves focus to Done.
- Seen on the way: after a DISM install Windows Settings still offered "Download" for the feature and downloaded it again; `dism /Remove-Capability` then refused with 0x800f0825 (`CBS_E_CANNOT_REMOVE`, the base package "Superseded", `Language.OCR` installed next to it). The app reads the spell checker, not Settings, and showed the dictionary at once, without a restart. No removal is offered.

---

## After v1.6.0 — macOS: a dictionary the user adds is used

- macOS has no way to install a system dictionary from a program, so there is no Dictionaries window there. What it has: Hunspell files (`ka.aff`, `ka.dic`) copied into `~/Library/Spelling` are served by a second system service, OpenSpell (vendor "Open", shown as "(Library)" in System Settings → Keyboard → Spelling), enabled without a tick from the user, and `NSSpellChecker` lists the language and checks words by its code.
- Tried on a Mac with ABC, Ukrainian and Georgian QWERTY layouts and the MIT Georgian dictionary from `wooorm/dictionaries` (143 020 words): the dev build's warm-up asked en, uk, ru, ka and all four answered; "gamarjoba" and "madloba" typed on ABC became Georgian, a five-letter English word typed on the Georgian layout came back, with 3, 2 and 2 dictionary calls taking 44, 5.7 and 8.1 ms. No engine or app change was needed. The list of dictionaries is read once per run (`spellLanguages`), so one added later is used after a restart.
- A trap on the way: a bare command-line script (`swift file.swift`, no `NSApplication`) sees only Apple's 44 dictionaries, never the Library one, and so reported "not available" until the same check ran inside an application run loop. A run loop alone (two seconds of `RunLoop.current.run`) did not help; whether `calibrate.swift --spell`, which spins one without `NSApplication`, sees Library dictionaries was not checked.
- The warm-up trace now names the dictionaries asked and the ones that answered.

---

## After v1.6.0 — Windows: the dictionary's cost measured, a window that installs dictionaries

- The cost of the dictionary on Windows, measured in the VM (Windows 11 build 26300, `calibrate.swift` with `relayout_spell_check` in place of `NSSpellChecker`, the app's own 40 ms limit, English and Ukrainian dictionaries installed): 235 753 calls, mean 0.055 ms, p99 0.13 ms, the slowest 3.1 ms, none without an answer; per typed word that asks, 1.98 calls and 0.11 ms on average, 3.1 ms at most; the first call after 10, 60 and 180 s of idling 2.2–3.7 ms. Half of the typed words ask at all (118 923 of 239 128). The quality of the rule could not be measured there: the ten comparison languages and Russian have no dictionary in the VM, and `Add-WindowsCapability` over SSH answers "Access is denied".
- With only English and Ukrainian dictionaries the 20 directions come out as the trigrams alone, but for one word: "didn" typed on the Bulgarian layout is "асах", which the Ukrainian dictionary knows and the English one does not know "didn", so the dictionary's veto keeps it (the same corpus artefact as on macOS).
- Settings → **Dictionaries…** (Windows only; macOS has no such window: its dictionaries come with the system). A row per language of the installed layouts: installed, not installed, or "Windows has no dictionary" when the language is not in the table of "Basic typing" features (`windowsBasicTypingTags`, 123 locales as `Get-WindowsCapability -Online -Name "Language.Basic*"` lists them on build 26300). **Install**, a button in the row of a language whose dictionary is missing, runs `dism /Online /Add-Capability` for it in one elevated `cmd`, so one UAC prompt with Microsoft's own program in it and nothing of reLayout elevated; the window shows a marquee bar, re-reads the dictionaries every 3 s and at the end, and reports a declined prompt, a failure with its code, or a restart Windows asks for. The button is enabled with the spell-check option, and the option is now offered when a dictionary is there or installable, not only when one is there.
- From the review (three lenses and Codex): the DISM calls are chained with `&&`, so the exit code is that of the one that failed (with `&` a failure before a success read as success); a feature Windows installs without a dictionary appearing (the feature has spelling only "if available for the language") turns its row into "Windows has no dictionary" until the app restarts instead of offering the install forever; a locale without a feature of its own takes one of its script only ("sr-Latn-BA" took the Cyrillic one) and the language's home region first ("de-AT" took Swiss German); the state is asked through a factory of its own, off the UI thread, at every opening and every 3 s of an install, where the first version dropped the checkers auto-correct was using. Left as it is: DISM, elevated, works from a folder under the user's `%TEMP%` (a 2016 advisory describes a DLL planted there being loaded; not checked on a current Windows).
- After a look at the window in the VM: it is narrower (340), the states sit flush right, and Install moved from one button under the list into each row that needs it, installing that language alone. The marquee was set again at every 3 s refresh, which restarted its run; it is now set only when the install starts and ends. The room for the bar and the message was always there, leaving a gap above Done when nothing was being installed; the window now grows by it only during an install and while an outcome is shown. The option is named "Use system dictionaries" and lost its "(experimental)" mark (macOS shows the same string); the hints of the three modal windows and the three Settings tooltips were cut to about half in all 13 languages.
- Rejected: elevating reLayout itself to drive the DISM API with real progress (an unsigned program in the UAC prompt, and code of ours across the privilege boundary); `Install-Language` (installs the whole language); opening Windows Settings at the language page (no progress or status in our window). DISM documents several `/CapabilityName` only for removal, hence one `dism` per language inside one `cmd`.

---

## After v1.6.0 — the system dictionary votes next to the trigrams, typo repair removed

- The spell-check option has a new rule (`spellCheckedTarget`, both platforms): the dictionary and the trigrams each vote for a conversion, against it, or stay silent, and the word is converted when one is for it and the other is not against. Before, the dictionary could veto a conversion and convert a 4+-letter word that was junk to its own model; the trigrams had no say in the second case.
- Where it came from: on the ten languages with a working macOS dictionary (bg da fi hu it nb nl ro sv tr, 20 directions, 209 000 decisions) every disagreement was dumped with both votes and both scores. Trigrams leave the word and the dictionary wants it converted: the dictionary is right about 50 times in 51 ("ошо" → "jij", "жда" → "god": the typed word looks like the language and is not a word), and the cases where it is wrong are almost all ones where the conversion reads worse than the typed word ("сша" → "cif", "dna" → "втф"). Trigrams convert and the dictionary objects: even, and rare. So neither side overrides the other, and "the trigrams did not convert" was split into silent and against.
- Means over the 20 directions, right / wrong / left / false in percent of word frequency: trigrams alone 97.43 / 0.12 / 2.45 / 0.015; the option before 97.38 / 0.35 / 2.26 / 0.060; the voting rule 97.72 / 0.13 / 2.16 / 0.007 (`calibrate.swift --spell`, the same figures as the scratch tool that tried the rule). The dictionary deciding first gave 98.06 right at 0.029 false and was not taken: a spoiled right word costs more than a missed one.
- The dictionary is asked about the word as typed and with its first letter capitalized. A test on 1010 hand-picked proper nouns (ru and en: places, names, events, abbreviations) showed why: typed in lowercase, the option before made 5–23 % wrong fixes ("минск" → "финск", "италия" → "талия", "урал" → "урла"), the voting rule with the capitalized form none, with places fixed 94 / 100 % against 88 / 93 % for trigrams alone; without the capitalized form it fell back to 89 / 94. Asking the all-capitals form as well was measured and dropped: `NSSpellChecker` passes any string written that way, so the dictionary called everything a word (places back to 90 / 95).
- Typo repair inside a wrong-layout word is gone (`spellRepairedTarget`, `repairedSpelling`, `isOneEdit`, the `repaired` field of the decision, the suggestion calls of both platforms and `relayout_spell_suggest`): it was the source of the wrong fixes above, and the tooltip of the option lost its sentence in all 13 languages. The backlog item on typos in the right layout now says the candidate search has to come back from git.
- The letter floor of a dictionary conversion went from 4 to 3 (`spellOverrideMinLetters`): the rule of four was measured against the old gate, and three-letter words are 0.19 points of the fixes the dictionary proposes against 0.008 of false ones, before the trigrams object. Words in capitals are still left alone; typed in lowercase, abbreviations stay the weak spot for every variant ("мгу", "цум", "nba" converted by mistake: 3.7 / 4.4 % of the list, trigrams alone 3.7 / 7.8 %).
- The review of the rule asked for the trigrams' absolute gate on a dictionary conversion as well (`autoPlausible`, "junk never converts into lesser junk": "мвд" → "vdl", "ctx" → "сеч"). Measured and not taken: names are junk to the models, and the gate took places back from 94 / 100 % to 90 / 93 % and events from 96 / 97 to 88 / 95 for 0.0004 points of false fixes. What the review did change: the trigrams are asked before the dictionary, so the dictionary is asked only about a word whose conversion reads no worse than it does (the first version asked about every word, the rule before it about a quarter of them), and a layout of unknown language keeps every dictionary silent for its script.
- The Windows e2e pass `-Spell` has one scenario of its own instead of the two typo repairs: "herf" becomes "рука", a word the trigrams leave (0.45 of the 0.5 margin) and either a Russian or a Ukrainian dictionary knows.
- Not measured: Windows (its VM had no Russian or Ukrainian dictionary), text with capitals at sentence starts, multi-word names. The lists and the scratch tool are not in the repository.

---

## After v1.6.0 — trigram models for 24 more languages, a margin per script

- 32 models now (was 8): added be bg cs da el et fi he hr hu is it ka kk lt lv nb nl ro sk sl sq sv tr. `Resources/trigram` grew from 0.9 MB to 4.2 MB, the dev `.app` to 5.6 MB. Branch `wide-trigrams`.
- The pilot on Georgian found that FrequencyWords is not safe to take blind: its `ka` list is about 97 % Bulgarian subtitles in a broken encoding ("да", "не", "се" in Georgian letters, the real "და" is word 110), `is` has part of its ð þ ó ý read in the wrong code page (đ ū ķ ũ), `ro` has the cedilla ş ţ where the layouts type ș ț, `kk` is 1 555 words, `be` and `hy` are missing. So `gen.py` prints the share of tokens kept and the top words of every list, `--map` repairs letters, and be / kk / ka come from the OPUS `wikimedia` frequency lists (CC BY-SA 4.0, `NOTICE`).
- The first measurement was wrong in a way worth remembering: holding out every tenth word by rank holds out a few of the most frequent ones ("jij", "eye", "isn", "צודק"), each then junk to its own model, and by frequency weight they were most of the false conversions (Dutch 5.5 %). The shipped model has those words, so the test words are now the 2000 most frequent, kept in the model, plus every tenth of the rest, held out.
- The second was optimistic: `calibrate.py` compares scores and never looks at the text typed. The review ran the same words through the engine, and that became `calibrate.swift` (compiled with `Core/`, keys through `AutoRun` and the boundary decision, real macOS layouts from `layouts.swift`: plain, Shift, Option, dead keys). Numbers below are its, in percent of word frequency.
- Right words converted by mistake: 0.05 % at most on all 28 pairs (each language against English or Russian; ru ↔ en itself 0.03 % / 0.00 %). Wrong-layout words fixed right: 90–99.9 % for most pairs; he on en 95.4, en on he 83.0, el on en 87.7, en on el 90.8, ka on en 72.2, en on ka 80.1, ka ↔ ru 99.7 / 98.3.
- That needs `autoScriptMargins` (`Core/Auto.swift`): Greek 0.9, Hebrew 0.9, Georgian 1.1, taken when either layout of the pair has the script. At the shared 0.5 the score comparison gave he ↔ en 0.16 %, el ↔ en 0.12 %, ka ↔ en 0.55 % false. The cause is the pair, not the script: el ↔ ru and ka ↔ ru pass as they are, but the Greek and Georgian layouts follow QWERTY by sound, so "america" reads as "ამერიცა" and "santa" as "σαντα".
- Found by the review and fixed: a Georgian letter typed for a capital came out as Mtavruli ("saqarTvelo" → "საქარᲗველო": `transliterate` re-cased it, and the capital of "თ" is "Თ"), a quarter of Georgian words; the test had passed because it gave no keys. The layout's language was its first two letters, so Kabyle (`kab`) would have taken the Georgian model, Baybayin (`fil`) the Finnish one: now the whole first subtag, on both systems. `gen.py --script` keeps a word that is all in the language's script or all Latin. Own script only, the first version, made a word that changes script at a hyphen ("google-ის") junk to the model, and it got rewritten; no filter at all, the second, left Korean, Chinese, Arabic and Cyrillic words of the Wikipedia lists in the models (13 % of `ka.txt`, seen by the owner at the end of the file), harmless to the decision and dead weight.
- Known and left (BACKLOG): a key that types punctuation on the current layout ends the word, so the keys before it stay unfixed: en on he 7.0 % of words ("what" → "׳hat", w is ׳), is on ru 8.6 % (þ is "."), lt 3.4 %, hr 2.0 %, sl 1.6 %, kk on en 1.5 %, hu 1.1 %. The text was wrong before the fix too; nothing right is damaged.
- Left out: Arabic and Persian (a key that types two letters, right-to-left never tried with a fix), Armenian (no FrequencyWords list), Serbian and Macedonian (one `sr` code for the Latin and the Cyrillic layout), languages typed on another language's layout (Catalan on Spanish).
- Hebrew in a real field: a new e2e pass (`RELAYOUT_E2E_HEBREW=1`, ABC + Hebrew) types wrong-layout words after Hebrew and after Latin text, right words, the hotkey with its undo and a selection: 10/10 in the macOS VM. The Windows port builds in the VM with 32 models next to the exe.
- The system dictionary measured (`calibrate.swift --spell`, macOS dictionaries, held-out lowercase words): on the ten new languages with a working dictionary (bg da fi hu it nb nl ro sv tr) the option changes "right" by at most 0.3 points either way, adds about 0.2 % "wrong" (the typo repair moves a rightly converted word the dictionary lacks to a neighbour) and raises "false" from 0.00-0.05 % to 0.01-0.13 %. No gain to justify turning it on by default. Greek and Hebrew could not be measured: their dictionaries are not installed.
- A system dictionary that is listed but not installed is no longer asked (macOS). `NSSpellChecker.availableLanguages` on the development Mac lists el, he, cs, is, lt, sl, and `checkSpelling` finds no mistake in any text for them, so with "check spelling" on every conversion into such a language counted as a word: 0.45 % of rightly typed English was converted with a Greek layout enabled ("jesus", "america": lowercase names the English dictionary refuses) against 0.02 % with the option off. The warm-up already asks each dictionary about a non-word of its own script; `isWord` and `spellGuesses` now answer only for a dictionary that refused it (`spellAnswering`), with five more tries two seconds apart for one still loading. The warm-up also runs when the set of layouts changes. `calibrate.swift --spell` applies the same rule.
- A word is misspelled only when every enabled layout's language of that script has answered (`spelledRight`, both platforms). Review of the bullet above found that a silent dictionary left English to judge alone: with Czech and Russian layouts and no Czech dictionary, right conversions were "repaired" into English (jsme → asme, takže → take) and Czech on its own layout turned Cyrillic. Measured with `--spell`, "cs on ru" right / wrong / false: 84.0 / 9.1 / 0.52 before, 93.1 / 0.1 / 0.00 after, the same as with the option off; sl, lt, is likewise. The defect predates the bullet above for languages macOS does not list at all: "et on ru" 85.5 / 14.1 / 0.20 before, 99.9 / 0.0 / 0.00 after, "hr on ru" 86.5 / 10.8 / 0.28 before, 95.6 / 2.0 / 0.00 after. The common languages (ru, uk, en) that no layout is enabled for may stay silent. Test: `testSpellNeedsADictionaryOfTheLayoutsOwnLanguage`.
- Checks: `swift test` 230, `run-tests.sh` 61, `build.sh` with 32 models in the bundle; `testScriptsWithAWiderMargin` goes red on six assertions with the table emptied and on two with the Georgian re-casing back.

## After v1.6.0 — a one-modifier hotkey keeps its side on macOS

- The recorder saved left or right (`pressedModKeys`), the tap matched either: `modsFromCGFlags` dropped the side, on a wrong belief that `CGEventFlags` has no device bits (it has the same `NX_DEVICE*` bits). Settings showed "left ⇧ ×2" while the right Shift fired it too; Windows always went by side.
- Now as on Windows: one modifier by its side, a chord of several by kind (`tapKeys`). A synthetic event with a modifier but no side bit counts as the left key. Hotkeys recorded with the right key keep working with it; the default, left Shift ×2, no longer fires on the right Shift.
- Left and right of one modifier are two hotkeys now, so the retype and the toggle hotkey may use them both.
- Checks: `run-tests.sh` 61 on arm64 and x86_64, red on the old code for the side tests; e2e plain 50/50 on macOS 27.3.

## v1.6.0 — released; landing page and docs brought up to date

- Released 2026-12-20 (`6e6eb44`, tag `v1.6.0`) after a trial `build.yml` run without publishing: the first universal release with the trimmed Sparkle. The tag build passed on all jobs; the downloaded zip has both archs, minos 12.0, passes `spctl` as notarized Developer ID; cask `depends_on macos: :monterey`; the appcast item says min 12.0 with no hardware mark, so 1.6.0 also reaches macOS 13–15, where 1.5.0 did not open. Sizes: dmg 2.47 MB, zip 2.31 MB, Windows portable 3.55–3.67 MB.
- Landing page (`gh-pages` `2751ff7`…`91b0b83`): macOS 12+ and Intel, 2.5 MB, accents and the French digit row, Greek and Thai, the Secure Input hint, System Preferences on macOS 12. The hero demo grew from 3 to 7 scenes (UK→ES `рфишефсшєщт` → habitación, UK→FR `2сщду` → école, EN→EL, EN→TH), split by grapheme so a Thai tone mark stays on its letter, and the layout pairs became a strip that slides one pair per scene and jumps back unseen from a copy of the first.
- README: the demo GIF removed (owner: it showed one case and looked poor); the recording tools stay. A doc audit against the code (`871b2d0`) fixed ARCHITECTURE names that no longer exist (`TapCycle`, `tapPolluted`, `autoHeld`, `caretWord`), RELEASING's secret name (`SPARKLE_ED_PRIVATE_KEY_NEXT`; the old name made a fork's release fail), an ADR still at 1.3.x, SignPath in BACKLOG.
- Found on the way: Sparkle shows the newest item's notes only, so skipped versions' notes are never shown; its docs offer only `fullReleaseNotesLink`.

## After v1.5.0 — one macOS build for Intel and Apple silicon, from macOS 12

- Owner's reason: the app is small and light (17 MB of memory, no CPU when idle), so it suits second-hand Macs, and those are Intel. macOS 12 takes Macs from 2015, 13 from 2017 (Apple's lists). Lower than 12 is closed by Sparkle 2.10.
- One universal file, not two: a second download would save about 0.7 MB, and the appcast can mark an update "Apple silicon only" but has no mark for Intel, so two builds would need two feeds.
- The code needed no change for 12 except hiding "Open at login" there (`SMAppService` is 13+).
- Sparkle without headers and XPC services (its docs allow that outside a sandbox): the app is 5.8 MB, the zip 2.46 MB; 1.5.0, Apple silicon only, is 5.2 and 2.06. Other Sparkle languages stay, 0.24 MB in all.
- The update was tried in the macOS 27.3 VM with a test key and a local feed: a build with the whole Sparkle to a trimmed one, and a trimmed one to the next, where the trimmed Sparkle does the installing. Both installed, kept a valid signature and started.
- Real Intel, on GitHub (`e2e.yml` now runs `macos-15-intel` and `macos-26-intel` next to `macos-latest`): macOS 15.8.3 and 26.7.3, unit tests 55, plain 50 and French 19 on each, the universal file running its Intel half. An Intel macOS 12 cannot be had here: on Apple silicon it would be full emulation, slower than Rosetta and no more real.
- macOS 27.3 VM with the same build: plain 50, French 19.
- `e2e-win.ps1` ended a green run with the code of its last cleanup command (1), which GitHub took for a failure; it exits 0 now.
- macOS 12 VM (12.6.1, updated itself to 12.7.6 on the way): the release's two halves start (Intel under Rosetta); Sparkle updates from the whole Sparkle and from the trimmed one; e2e on both halves, plain 50, Spanish 18, French 19, Thai 22. The app built here, the tools never installed there.
- Two things of the e2e itself on 12: the menu's items are readable over Accessibility only while it is open, so the Secure Input check also reads the icon's tooltip; and the test could not bring Finder forward, so it steps back itself (`NSApp.hide`), which leaves no Finder window anywhere.
- An update check run from an SSH session on 12.6.1 never asked the feed; the same check in the GUI session did. Not followed further: the system updated in between.

## After v1.5.0 — macOS: releases needed macOS 26, not 13

- `build.sh` gave swiftc no `-target`, so the binary asked for the macOS of the machine that built it. The released 1.5.0 has `minos 26.0` (read from the installed app), while `Info.plist` and the cask promise 13: it does not open on 13–15. CI ran on a macOS 26 image for v1.3.14, v1.4.0, v1.4.3 and v1.5.0 (run logs); earlier releases not checked.
- Found by accident: the test VM went to macOS 27.3 with Command Line Tools 26.6, which take it for "macOS 28", and the VM refused the app built there (error -10825).
- The target is `LSMinimumSystemVersion` of `Info.plist` now. The code compiles for 13.0 with no errors or warnings; run on 13–15: not checked, no such machine here. The size is the same: 906,488 bytes for 26, 907,224 for 13.
- The same VM update added columns to the TCC table; `grant-tcc.sh` names the columns it fills.

## After v1.5.0 — Windows: AZERTY and QWERTZ letters; French e2e pass

- A French pass in both e2e harnesses (`RELAYOUT_E2E_FRENCH=1`, `-French`), because the digit row had only been measured on macOS tables. macOS passed at once, 16 of 16. Windows failed the same word in both runs: "акйт9йшы" stayed instead of "français", while "école", "déjà" and "été" came out right.
- Cause, as old as the Windows port: a key was its virtual key, and those move with the layout. The key left of W is VK_Q on Russian and VK_A on French, so A/Q, Z/W and M were swapped to and from AZERTY, Y/Z to and from QWERTZ, for the hotkey and auto-correct alike. Keys are scan codes now, as the key codes are on macOS.
- Also by place now: a key held while a fix switches the layout is read and sent with the virtual key of the new layout. Only the main block goes by place: numpad and media keys share scan codes with it ("/" with the key right of ".", Volume Up with B), so they get a code no layout has, and a key neither layout has keeps its character (the numpad "." after "ghbdtn" is a point, not "ю").
- Not caught before because the engine tests run on macOS key codes, and every Windows pass used layouts that agree on the letters (en, ru, uk, th, es).
- Review found the media keys (Volume Up would have typed a "b" into the run) and the numpad point before any release. Left, all older: a Ctrl+Alt+letter hotkey is matched by virtual key, so after a switch between QWERTY and AZERTY the same key is another letter; AltGr of a key held during a fix is lost ("@" on French comes out as "à").
- e2e on the final code, both VMs: Windows French 19 of 19 in three runs, Spanish 17, Thai 22, plain 45 of 45 twice; macOS French 19, plain 50, Spanish 18, Thai 22 on macOS 27.3. A plain Windows pass while the macOS VM was building lost 7 scenarios (a password answer took 19 s): the VMs may run together, but not during a build.

## After v1.5.0 — French letters on the digit row; two lost-input bugs

- AZERTY types é è ç à on 2 7 9 0. The conversion itself already read "2сщду" as "école", but the typed word broke at the digit, so auto-correct fixed the rest alone ("2cole") and the hotkey did the same. A digit now joins the word when its key types a letter on an enabled Latin layout.
- Measured through the real word run, French words from the system dictionary typed on Russian with French enabled, those with é è ç à: auto-correct 0 → 9222 of 10357, hotkey 0 → 10357 of 10357; words left half-converted 4271 → 0. Ordinary Russian and Ukrainian words: changed exactly as before (159 of 57633, 129 of 51732). Numbers with an ending or unit (5650 Russian, 4294 Ukrainian): none changed.
- The first version turned "2мг" into "évu": a word that starts with such a digit needs three letters. "élu", "ému" are not auto-corrected for that; the hotkey converts them.
- Review caught what French next to English does: "еуые2" (test2) became "testé", and "200шеуьы" (200items) was no longer fixed. `autoDecision` now reads such a word both ways, with the edge digits as letters and as a number, and takes the French one only by a margin, measured apart for a digit before (−0.25: "école", not "2cole") and after the word (+0.25: "test2" stays). With ru + en + fr: 8790 of 10357 fixed; English made French in 1.2% of made-up words with one digit glued in front and 0.4% behind, none with two digits in front.
- Second review round: the 2 of "32" is no é (a digit after one that is no letter belongs to its number, `AutoRun.inNumber`); an undone "200items" stays undone; no typo repair on these words (it dropped the digit); a two-letter word with a digit ("co2") is left alone when English is enabled.
- Third round: the repair's own edit (a doubled letter dropped) still lost a digit ("22дшеу" → "élite"); a word taught by hand ("clé") was held back by the two-letter rule; a Backspace or a point inside a number ended it ("1.2").
- Checks: `swift test` 228, `run-tests.sh` 55, every new rule broken once and caught. One old assertion was inverted on purpose: "2" next to a French layout is now part of a word. e2e, both VMs, three full runs, the last on the final code; all green but one Windows scenario once ("Shift never released", which also failed on v1.5.0): macOS plain 50 (with the quick second press), Spanish 18, Thai 22; Windows plain 45 twice a run, Spanish 17 (first word on a new layout), Thai 22. The French digit row itself has no e2e pass.
- Not auto-corrected: "été" (2е2) and "là" (д0), one letter among digits; the hotkey converts them.
- Left: a digit glued to a Russian word may read as French ("где2" → "ulté"), 14 of 38424 made-up cases, against 21 before in other cases of the same list.
- macOS: a second hotkey press during the first conversion was lost, because the conversion's own Backspaces counted as a key pressed inside the Shift tap. Marked events are ignored there; a key of the user's own cancels the tap also when the app holds it back during a fix, and a press made during a conversion does not take the word being converted.
- Windows: a numpad digit is never part of a word (its key is not in the sampled tables, so "20" would have read as "éà").
- Windows: the trigram model of a layout added while the app runs is asked for when a word starts, so the first word is corrected too; the e2e Spanish pass no longer types a throwaway word first.

## After v1.5.0 — letters typed with a dead key (ó, ñ, ê, έ)

- ó is ´ then o. The engine took every character for one key, so "habitación" came out as `habitaci´on`, auto-correct fixed no such word, and on its own layout the run held one character more than the screen. Both directions work now, for the hotkey and auto-correct.
- Design changed from the backlog's "list of keystrokes per character": a `KeyStroke` carries the dead key pressed before it (`key.after(dead)`). One stroke per character stays true, so nothing that slices words by index had to change. The Thai rule (a mark joins its letter, and that Character carries no key) stays as it is: those are two characters of text under one Character, not one composed letter.
- Windows, measured in the VM: the accent a dead key leaves waiting belongs to the whole session, not to a thread. A probe through `ToUnicodeEx` on one thread turned the next O of another into "ò" and left one waiting behind it, so sampling that way would land on the user's typing. The pairs come from the layout DLL's own table instead; checked against real composition for all 218 layouts (92 with dead keys, 8354 pairs): no difference.
- macOS: 176 of 266 layouts compose letters. Their single-key tables did not change, and no character lost its key. A layout builds in 1–2 ms for the usual ones, 9 ms at worst (105 ms before the pairs that compose nothing were dropped ahead of the sort).
- Real words from the system dictionaries, typed on Russian, fixed by auto-correct before and after, accented ones only: Spanish 274 → 5491 of 6661, Portuguese 420 → 5184 of 6071, French 1 → 538 of 11212 (most French accents sit on the digit row, a separate limit, see the backlog). Right words changed wrongly, over ten pairs of layouts (about 240,000 different words): 4 more than before, all rare ("кэшу" → "ríe").
- Review, two rounds. Caught: a word may end in an accent key ("всех" on French, "каноэ" on Spanish), and the Backspace that only cancels the waiting accent has to be counted; a pair must not outrank a Shift+Option key (Í on US is Ы on Ukrainian); the accent must not be composed on a layout switched to meanwhile.
- Two accents in a row drop the word: macOS types one and keeps the other waiting, Windows types both at once (seen in the VM). Dead keys pressed one after another to make one letter (Vietnamese, polytonic Greek) are not composed.
- Known and left: a macOS fix that hangs releases a held accent as text ("´o"); on layouts where accent and space type both (Canadian French) an accent released by a space is followed by one more character than the app knows, so nothing is erased across it.
- Tests: `swift test` 223, `run-tests.sh` 54 (the real system layouts included), 14 mutations of the new rules, each caught.
- Windows e2e in the VM with the Mac unlocked: Spanish 17 of 17 twice, Thai 22 of 22, plain 45, 44 and 43 of 45 in three runs, with different scenarios failing each time. The one lost in the 44 run ("Shift never released") failed on v1.5.0 too. With the Mac locked, macOS ran UTM at background priority (4 instead of 31), passes took several times longer, and v1.5.0 lost 7 and 9 scenarios where this branch lost 6 and 9: run e2e with the screen unlocked.
- Found by the Spanish pass, older than this work and left: on Windows a layout added while the app runs gets its trigram model in the background, asked for by the first word, so that one word is not auto-corrected (`trigram` in `WinAuto.swift`). The pass types a throwaway word first.
- macOS e2e in the VM: plain 49 of 49 four times, Spanish 18 of 18 twice, Thai 22 of 22. Getting there: Thai had stayed enabled in the VM, so in the plain pass the second press went on to Thai instead of undoing (3 failures); the Spanish pass pressed the hotkey twice with nothing in between.
- Found by that, older than this work and left: on macOS a second hotkey press sent while the first conversion is still being typed is lost. Measured in the VM, 8 tries each: v1.5.0 undid 1 of 8 (plain word) and 0 of 8 (accented), this branch 0 and 0; with a pause both undid 16 of 16.
- The last plain scenario brought Finder to the front with `open -a`, which opened a window that stayed; it activates Finder instead.
- `e2e-mac-vm.sh` starts a stopped VM and closes it afterwards; one that was open before the run stays open (owner's request). It refuses to start the VM while this Mac is locked: overnight that failed with "permission denied", the next start was a cold boot, and the saved session was gone.

## v1.5.0 released

- Tag `v1.5.0` on `1f0f45d` (notes `docs/release-notes/v1.5.0.md`, `-windows.md`); `main` pushed, `origin/main` = `1f0f45d`. Minor version: Thai layouts (PR #4–#6 by tomzt) and any mix of writing systems are new. Gate: `run-tests.sh` 45 passed, `swift test` 206 passed, e2e on both VMs (results in the block below).
- First release through the hardened CI, so `build` was run by hand on `main` before the tag, without publishing: green on macOS, Windows x64 (Swift 6.1) and arm64. The tag run is green too, `attach-windows` included (its first real run).
- Checked after: the Release has dmg, zip, setup and portable exe for x64 and arm64, both notes in the body; notarization accepted and stapled; the live feed serves 1.5.0, signed, with the macOS notes only; the Homebrew cask has 1.5.0 and the dmg's checksum.
- Docs synced before the tag: README says 13 UI languages.
- Not tested: the update from 1.4.3 through Sparkle by hand, the Windows installer on a clean machine, x64 Windows beyond the CI build.

## After v1.4.3 — Windows caught up with macOS: Shift+Enter, held modifiers, bare-letter hotkeys

- Found by comparing the two apps for rules that could move to `Core/`. Little was left to move; three places had drifted instead, all on Windows.
- Shift+Enter: the Enter fix typed its Return again without Shift (since `5bcf39e`, v1.3.0), so in a chat the message could be sent. Undo had the same fault on both platforms. The press-again record now carries a Shift+Return as U+2028 (`shiftReturn`), typed back as the real key.
- macOS undo after an Enter fix typed "\r" as text, not as a Return key: `"\r\n\t".contains("\r")` is false in Swift, where "\r\n" is one Character.
- Held modifiers: the auto fix and the Enter fix did not wait for them, and a Shift still down typed the fix in capitals ("СВЕТ " for "cdtn "). They wait now, as on macOS. Past ~1.2 s the word is left as typed. If a key or a click reached the app during the wait, the fix is dropped: its Backspaces would erase text at the new caret. `conversionMark` does not serve for that check, held keys bump it too, and fast typing would cancel fixes; `caretMayHaveMoved` counts only what went through.
- Ctrl shortcuts during a fix went into the gate as plain keys and came back as letters (Ctrl+V typed "v"). They are held in order now and replayed as shortcuts, and whatever follows one waits behind it. Rejected: letting them through, since Ctrl+A would overtake a held letter, which then replaces the whole field. Alt and Win shortcuts do go through.
- Hotkey recorder: a bare letter or Shift+letter could become the hotkey and then typed nowhere. Keys that type, edit or move the caret need Ctrl, Alt or Win; F-keys and Pause may stand alone (owner's choice; macOS still refuses bare F-keys).
- The list of languages and words for the spell-checker warm-up moved to Core (`spellWarmUp`); Windows now warms suggestions too, through one request of its own (`relayout_spell_warm`), since a cold check can outlast the 40 ms a normal call waits. The Settings question "is there a dictionary" waits for a running warm-up instead of reading "busy" as "no", and no longer runs on the hook thread, where it could hold every key for seconds.
- Measured on the way, why a word is now and then left unfixed in the Windows e2e, on the old code too: auto-correct does nothing until the password-field question is answered (by design), and UI Automation answered it in up to 2.5 s. The dev build's trace says so now (`password check: slow`), and `e2e-win.ps1 -Trace` prints what the app did.
- Results on the final code: macOS VM 50 passed, Thai 22; Windows VM plain 45 of 45 in two runs of three, Thai 22. The third lost two scenarios to one 1375 ms password answer: the word stayed unfixed, and its next appearance was then learned as `keep`. On the old code the scenarios for these bugs fail: 4 on macOS, 6 on Windows.
- The Windows VM has only the English dictionary: the two typo-repair scenarios of `-Spell` fail there on the old code too, and the warm-up of Russian and Ukrainian suggestions is not tested.
- Not done: macOS has the same moved-caret gap during its wait. The hotkey plan and its alternatives (about 15 equal lines in each app) are the one move to Core still worth making.

## After v1.4.3 — spell checker warmed up at launch (macOS)

- In the dev trace of 2026-12-12 the first word after launch waited 981 ms, 944 of them in two spell checks. `warmSpellChecker` now loads the dictionaries of the enabled layouts' languages on a background queue: at launch, and when auto-correct or the spell-check option is switched on. Windows already did this.
- The cold cost sits in the system's `AppleSpell` process, not in the app: with the dictionaries loaded there, a freshly started process gets its first check in 1–6 ms. So the wait shows after a login or when `AppleSpell` has been restarted, not at every launch.
- Measured on dictionaries not used before (a probe, one language per run): a cold check 3–38 ms, the first guesses another 12–66 ms. Warming with a check alone left the first guesses at 16–27 ms, so both are warmed. The main thread was never held for more than 2 ms meanwhile.
- The word is the first five letters of the layout by key code (engine `spellWarmUp`): a Latin word did not fully warm a Cyrillic dictionary (Bulgarian guesses still took 14.5 ms).
- `NSSpellChecker`'s header says nothing about threads. Checks and guesses from two threads at once for 8 s: 708 rounds on the main thread, no wrong answer, no crash.
- Warm-up time in the app, three languages (en, ru, uk), all of it off the main thread: 521 ms in the macOS VM with `AppleSpell` not running, 125 ms on the next launch there, 194 ms on the owner's Mac. macOS VM e2e on this change: 42 passed (it runs with the spell-check option off).

## After v1.4.3 — a key typed with Option under Secure Input is no tap of Option (macOS)

- Report: at some point typing "ы" (Option+S on Ukrainian-PC) in the Claude app began to fire the hotkey, a tap of left Option. Vivaldi, in the background, was holding macOS Secure Input (`kCGSSessionSecureInputPID` in `ioreg`). The mode is system-wide and hides `keyDown` from event taps, but not `flagsChanged`, so Option+S reached the app as Option down, Option up.
- Vivaldi 8.3.4191.64 is the one at fault: it keeps the mode on when the user leaves it with the caret in a password field, also with reLayout and Bitwarden quit; Firefox, Chrome and Safari let go on the switch (owner's check), so it is Vivaldi's own, not Chromium's. Reported to Vivaldi 2026-12-19 as VB-134605. The holder macOS reports is not proof by itself: a separate process holding the mode was reported as the app in front (Claude, which had also started it).
- Reproduced in the macOS VM by a probe with a second process holding Secure Input: the tap gets two `flagsChanged` and no `keyDown`. What does count the hidden key is `CGEventSource.counterForEventType(.hidSystemState, .keyDown)`, refreshed every 0.5 s (measured on the owner's keyboard; 0–423 ms late in the VM). So under Secure Input a modifier tap waits 0.6 s and fires only if the counter has not moved since the press.
- Under Secure Input the hotkey converts only a selection: the typed word and the press-again record come from keys the app no longer sees. Before the fix the e2e turned "yjxm abc" into "yjxmночь".
- Rejected: reading the counter at the modifier's release (too early, the e2e stayed red). No modifier taps at all under Secure Input: Vivaldi can keep the mode on after a visit to a password field, and the hotkey was dead in every app until it let go.
- Rejected: polling `CGEventSource.keyState` while the modifier is held. It saw the hidden key 20 times of 20 with the VM's synthetic events and not once on a real keyboard (3 presses with keys typed inside); and a Tab released after the mode went on stayed "down", which cancelled every tap. The e2e cannot catch this: synthetic keys do reach `keyState`.
- The app says so: while Secure Input is held by an app that is no longer in front, the menu-bar icon is dimmed and the menu names the probable holder and what to do. Letting go for the other app is not possible: `DisableSecureEventInput` from a process that did not enable the mode returns -50 and changes nothing. The holder comes from the IORegistry (`IOConsoleUsers`). The first version (`0f5e713`) read `CGSessionCopyCurrentDictionary`, where the same key names the app in front, so the hint never showed.

## After v1.4.3 — layouts carry a Script, the engine works over any set of scripts (merged `a9d5946`)

- `LayoutMaps.isCyrillic` replaced by `script: Script` (ISO 15924, `Core/Script.swift`); every rule compares scripts. Two commits: a pure refactor (layouts carry the script, `isCyrillic` derived from it) and the behavior change for third scripts. Owner's answers to the design: open struct, not enum; behavior change as its own commit; mixed words generalized to any pair of enabled scripts.
- Layout script = majority script of the unmodified keys. Characterized before any change by a throwaway program over every installed layout: macOS 268 keylayouts, one Latin/Cyrillic flip (Ilya Birman's English typography layout: Cyrillic on Option only, was Cyrillic, now Latin); Windows 218 KLIDs, none. Scripts missing from the first table (Adlam, Rohingya, Mandaic, Baybayin, Meetei Mayek, Osage, Pahawh Hmong, Rejang, Ol Chiki, Wancho) were added; seven ancient-script Windows layouts (`000b0c00` and the like) stay `Zyyy`.
- Rules kept exact for Latin/Cyrillic by one generalization: a key that types a punctuation or digit on one layout and a letter on another counts as a letter only when the other layout's script is not Latin (Latin layouts keep accented letters on those keys: AZERTY é on "2", German ö on ";"). A word's script is a non-Latin one when it has any such letter, else Latin — the old Cyrillic priority. Only the enabled layouts' scripts count in a text (an Option-layer π in Latin text is no Greek word).
- An Opus review over old-vs-new harnesses on real layouts caught, before the merge: availability gated on trigram models (the spell-check override converts without one — Italian + Russian would lose auto-correct), digits and "." joining the typed word on a Cyrillic layout with AZERTY or German enabled, "в 2020 году" retyped as "d éàéà ujle" toward AZERTY, learning by revert watching a Thai retype with Thai listed first, and a stray π stopping the hotkey's switch-back. All fixed, each with a test that fails on the old line.
- Changes for Latin/Cyrillic users: the Birman English layout above; a connector char ("-") typed at the start of a word no longer joins the typed-word run; a key that types µ ª Ω and the like on another Latin layout no longer joins it either.
- Third scripts: with en + ru + th the hotkey from Latin picks between ru and th by the usual rules; Thai text typed before switching to Latin converts back on the hotkey; ru + th shows auto-correct available (it was already, as "Latin side"), en + th does too now, though nothing fires without a Thai model or dictionary.
- Verified at the final commit: `swift test` 204, `run-tests.sh` 45, `build.sh`; mutations of each new rule, each caught; macOS VM e2e 35/35 and Thai 22/22; Windows VM build, e2e plain and Thai all passed. Before the review fixes the Windows plain pass lost its first scenario once (the cold-VM first-word flake) and passed twice right after.
- Performance against v1.4.3, both apps under this branch's e2e harness, debug builds, three interleaved runs each. macOS VM (`RELAYOUT_E2E_PERF=15`): word fix median 76 / 76 / 79 ms for v1.4.3 vs 78 / 74 / 79 for the branch, 14/15 fixed in every run; engine decide per word (debug trace, first cold word left out, 177 words) median 0.60 vs 0.50 ms, p90 2.2 vs 0.9, max 13.4 vs 3.2; cold first word 51–73 vs 35–229 ms (one outlier); RSS 53.5–53.6 vs 53.6–53.7 MB. Windows VM (plain e2e, wrapped, process sampled): all passed in every run; app CPU 0.69 / 0.70 / 0.77 s vs 0.38 / 0.66 / 0.94; working set 27.6–27.8 vs 27.7–27.9 MB; no hook over 100 ms in either. No regression; the branch's decide is a little faster, within the noise of a VM.

## After v1.4.3 — isCyrillic → Script designed, not started

- The engine knows two scripts only: `LayoutMaps.isCyrillic`, about 55 sites in `Core/`, 16 in the apps, 83 in tests; a Thai layout counts as the Latin side, fallback languages are fixed (ru+uk / en). The owner wants an arbitrary set of scripts. Draft (open `Script` with ISO 15924 codes, layout script = majority of base-layer letters, characterization of every keylayout/KLID first, third-script behavior change in its own commit) handed to session `local_691b66e0-58ae-4eb5-b7b6-5cf2aab6ced7`; three questions to the owner open there. Thai auto-correct is not the aim: Thai has no spaces between words; the Thai→English direction would be feasible with a `th` model.
- Moving trigram models out of the bundle was weighed and not taken: they already load lazily per enabled language; 916 KB of a 2.2 MB app, ~400 KB gzipped. Worth revisiting only with many more languages; a compact binary model format would give most of the gain without a network path.

## After v1.4.3 — Thai hotkey checked in TextEdit, Safari and Chrome

- A one-off probe (scratch, not in the repo) typed the Thai pass's hotkey scenarios into other apps in the macOS VM (ABC + Kedmanee, dev build at `2f20675`) and read the field over Accessibility: TextEdit, Safari `<textarea>`, Chrome `<textarea>` 16/16 each. None drops a leading mark the way Windows RichEdit does. Chrome was installed in the VM for it (Google LLC signature verified). The probe's own pitfall: a process without a run loop reads a stale current input source from TIS.

## After v1.4.3 — other Thai layouts checked once, not kept in e2e

- The Thai e2e pass was run once per Thai key map the OS ships, each alone with Latin, through a temporary `ThaiLayout` list in both harnesses: macOS Kedmanee, Pattachote and Thai-QWERTY (phonetic; its tone marks are on `'` and `[`), Windows Kedmanee and Pattachote (`0001041E`; no Thai-QWERTY on Windows). macOS 64/64, Windows 43/43, green on the first run and again after review fixes; no app change needed: the engine reads every layout from what the OS samples, and its mark rules go by Unicode category, not by layout. The pass went back to Kedmanee alone (owner's call): the other layouts add run time and found nothing.

## After v1.4.3 — e2e hardened before the Thai release

- Both harnesses gained the same scenarios: Backspace inside a word before the fix and before the hotkey, a capitalised word, a word in capitals left alone, a punctuation key inside a word and after it (`!`: Shift+/ gives `,` only on the PC layouts, `?` on Apple's Russian), a short word riding with the next one, a phrase, the hotkey on a word after text and its undo (text before the word must survive), no undo after a click, learning by revert (a fix erased and its word retyped on Latin stays kept, then and after a reset). macOS also got what only Windows had: a password field — twice: an `NSSecureTextField`, where the system's secure input hides the keys from the app, and a text view that only reports the `AXSecureTextField` subrole, where the keys reach the app and only its own `focusedIsSecureField` check keeps the word, the auto-correct on/off hotkey as a tap of Right Control (written by `e2e.sh`), the three-layout cycle as its own scenario when the main Cyrillic layout is Russian (with Ukrainian main the existing press-again check already is that cycle).
- Thai pass, both platforms: a word ending in a mark, two marks in a row, Backspace on a mark then hotkey and undo, a word with no mark typed on Thai, a word and its space, Latin and Thai selections with press-again; the typed-word ones with `ab ` before the word so a Backspace too many shows. Windows: the typed word with a mark is refused and the same word converts as a selection; macOS: a mark-first selection converts. Thai keys checked against the Kedmanee layout, consistent with the measured `9jv` → `ต่อ` and `hello` → `้ำสสน`.
- Two harness traps found on macOS: a click while Control is held is a Control-click, which opens the context menu and swallows the typing after it (the harness's mouse events now carry no flags); `defaults write -array 62` stores the string "62", and the app reads the chord as `[Int]`, so the hotkey was empty (`-array -integer`).
- Results (macOS VM with Ukrainian-PC as main Cyrillic, Windows VM ARM64 with en-US, ru, uk): macOS 35/35, macOS Thai 22/22, Windows 33/33, Windows Thai 22/22. macOS also ran with ABC + Russian alone and with Russian before Ukrainian-PC (the three-layout cycle then runs), each right after the layout change and 30 s later: all green. Windows normal also ran right after a Thai pass earlier in the work (33/33): the earlier 16/18 after Thai did not recur. The Windows run deadline went from 180 to 360 s for the longer pass.
- Mutations, each run once and reverted: `typedUnits` erasing per Character — macOS Thai 9 failed; `hasScriptMark` always false — Windows Thai 3 failed (the refused word erased `ab` and became `hello`); `RevertWatch.reverted` always false — macOS normal 2 failed (the learning scenarios); `focusedIsSecureField` always false — macOS normal 1 failed (the subrole field; the `NSSecureTextField` one stayed green, as expected).
- Decision: the Thai pass stays separate, not folded into one run on more layouts. With two layouts the second press undoes, with three it types the next reading, so a three-layout run does not cover the two-layout one; the Thai pass is the only e2e run on two layouts. A third pass on Latin + Cyrillic + Thai was offered and not taken. Reasons in `docs/ARCHITECTURE.md` (Why two e2e passes).
- Unexplained, once each: the first ABC + Russian run had 26 failures and the first Russian-first run 1. The app's log shows its event tap disabled by timeout at the run's start and a 6 s gap between two harness clicks; typed keys reached the harness window late, after the next scenario had already reset the field. Re-runs under the same conditions, including right after the layout change, were green. The harness now prints `SLOW  main thread` when a hop to its main thread takes over 300 ms, so the next such run tells a stalled harness from an app fault.

## After v1.4.3 — Thai layout: PR #5 by tomzt, reworked on top

- Outside contribution (github.com/vladforfutdinov/reLayout/pull/5, with the Thai localization in #4). Both sat a month unseen: the owner's account was not watching its own repo, so GitHub mailed only mentions and CI. #4 merged on GitHub as is.
- #5 branched before `6c7f1d7` (typed word through the keys pressed) and merged without text conflicts, but no longer fit: a Thai mark typed as its own key joins the previous Character, while the run kept one key per keypress, so every later key shifted (ต ่ อ gave `9j`, not `9jv`). Its three commits are merged unchanged (`198c075`); the fixes sit on top on branch `thai-typed-word`.
- Decision: the run's keys stay one per Character (everything in `Core/` slices them that way); a Character built from several keys carries no key and converts by the reverse map. The alternative, keys per scalar everywhere, touched `Boundary`, `convertWrong`, `convertScriptRuns`, `planRetype` and both apps for the same result.
- Decision: Backspace counts go through one function, `typedUnits`. The PR counted unicode scalars, which over-erased emoji and decomposed Latin/Cyrillic after a retyped selection (press-again, undo). The rule was measured, not assumed: review counted presses of `NSTextView.deleteBackward` (and CoreFoundation's backward-deletion clusters agree). The mark decides, not the letter under it: a general combining mark (U+0300 block) or a Hangul jamo goes with its letter in one press, on Latin, Cyrillic, Armenian or Georgian alike; a script's own mark (Thai, Devanagari, Arabic, Hebrew) goes alone, even on a Latin letter. A first version keyed on the base letter's block and got both of those wrong. Chromium and Windows edit controls are not measured.
- Narrowed from the PR: a native digit is a decimal digit (`²` on the French Windows layout no longer joins a word); text of a third script is wrong-layout text only on a layout with no plain `a` on its base layer (ABC's Option-layer π was being retyped; Kana, Zhuyin and 2-Set Korean type a–z on Option, so "types no `a` at all" was too strict). Windows erase counts use `typedUnits` too; the PR had left them on Characters.
- Thai test fixture got its Shift layer from `UCKeyTranslate` on the real layout (the PR's digit test could not pass without it). On that layout Caps Lock types Latin; the app samples no Caps Lock layer.
- Thai e2e passes added for both platforms (the layout is enabled from the harness; no manual VM setup). macOS, NSTextView: 8 of 8 on the real layout, including undo over a mark and Backspace on a mark. Windows, RichEdit: found that the control checks Thai sequences and drops a mark with no consonant under it (`hello` typed on Thai lands as `สสน`, not `้ำสสน`), while the hook saw all five keys; the hotkey then erased five and ate two characters before the word. Decision (owner, 2026-12-08): on Windows a typed word holding a script's own mark is not taken as typed (`hasScriptMark`); checking the buffer against the field is in the backlog. Chromium and WinUI fields are not measured.
- The author agreed in the PR to the rework on top of his commits and sent the wording fix as #6.
- Gate on the branch head: `swift test` 189 passed, `run-tests.sh` 45 passed; mac VM e2e 15 passed (before the e2e and Windows-only commits), Thai pass 8 passed; Windows VM build ok, Thai pass 7 passed, usual pass 18 passed in three runs of four (one run right after a Thai pass left `ghbdtn` unfixed in two scenarios; not reproduced in two runs on their own, cause not found). Two review rounds (Opus) on the core fixes, each with mutants: all killed; the last core fix and the Windows refusal were not reviewed. Not tested with a real Thai layout by us: the author checks the dev build.

---

## After v1.4.3 — CI hardening

- Least privilege: every workflow grants `GITHUB_TOKEN` nothing at the top level (`permissions: {}`) or `contents: read`; `contents: write` sits only on the jobs that publish — the macOS `build` (creates the Release, pushes the appcast), `resign-appcast`'s one job, and a new `attach-windows`. `build-windows` used to hold the write token while choco installed 7-Zip and Inno Setup and the third-party `gha-setup-swift` ran; it now builds with `contents: read` and uploads artifacts, and `attach-windows` (ubuntu, `needs: build-windows`, runs even if one arch failed) downloads them and runs `gh release upload`. The macOS job keeps write: its only download is the hash-checked Sparkle tarball.
- `actions/checkout` (v5.1.0), `actions/upload-artifact` (v4.6.2) and `actions/download-artifact` (v4.3.0) pinned by commit SHA, same majors as before. `concurrency`: a release run of `build` is grouped by tag name (a tag push and a dispatch rebuild of the same tag wait for each other, never cancelled halfway), artifact-only dispatch runs stay ungrouped; `core` per pull request/ref, superseded runs cancelled. `timeout-minutes` on every job (build 60, build-windows 30, attach 10, core 20/30, e2e 30, resign 10). Three shellcheck findings in `build.yml`: the feed check no longer pipes `curl` into `grep -q` under pipefail (a race that could fail a good check), `generate_appcast` is found by a glob instead of `ls`, the keychain list keeps its deliberate split with a reasoned `shellcheck disable`.
- `guardrails` workflow (from the unpushed `chore/guardrails-ci` of 2026-10-24): `jactionlint` 2.3.0 and `agnix` 0.59.3 on `main` and pull requests. No baseline: jactionlint finds nothing after the fixes, so any new finding fails. agnix flagged CLAUDE.md's link to the gitignored `docs/SNAPSHOT.md` on a clean clone; the path is now plain code instead of a link.
- Reviewed by two reviewers (security; release path): no regression found, all pinned SHAs match their tags; their concurrency findings are fixed above. Not fixed, pre-existing: the gh-pages clones put the token in the remote URL (`pages/.git/config`, only repo code runs after), and a failed feed check or tap step after the Release exists skips `build-windows`.
- Verified locally: `jactionlint` exit 0 and `agnix` exit 0 (0 errors, 0 warnings) on a clean worktree of HEAD plus the change. Not run on GitHub yet; `attach-windows` runs first on the next tag.
- First run on GitHub: `core` green, `guardrails` red — agnix CC-HK-008: the committed `.claude/settings.json` ran `~/.claude/hooks/post-commit-history-drift.sh`, a script that exists only on the owner's Mac (local runs passed for that reason, clean worktree included). The hook moved to the gitignored per-clone `.claude/settings.local.json` and `.claude/settings.json` is gone; other clones and worktree sessions no longer run it. Reproduced and checked with agnix on a clean worktree under an empty `HOME`: 1 error before, 0 after.

## v1.4.3 released

- Tag `v1.4.3` on `59cc638` (notes `docs/release-notes/v1.4.3.md`, `-windows.md`); `main` pushed, `origin/main` = `59cc638`. Gate on `59cc638`: `run-tests.sh` 45 passed, `swift test` 172 passed. CI `build` (tag) and `core` green; release has dmg, zip, Windows setup + portable for x64 and arm64; `appcast.xml` on `gh-pages` serves 1.4.3 with the macOS notes.
- Docs synced before the tag (`b753d21`): ARCHITECTURE and CLAUDE.md say the hotkey's typed word and mixed-script words go through the pressed keys; the BACKLOG item is out.
- Article materials: "Дополнение: v1.4.3" in `~/Own/articles/drafts/relayout-part3-engine/materials.md` (the remainder of stroke conversion, the three e2e scenarios, the cold-VM e2e timing).
- Not hand-tested on either platform this time: unit, run-tests, mac e2e and the Windows VM build only.

## After v1.4.2 — the hotkey's typed word and mixed words through the keys pressed

- `6c7f1d7`: the two places left on the reverse map after `fae83ef` take the keys too. `AutoRun.hotkeyStrokes` gives the keys of `hotkeyTarget` (the word being typed, else the word before the spaces via `ended`; empty for a remembered text). `planRetype`, `fixMixedWord`, `bestConversion` and `convertScriptRuns` take `strokes:`; a run of a mixed word converts through its keys, which are the same whatever layout they were typed on. Both platforms pass the strokes with the typed word (the typed tuple carries them). Only a selection and pasted text still go by characters.
- Tests: `hotkeyStrokes` through typing, spaces and `remember`; `planRetype` with and without strokes on the ґ fixture, `convertScriptRuns` with a key the reverse map does not know; a mutant dropping the strokes in `planRetype` fails. e2e (`harness.swift`, Ukrainian-PC only): "ґґґ" typed then the hotkey → "```", "ґґґ" selected → "```", "ghj" + layout switch + "cnj " → "просто ". `swift test` 172, `run-tests.sh` 45; `e2e-mac-vm.sh` 15 PASS on the second run (the first run failed two early scenarios with the right text on the not-yet-switched layout — a cold VM); Windows VM: `swift test` 172, exe built.

## v1.4.2 released

- Tag `v1.4.2` on `f932eee` (notes `docs/release-notes/v1.4.2.md`, `-windows.md`); `main` pushed, `origin/main` = `f932eee`. Gate on `f932eee`: `run-tests.sh` 45 passed, `swift test` 170 passed. CI `build` (tag) and `core` green; release has dmg, zip, Windows setup + portable for x64 and arm64; `appcast.xml` on `gh-pages` serves 1.4.2 with the macOS notes.
- Docs synced before the tag (`9e2223c`): ARCHITECTURE's engine section (`layoutTables`, conversion through pressed keys, the fallback), the macOS tap line, `WinLayout`; CLAUDE.md's algorithm line and `AutoRun` description.
- Article materials: "Дополнение: v1.4.2" in `~/Own/articles/drafts/relayout-part3-engine/materials.md` (the ґ story, the two fixes, rejected designs, the spell-checker measurements and the competitor check).
- Hand-tested by the owner on macOS before the push. Windows: VM tests and build only.

---

## After v1.4.1 — the auto run converts through the keys pressed

- `fae83ef`: owner's design, the program's original idea — convert the key the user pressed, not a key guessed from the character. `AutoRun` keeps a `KeyStroke` per character of the word and trail (`ended` = the keys of the word a boundary or Return just ended; Backspace and the rejoin after deleted spaces keep them in step). `transliterate` / `convertWrong` take `strokes:` and map `dst.strokeToChar[stroke]`, falling back to the reverse map where the platform knew no key; the character's case stays (Caps Lock on a plain key). The whole chain takes them: `decideAutoTarget`, `spellCheckedTarget`, `spellRepairedTarget`, `autoDecision`, `evaluateBoundary` (its `decide` closure now receives the strokes; the trail and bridged words convert through them), `enterFixPlan`. macOS feeds key code + Shift/Option from the tap and the gate's replay (the held key carries its code now); Windows feeds vk + Shift/AltGr from the hook (`autoFeed(altgr:)`). Default-empty parameters keep every string caller and fixture as it was.
- Tests: `transliterate` follows the pressed key and keeps case, `convertWrong` by token offsets, `AutoRun.ended` through Backspace / second space / rejoin / an unknown key, `evaluateBoundary` hands the keys to `decide` and converts the trail through them; a mutant ignoring the strokes fails two of them. `swift test` 170, `run-tests.sh` 45, `e2e-mac-vm.sh` all passed (ABC + Ukrainian-PC); Windows VM (worktree `C:\src\rl-tables`): `swift test` 170 passed, `build-windows.ps1` built `ReLayoutWin.exe`. Hand-testing of the auto mode on either platform not done.
- Left on the reverse map, in `BACKLOG.md`: the hotkey over the typed word (`planRetype`) and mixed-script words (`convertScriptRuns`).

## After v1.4.1 — ґ on Ukrainian-PC converted to ¨

- `6204c88`: the macOS layout builder iterated key codes outermost, so the reverse map kept the first key code that produced a character, whatever its modifiers. Ukrainian-PC has ґ on `, on the ISO key and on Option+U; Option+U (key code 32) came before ` (50) and won, and on US that stroke is the dead key ¨, so "ґґґ" became "¨¨¨". Modifiers now iterate outermost (plain, Shift, Option, both), as the Windows builder already did. Regression test in `macos/tests.swift` on the system Ukrainian-PC and US layouts; `run-tests.sh` 45 passed.
- `275b652`: the table build moved into Core as `layoutTables(samples)` with the rule written down (fewer modifiers first, then the lower key code; a stroke keeps its first string); macOS and Windows only sample what each stroke types. Fixture test in `EngineTests`; `swift test` 167 passed, `run-tests.sh` 45, `e2e-mac-vm.sh` all passed on ABC + Ukrainian-PC. Windows VM (worktree `C:\src\rl-tables`): `swift test` 167 passed, `build-windows.ps1` built `ReLayoutWin.exe`.
- Owner's design note, recorded in `BACKLOG.md`: the auto run should carry the keystroke actually pressed next to each character and convert through it, not through the reverse map; the reverse map stays for the hotkey over a selection. Also in the backlog: typo repair in the right layout via the system spell checker ("чтото" → "что-то"; `NSSpellChecker` lists it first), with the competitor check (Punto has none, Caramba Pro claims one).

---

## v1.4.1 released

- Tag `v1.4.1` on `749b704` (notes `docs/release-notes/v1.4.1.md`, `-windows.md`); `main` pushed, `origin/main` = `f851976`. Gate on `a681dd6`: `run-tests.sh` 43 passed, `swift test` green. CI `build` (macOS + Windows x64/arm64) and `core` green; release has dmg, zip and Windows setup + portable for both arches; `appcast.xml` on `gh-pages` serves 1.4.1 with the notes.
- Owner: Windows is no longer a preview. The tag's notes still said "Windows (preview)", so the GitHub release body was edited by hand; `ea3b2f1` fixes the file and the `/release` template. `f851976`: the portable line said "unpacks with no extra folder"; it actually hung since at least v1.3.16 — the notes file and release body now say it starts again.
- Article materials: "Дополнение: v1.4.1" in `~/Own/articles/drafts/relayout-part3-engine/materials.md`.

## After v1.4.0 — Credits and notices, Exceptions button, Fn in hotkeys, captionless Windows modals

- Commits `35731c9`..`a681dd6`, merged into local `main`, released in v1.4.1. `run-tests.sh` 43 passed, `swift test` 166 passed; Windows built and shot in win-vm.
- Sparkle is MIT (plus BSD bsdiff and other notices in its `LICENSE`); MIT requires the notice in every copy, binaries included, and the app shipped none. `build.sh` (`WITH_SPARKLE=1`) now copies the release tarball's `LICENSE` to `Resources/Sparkle-LICENSE.txt`; Settings gets a "Credits" link under the copyright that opens a modal sheet (same `present(_:over:)` as Apps / Learned words) with that text. Only in Sparkle builds — without the framework there is nothing to credit. Windows has no third-party runtime code (its updater asks GitHub directly), so no change there. New key `settings.credits` in every lproj.
- Settings footer and rows restyled with it: Credits is a small push button (as View… was), centered under the copyright; Apps… and View… are regular-size buttons, so their text matches the rest of the window; "Allow features per app" is gone on macOS: the button alone opens the sheet, renamed "Exceptions…" in every lproj (`settings.exceptions`, so Windows' button reads the same), and the sheet itself now opens with the hint that was the row's ⓘ tooltip (`settings.exc.info`), like Learned words. Windows follows: its row is the button alone, flush right, and its Exceptions window opens with the same hint, the list and buttons moved down by the hint's wrapped height; `settings.exc.section` is gone from every lproj. The three sheets share one footer: small grey buttons, Done on the right, no default (blue) button.
- Third-party notices: `Resources/trigram/NOTICE` (FrequencyWords by Hermit Dave, content CC BY-SA 4.0; the models are derived statistics, distributed under the same license to be safe) — the Credits sheet shows it after Sparkle's license and is no longer Sparkle-only; Windows ships it in `trigram/` and `LICENSE-Swift.txt` next to the bundled runtime DLLs (Apache 2.0's Runtime Library Exception covers only what is compiled in). The README had FrequencyWords as MIT, which is only its code's license. No Windows Credits window: the licenses ask for the text alongside, not for UI.
- Windows modals (Exceptions, Learned words) lose their title bar, as the macOS sheets show none: `createWindow(popup: true)` makes a `WS_POPUP | WS_BORDER` window and asks DWM for rounded corners (`relayout_round_corners`, Windows 11; square before). They already could not be dragged; Done and Esc (IDCANCEL through `IsDialogMessageW`) close them.
- Fn (🌐) joins modifier-only hotkeys on macOS: `pressedModKeys` (recorder) and `modsFromCGFlags` (tap) map the Fn bit to `kVK_Function`, shown as "fn"; so Fn+⇧ records and fires as its own chord instead of collapsing to ⇧. Key combos with Fn are still not possible: Carbon `RegisterEventHotKey` has no Fn modifier.

## After v1.4.0 — rebuild any platform of an existing release by hand

- Owner: not only Windows. `windows_release` became two `workflow_dispatch` inputs: `release` (tag) and `platforms` (all / macos / windows). Workflow-level `TAG` (input or ref name) and `RELEASE` (tag push or `release` set) drive every release step. Both jobs check out the tag; macOS keeps its commit-count build number, so Sparkle sees the same build. On a manual rebuild the release step uploads with `--clobber` instead of `gh release create` (which fails on an existing release), and the appcast, the feed check and the cask run only when the tag is the latest release: the appcast holds one item, so rebuilding an older release would roll the feed back.

## After v1.4.0 — Windows files of a release can be rebuilt by hand

- Owner: rebuild the Windows files of v1.4.0 instead of a 1.4.1 that changes nothing on macOS. A plain manual `build` stamps `0.0.0-dev` and attaches nothing; re-tagging would need the release deleted (`gh release create` fails on an existing one), downloads gone ~20 min and a second "update to 1.4.0" on macOS.
- `build.yml` `workflow_dispatch` input `windows_release`: the macOS job is skipped, the Windows jobs check out that tag, stamp its version (exe and installer) and `gh release upload --clobber` into it, with the current workflow's steps — so the fixed portable packaging applies.

## After v1.4.0 — portable fix verified; the bundled DLLs are enough

- Manual `build` run on `a09b0e3` green, the new root check included. The arm64 portable's archive now holds `ReLayoutWin.exe`, the DLLs and `portable` at its root.
- On win-vm (ARM64, Swift toolchain in the user PATH) both portables from that run, arm64 and x64 (emulated), were started from the desktop session with every Swift folder removed from PATH: each unpacked to `%TEMP%\7zS…`, ran `ReLayoutWin.exe` from there with the tray icon up and the `portable` marker beside it, and the SFX exited once the app was stopped. So the shipped DLLs (Swift core/WinSDK/RegexParser/StringProcessing + the VC++ runtime) suffice without a system Swift runtime. One `7zS…` folder stayed in TEMP after a forced stop.
- Not covered: a machine without the VC++ runtime installed system-wide (the package carries its own copies), and the installer itself on a clean machine.

## After v1.4.0 — the Windows portable exe never started: payload under `dist/…` in the archive

- Checking v1.4.0 for a clean machine on win-vm: `reLayout-windows-arm64.exe` and `-x64.exe` (release assets) each created `%TEMP%\7zS…`, started nothing, showed no window and hung. The 7z payload inside held `dist/payload-<arch>/ReLayoutWin.exe` and `dist/marker/portable`: `7z a $arc "dist/payload-$arch\*"` kept the relative folder, while the SFX config runs `ReLayoutWin.exe` from the archive root. v1.3.16's portable has the same layout, so the portable download was broken at least since then; the installer was not affected (it ships the folder itself). Defender detected and blocked nothing.
- Fix in `build.yml`: add from inside each folder (`Push-Location`), archive path absolute; the step now throws unless `ReLayoutWin.exe` and `portable` are at the archive root.
- The clean-machine DLL check itself (the app started with every Swift folder removed from PATH) is still owed: the portable never got as far as starting the app.

## After v1.4.0 — one host for the site: the GitHub Pages mirror is off

- `vladforfutdinov.github.io/reLayout` served the same `gh-pages` as a duplicate. The API refuses to deactivate Pages for a repository publishing from `gh-pages` (422), so it was unpublished in Settings → Pages. Checked: the mirror and its `appcast.xml` answer 404; `relayout.forfutdinov.com/appcast.xml` and `handbook.forfutdinov.com` (another repository on the same github.io account) 200. Cloudflare Pages still deploys from `gh-pages`.

## After v1.4.0 — the Sparkle feed is watched

- Nothing told anyone when installed copies stopped getting updates. Now: the appcast step fails on a tag without the Sparkle key (it used to skip with exit 0, a green release missing from the feed); a new release step polls `RELAYOUT_FEED_URL` up to 10 minutes for the new version (catches a Cloudflare Pages deploy that did not happen); `feed-check.yml` daily: HTTPS, XML parses, latest GitHub Release listed. Logic run locally against the live feed: v1.4.0 found, a made-up 9.9.9 not. The workflows themselves run only once on origin.

## After v1.4.0 — the site moves from DigitalOcean to Cloudflare Pages

- `relayout.forfutdinov.com` (landing + Sparkle feed) was a DigitalOcean static site deploying `gh-pages`. Now Cloudflare Pages project `relayout`, connected to the repository (production branch `gh-pages`, no build), deploys every push itself; the domain is a proxied CNAME to `relayout.pages.dev`. A GitHub Action was ruled out: the CI appcast push uses `GITHUB_TOKEN`, whose pushes trigger no workflow.
- Checked: `relayout.pages.dev` and the domain serve `index.html` and `appcast.xml` byte-identical to `gh-pages`, every favicon file, appcast `max-age=0, must-revalidate`; certificate from Google Trust Services; http → https 301. The feed URL did not change, so no app release was needed.
- The first try made an empty Worker (the dashboard's Create now defaults to Workers): no assets, `workers.dev` off, 404 everywhere — the domain was attached only after the Pages project showed up with its Git source.

## v1.4.0 — released; landing and favicons

- Tagged `v1.4.0` on `474b628` (1.4, not 1.3.17: the per-app features rework, the Shift-twice default and the Core refactors). CI green: build (notarized dmg/zip, appcast 1.4.0, Homebrew tap), Windows x64/arm64 (installer 5.5 / 5.6 MB, portable 3.5 / 3.4 MB), core. Notes in `docs/release-notes/v1.4.0{,-windows}.md`, landed in the release body and the appcast.
- Landing (`gh-pages`, `f30a232`..`7d0b9c9`): Windows size under "Native, no Electron"; Exceptions copy → per-app features; the menu-bar/tray rL in Install, the nav and hero logos drawn from one `rl-glyph` symbol (the owner's cleaned `assets/rL-logo.svg` → `rL-logo-clean.svg` via svgOMG, `81bf6af`), sized to the owner's DevTools values; favicons per Evil Martians: `favicon.ico` 32, `icon.svg`, `apple-touch-icon.png` 180, `manifest.webmanifest` with 192/512 — all rendered from one SVG.

## After v1.3.16 — performance check before v1.4.0 (macOS VM)

- `RELAYOUT_E2E_PERF=15` (new harness mode) against v1.3.16 and HEAD, two runs each, interleaved, debug builds (`RELAYOUT_DEBUG=1`). Word fix from the space's key-down to a still field — v1.3.16: median 79 / 84 ms, p90 88 / 96, max 114 / 109; HEAD: median 80 / 82, p90 94 / 111, max 118 / 120. 14 of 15 words fixed in every run (the same one left in both). Phrases: 15/15 fixed, all work done before the last key in both. RSS 54.2 vs 54.3 MB; CPU per run 1.42 / 1.50 s vs 1.82 / 1.64 s — HEAD's debug build also traces timings; release builds not measured.
- Getting a fair number took three tries: timing from after `type()` returned missed fixes that landed in its 30 ms key-up pause; one repeated word was learned as kept after its third retype (revert learning), so every word now appears once; after a fix switches the layout the rest of a phrase types right, so a phrase measures only the tail.

## After v1.3.16 — the update keeps the hotkey where it worked

- "A listed app starts with both off" would have turned the hotkey off in terminals, editors, VMs and remote desktops for every user updating from v1.3.16 — at once for most of them, since a hotkey list never saved takes the defaults as they are. Owner: keep it as it was. Engine `keepsOldHotkeyDefaults`: an install that ran before and has seen only the old hotkey default (Figma) keeps its hotkey list (Figma alone when never saved) and records the new defaults as seen. New installs and newly added apps start with both off. macOS in `mergeNewDefaultExclusions`, Windows in `keepOldHotkeyExclusions` before `pinOldDefaultHotkey` creates the prefs key.
- Storage did not change with per-app features (same two lists, same meaning per app), so nothing else migrates; only the UI reads them inverted.

## After v1.3.16 — macOS: Apps and Learned words as sheets

- Owner: Settings should dim behind them, as System Settings does under its sheets. That is the system sheet (`beginSheet`), which also blocks Settings and moves with it, so the child window and `ModalShield` of the previous entry are gone. A sheet has no close button; Done, Esc and Cmd+W end it (`SettingsWindow.dismiss`). Windows has no system dimming of an owner and keeps its disabled owner.

## After v1.3.16 — Learned words and Per-app features modal to Settings

- Owner: View… and Apps… must be modal, Settings unusable meanwhile, and the window must not move relative to Settings. macOS: the window is a child of Settings (moves with it, `isMovable = false`); Settings gets a `ModalShield` over its content (clicks beep and bring the child forward), cannot become key, and its close button is off until the child closes. Windows: the owner is disabled (`beginModal`), re-enabled before the window is destroyed (`endModal`, else Windows activates another app), and the caption does not drag (`fixedHitTest`).
- win-shots records in `modal.txt` whether Settings was enabled while each window was open and after it closed.

## After v1.3.16 — Windows Learned words: dark check boxes, no column lines

- Learned's check boxes were the list view's own (`LVS_EX_CHECKBOXES`), light in the dark theme. Now drawn like Per-app features': `addCheckImages` (BUTTON theme) in the small image list, centred in column 0 at post-paint (`drawCentredImage`), toggled on a click in that column (`clickedCell`, shared with Per-app features) or Space.
- The dark list style draws a line at every column's right edge. Not the theme name (`DarkMode_ItemsView` kept them), not `LVS_EX_CHECKBOXES` (gone, lines stayed), not custom draw alone. `coverColumnLines` paints them over with the background at post-paint, skipping hot and selected rows; both lists, dark theme only.
- win-shots: its `SendInput` never worked — the C# `INPUT` was 48 bytes, not 40, so every call was refused; the hover seen in earlier shots was the real cursor's. Fixed, and the shots now click a check box in each list and save `*-clicked.png`; `RELAYOUT_SHOTS_DEBUG=1` keeps the debug log. Checked: the clicks reach both lists and toggle.


## After v1.3.16 — macOS: Settings opens above the front app

- Settings could open behind the app in front (seen once in ~30 demo opens, over TextEdit): on macOS 14+ `NSApp.activate()` only asks for activation and may be refused, and `makeKeyAndOrderFront` leaves an inactive app's window behind. `bringToFront` adds `orderFrontRegardless()`; both Settings paths (first build and reopen) use it. Learned words and Per-app features open over Settings and were never affected.
- Checked in the macOS VM: TextEdit in front, Settings opened from the menu bar icon 15 times — above TextEdit every time. No run of the old build for comparison: the old failure was too rare to reproduce on demand.
- The demo scenario's AX raise workaround is gone.

## After v1.3.16 — demo follows the per-app features rework

- Listed apps now start with both features off, so the demo's Terminal scene changed: Shift twice does nothing there, the hotkey is allowed for Terminal in Per-app features (Apps…), then Shift twice converts in Terminal. README shows the small GIF (560 px, 6 fps, 7.6 MB).
- Seen while recording: Settings opened behind TextEdit once — `NSApp.activate()` is cooperative on macOS 14+, so a user can hit this too. The scenario raises the window over AX; reLayout itself is unchanged.

## After v1.3.16 — per-app features: a listed app starts with both off

- Owner: by default both ticks cleared. The default apps (terminals, editors, VMs, remote desktops, Figma) now have the hotkey off as well as auto-correct, so reLayout reads no keys there; an added app (Add current app, +) starts with both off too (engine `AppExceptions.add`).
- Existing users get the new hotkey defaults once, through the "seen" lists, but only for apps whose auto-correct is still off: an app they took off the list does not come back as a hotkey-only row. macOS keeps Figma as the hotkey list's pre-"seen" default.
- The column tips say what a tick means without "Ticked:", and the ⓘ says the listed apps start with everything off.
- macOS: Learned words' check boxes were green and uncentred; now standard ones centred in their cell, as in Per-app features (`centeredCheckbox`).

## After v1.3.16 — "Exceptions" becomes per-app features

- The Settings row said "turn off in chosen programs", the window under it "allow features for each program", and the ticks now mean "works": three framings of one list. Now one: the Settings row reads "Allow features per app" with the defaults ⓘ next to it, the button is "Apps…", the window "Per-app features" with no hint line or ⓘ of its own, and "Exclude current app" is "Add current app". Storage keeps its exception lists.

## After v1.3.16 — Windows: hover in light lists

- Exceptions and Learned words highlighted the row under the cursor only in the dark theme: there the list has the `DarkMode_Explorer` style, in the light theme no style. The light `Explorer` style hovers too but draws column lines, so light lists draw the hover themselves: a subclass (`trackHover`) follows the row under the cursor, custom draw (`paintHover`) fills it with File Explorer's hover blue; selected rows keep the selection.
- `scripts/win-shots.sh` moves the real mouse (SendInput) over a list row once the list exists, so the shots show the hover.

## After v1.3.16 — Windows exceptions: check boxes centred by custom draw

- The centring of 1.3.16 (box-wide check columns between pad columns) showed as frames in the dark theme: `DarkMode_Explorer` draws lines at column edges. Now three columns as wide as their titles; the list paints each cell, then the box is centred in it at `NM_CUSTOMDRAW` post-paint. The lines are gone with it; selection and hover still come from the list.
- Learned words still shows those lines in the dark theme. Not the theme (`DarkMode_ItemsView` kept them) and not custom draw alone (asking for every cell's stage kept them); the list's `LVS_EX_CHECKBOXES` is the remaining suspect, as old Exceptions had them with `LVS_EX_SUBITEMIMAGES`.
- Learned words: the last column kept a scroll bar's width free even with no scroll bar, an empty column at the right. It now fills the list (`LVSCW_AUTOSIZE_USEHEADER` after each fill).

## After v1.3.16 — Windows: dark check boxes in Exceptions; UI screenshots in the repo

- In the dark theme the Exceptions list's empty check boxes were light: they were the list view's own state images, which `DarkMode_Explorer` leaves light. Now drawn with the BUTTON theme of a hidden themed button (`relayout_add_check_image`, uxtheme `DrawThemeBackground`), the same boxes as in Settings.
- The screenshot scripts used for VM checks lived only in the VM's `C:\src`. Now `scripts/win-shots.sh` + `scripts/e2e/win-shots{,-inner}.ps1`.

## After v1.3.16 — the demo is recorded and cut by scripts

- `scripts/demo-vm.sh setup|take` plays a feature tour in the macOS VM (`scripts/demo/scenario.swift`: hotkey, Settings, auto-correct and the menu bar dot, learning by undo, Learned words, Terminal, Exceptions, ⌃⌥A off) with HID keys and clicks found over Accessibility, while `record.swift` writes the screen without the cursor plus a key/mouse log (reLayout's own synthetic keys flagged). `render.swift` cuts it: camera from scene markers with a dead zone and zoom caps, the native arrow cursor captured in the VM, hotkey-only keycaps, captions held ~1.5 s before each action. GIF via ffmpeg (640 px, 7 fps, ×1.2, < 10 MB).
- Learned on the way: walking reLayout's whole AX tree while its menu tracks stalls the app and lost the Settings click — the item is clicked by its offset; KeyCastr cannot tell synthetic keys apart (it showed reLayout's ⌘C), hence keycaps in post; Terminal resizes its window on a font change, so the font goes first; UTM's HiDPI reached the guest only after a VM restart; the first Settings window takes 1.2–1.8 s to build in the VM (once > 3 s, cause unknown).
- The Settings hotkey field shows ⌃⌥A as "⌃⌥Ф" while the Ukrainian layout is active: its label follows the current layout. Not fixed.

## After v1.3.16 — exceptions: a tick means the feature works

- The Exceptions window's check boxes read inverted: ticked meant auto-correct or the hotkey was *off*, which confused. Now ticked = works in that program, cleared = off, on macOS and Windows. Only the display flips; the stored `autoExcludedApps` / `hotkeyExcludedApps` lists and `AppExceptions` are unchanged, so no settings migration. The window's hint line and both column tips say so in all 12 languages.

## After v1.3.16 — Windows UI helpers shared; CI shows the smaller download

- The audit's last item: Settings, Exceptions and Learned each carried their own control factory, dpi scale, fonts, text measuring, `WM_CTLCOLOR*` and background painting, list-view setup, class registration and window sizing. Now in `windows/WinUI.swift`; each window keeps its own state and extras (Settings' separators and disabled labels, its work-area centering).
- Checked without a human: the three windows shot with `PrintWindow` in the VM, light and dark, with fixed prefs (auto-correct on, four learned words), before and after — all six pixel-identical. Opened by `WM_COMMAND` to the tray window (Settings) and to Settings (buttons 111, 117).
- CI on `5ab6561` (first run with the import-closure payload): build, core and e2e green (macOS 11/11, Windows 18/18). Downloads: installer 18 → 5.5 MB, portable exe 16 → 3.5 MB, x64 and arm64.
- The Mac Enter e2e flake did not come back in six VM runs.
- Cold Windows VM rechecked: rebuilt before a reboot, e2e run 6 min after boot on `273d499` — plain 18/18, spell 20/20, no hook callback over 100 ms. The cold-start losses and the 22 s stall seen before the stall fixes did not come back; one cold run, so "fixed" is likely, not proven.

---

## After v1.3.16 — Windows without Foundation: 59 MB of runtime down to 11

- Installed, the port took 68 MB; the exe is 1.7 MB. Measured in the arm64 VM as the exe plus the runtime DLLs it loads (transitively): 58.7 MB, of which ICU 36 MB and Foundation's DLLs ~11 MB. CI copied the whole runtime folder besides (63 MB: XCTest, Testing, FoundationNetworking…).
- Foundation went from `windows/` (Core never imported it): file reads, the `lang` directory list and threads are Win32 (`WinSys.swift`), language names `GetLocaleInfoEx` (same autonyms, checked for all 12), the update tag Core's `jsonStringField` (tested; checked on the live GitHub reply), `%@` `replacing`, the debug log `WriteFile`. Result: 10.8 MB — exe 2.7, swiftCore 5.2, string processing 1.4, the C++ runtime 1.5. CI now bundles only the imported DLLs.
- Static stdlib tried too: `--static-swift-stdlib` is ignored by SwiftPM on Windows; `-Xswiftc -static-stdlib` fails to link with Foundation (Blocks runtime imported as a DLL) and without it gives 12.7 MB — larger than dynamic, so not taken.
- Checked: swift test 165, Windows e2e 18/18 and spell 20/20 in the VM. Not run: a CI build with the new payload step (needs a push).

---

## After v1.3.16 — Windows installer: upgrade and uninstall checked in the VM

- First real run of the installer since the uninstall rule went in (it was "not exercised" in the security batch). Built from HEAD with ISCC 6.7.1 as CI does (arm64, via winget in the VM), silent install and uninstall:
  - over 1.3.10 with the autostart task: the old Startup shortcut is removed, the `Run` value written, all 13 settings kept;
  - uninstall: install folder, Start menu shortcut, `Run` value and `HKCU\Software\reLayout` all gone;
  - without the autostart task, a `Run` value written as the app's "Launch at login" does, plus a setting: both removed on uninstall too.
- The VM's own 1.3.10 install and settings were backed up and restored after.
- Not run: the interactive wizard, x64.

---

## After v1.3.16 — Shift twice on macOS too; Windows hook stalls

- macOS default hotkey is Shift tapped twice as well (was a tap of left ⌥), so both apps share it. A Mac that ran an earlier version and never saved a hotkey keeps left ⌥: `pinOldDefaultHotkey` saves it once at launch (`hkDefaultPinned`), judged by keys an earlier launch left (`autoExcludedDefaultsSeen`, `SUHasLaunchedBefore`, `autoMode`).
- Windows e2e lost a scenario now and then, once fixing across a Tab (`d\tкнига` → `dвкнига`). The key log showed the hook silent for 22 s with key-ups missing: Windows passes keys by a hook that does not answer in time, so the run never saw the Tab and joined both words. Two stalls of the hook thread found:
  - `reloadAutoMode` queued dictionary warm-up on the hook thread, each step waiting up to 5 s for the spell thread (since hooks got their own thread); now a thread of its own does it.
  - the DEBUG key log opened and closed its file per event — an antivirus scans on close (140 ms seen); it stays open now. DEBUG builds log a hook callback over 100 ms (`slow hook`), and `e2e-win.ps1 -Trace` prints those lines on every run.
- Not proven: the 22 s stall itself was not caught again (six runs after the logging went in, worst 140 ms), so whether these two explain all of it is open.
- Test VMs reachable as `ssh mac-vm` / `ssh win-vm` (mDNS names); `e2e-mac-vm.sh` defaults to `mac-vm`.
- README demo re-recorded in the macOS VM: `ghbdsn` → Shift twice → `привіт`, then `руддщ` → `hello`, a caption showing only the hotkey. Recorded with `screencapture -v` over SSH (one "bypass the private window picker" consent in the VM); `make-demo-gif.sh` no longer exits 1 on success.

---

## After v1.3.16 — Windows default hotkey: Left Shift twice

- Was Ctrl+Alt+R: Ctrl+Alt is AltGr on many European layouts, and a three-key chord is heavier than macOS's one tap. Left Shift twice is a modifier tap (engine `ModifierTap` + `TapSequence`), so Shift held for a capital never counts; twice, not five times — five open Sticky Keys.
- Installs from before, which never saved a hotkey, keep Ctrl+Alt+R: `pinOldDefaultHotkey` writes it once at start when the prefs key exists without a hotkey, then marks `HotkeyDefaultPinned`. An install that never wrote any preference gets the new default.
- The Windows e2e harness presses the new default.

---

## After v1.3.16 — more of both apps' rules in Core

- `planRetype` lost its unused `replaced` field. New in Core: `retypeSource` (selection / typed word / clipboard probe / nothing), `mayEditText` (which keys arm learning by revert), `FieldCheck` (Windows' asynchronous password check: numbered questions, fail closed while pending), `enterFixPlan` (the word Return ended). Each with unit tests.
- Behavior changes, by unifying the two apps:
  - macOS probes with Cmd+C when accessibility says nothing is selected and nothing was typed (VS Code reports an empty selection for a real one).
  - macOS arms revert learning on Home/End/PgUp/PgDn; Windows no longer on Esc/Insert.
  - macOS merges new defaults into the hotkey exclusion list too (seen record `hotkeyExcludedDefaultsSeen`), as Windows did; a default the user removed stays removed.
- Verified: swift test 164, run-tests 39, Mac VM e2e 12/12, Windows VM build and e2e (plain and spell) clean twice. Right after the Windows VM rebooted, three runs each lost one different scenario (a word left unfixed); the base commit was not run cold, so a cold-UIA flake is the likely, unproven cause.

---

## After v1.3.16 — macOS e2e in a test VM over SSH

- Why: `e2e.sh` posts real key events and holds focus, so on the owner's Mac it takes the keyboard and screen. Ways that do not: the CI runner (only pushed code) and a local VM. Posting to a pid (`postToPid`) skips the session tap reLayout listens on; a second login session gets no input.
- `scripts/e2e-mac-vm.sh` → `scripts/e2e/vm-run.sh` in the VM; TCC grants moved to `scripts/e2e/grant-tcc.sh`, shared with the CI workflow; one-time setup in `scripts/e2e/vm-setup.sh`. VM: macOS 26.6.2 arm64, ssh alias `relayout-mac`, SIP off, passwordless sudo.
- Found on the way:
  - `softwareupdate` lists Command Line Tools 27.0 on macOS 26.6; installed, its compiler (6.3.3) refused its own SDK 27 (built with 6.4). The SDK of the VM's macOS major in the same tools works; vm-run picks it, vm-setup installs the tools for the VM's major. The 26.6 download crawled (~100 KB/s) and was stopped.
  - Started over SSH the harness counts as `sshd-keygen-wrapper`'s for TCC — the GitHub image grants that binary for the same reason. Grants carry each binary's real designated requirement now, not NULL.
  - `sudo` drops the environment: `SDKROOT` is passed to `e2e.sh` explicitly.
  - The VM has ABC + Ukrainian + Russian, so press-again cycles before it undoes; the macOS harness now checks that ("ghbdsn": привіт → привыт → back), as the Windows one does.
- Result: 12/12 in the VM, this Mac untouched. Not run: the CI workflow with `grant-tcc.sh` (needs a push), `vm-setup.sh` end to end (its steps ran by hand).

## After v1.3.16 — boundary step, press-again and Windows modifier taps in Core

- 1: Windows' `HotkeyDetector` uses `ModifierTap` for modifier-only hotkeys: 600 ms like macOS (a single modifier had 400), and a click now cancels the tap (the mouse hook calls `interruptHotkeyTaps`), so Shift+click to extend a selection no longer fires a Shift-tap hotkey. A bare modifier keeps its side on Windows (Left Shift), as before; macOS matches either side. e2e: the auto-correct toggle bound to a Right Ctrl tap — a tap turns it off and on, a tap with a click inside does nothing.
- 2: `Core/Boundary.swift` `evaluateBoundary`: edit lessons, the decision, the short-word chain and bridge, switch-only, the fix plan — the ~45 lines both apps had. The decision now sees verdicts as updated by this boundary's lessons (it read the stored ones; same result, since both apps wrote them first). 6 tests, incl. the bridge rule, which had none.
- 3: `Core/PressAgain.swift`: `Conversion`, the record, retarget-vs-undo and the epoch guard (`mark`/`record`/`forget`; `drop` for the macOS key that may be starting a correction). 4 tests.
- The intermittent "first scenario fails" on Windows: the first UI Automation call of a fresh process is slow, so the first word's password answer came after its boundary and the word was left (nothing is corrected while it is pending). The app now makes that call at startup. Two consecutive VM runs green since (15+3 plain, 17+3 spell).
- macOS pauses around synthetic input are named (`landPause`, `autoLandPause`, `pollInterval`, `keyGap`) instead of repeated literals.
- Checked: `swift test` 151, macOS run-tests 39, Windows e2e plain and spell twice. Not run: macOS e2e after these changes.

## After v1.3.16 — tests split by layer; keystroke gate and hotkey taps in Core

- Test layers written down in ARCHITECTURE: unit (Core, corner cases), e2e (what a user can do, against the unmodified app; the one seam is Windows' injected-key marker), manual (release builds, installer, Sparkle update, UWP exclusion). Fault injection into the app for e2e was proposed and dropped: the watchdog is a unit-tested rule instead.
- `Core/KeyGate.swift`: the gate around a correction (hold, backspace un-types, replay one at a time with the clock restarting per key, release when stuck) with 6 tests. The platforms differed: Windows released held keys plus the current one in order and dropped the stuck fix; macOS just stopped holding, so new keys went out before the held ones (letters out of order). Both now release in order; macOS cannot cancel a fix already on its worker queue. Windows' backspace during a fix with nothing held is held too, and replayed as a key.
- `Core/HotkeyTaps.swift`: `TapSequence` (multi-press hotkeys; Windows' double tap now counts like macOS' N taps) and `ModifierTap` (modifier-only taps: exact chord, no key/click/extra modifier, released in time), 8 tests; macOS uses both, Windows uses `TapSequence`. Windows' own modifier-tap detection (`HotkeyDetector`) is unchanged: 400 ms for a single modifier vs 600 ms, exact side only, and a click does not cancel it — left for a separate change, it has no e2e coverage.
- `build.yml` dispatched (run 39648892347): macOS build + tests + package, Windows x64 and arm64 builds and installers — all green, so the pinned choco versions and the installer's new [Tasks]/[Registry]/[InstallDelete] compile. Sparkle is embedded only on tags, so its hash check ran only locally.
- Checked: `swift test` 141, macOS run-tests 39, macOS e2e 11/11, Windows e2e 15/15 and spell 17/17 in the VM.

## After v1.3.16 — e2e workflow for GitHub-hosted runners

- `.github/workflows/e2e.yml`: manual, non-blocking, `contents: read`. Both jobs first print what the machine allows, so a failure tells the runner from the app.
- macOS: the image pre-grants Accessibility and PostEvent to bash and the runner agent (actions/runner-images `configure-tccdb-macos.sh`), so the harness can likely post events; the app itself gets a TCC row written with its own designated requirement — whether that takes depends on SIP being off during the job, which no doc states. Layouts are enabled through TIS (`enable-layouts.swift`), not `defaults`, so no re-login is needed.
- Windows: no official word on an interactive desktop; WinAppDriver ships in the image, which suggests one. `e2e-win.ps1` starts programs through interactive scheduled tasks (built for SSH into the VM); whether that works in the runner's session is part of what the first run shows. Spell mode is left out (no ru/uk dictionaries on the image).
- Pushed by the user's request and run (runs 39629346137, 39629695175, 39630166651). What the runners turned out to be:
  - macOS 15 arm64 VM, user `runner`, **SIP disabled**, so a TCC row written in the job takes: the dev app got Accessibility and macOS e2e passed 11/11 (US + Russian picked; the image already had US enabled).
  - Windows Server x64, `runneradmin` in an **active console session 2**, high integrity, interactive; `schtasks /it` works there unchanged. Windows e2e passed 15/15 — the first x64 run of the port at all.
- First-run fixes: an ad-hoc signature prints its requirement as `# designated => cdhash …` (the `sed` expected no `#`); `query session` exits 1 even when it prints, and GitHub's pwsh wrapper exits with the last native code; `e2e.sh`'s restore trap returned 1 when no reLayout had been running (`[ -n "" ] && open` under `set -e`), failing a green run.
- Run 39630166651: both jobs green.

## After v1.3.16 — macOS replays held keys in the layout the fix switched to

- Owner typed `rkjl` + space and, while the fix ran, `j,`: the result was `клод j,новлен`. macOS held the keys as the text they typed in ABC and replayed that text after the fix had switched to Ukrainian. Keys typed during a fix are typed blind in the layout the fix just called wrong, so they now replay transliterated into the new one (`об`), as Windows already did by replaying key codes in the active layout.

## After v1.3.16 — Windows spell check never ran while typing; e2e with it on

- `scripts/e2e-win.ps1 -Spell` runs the whole suite with the spell-check option on, plus two scenarios only the dictionary decides (a doubled letter and swapped letters in a wrong-layout word: "ghbddtn", "gbhdtn" -> "привет").
- They failed: the trigrams converted as typed ("приввет", "пирвет") and no repair came. A probe showed the factory and all three checkers created fine on the hook thread, but every `Check`/`Suggest` returned 0x8001010D, RPC_E_CANTCALLOUT_ININPUTSYNCCALL: the checker is an out-of-process COM server, and an outgoing COM call from inside a low-level hook callback (an input-synchronous call) is refused. That was true before the hook moved to its own thread too — the option never acted while typing on Windows; only the warm-up, outside a callback, ever succeeded (the "2-7 ms" measurement in WinAuto was presumably taken there).
- Fix: `relayout_spell.cpp` runs every call on a COM worker thread of its own (MTA) that owns all spell objects; callers hand a request over (inputs copied, refcounted, so a caller that stops waiting leaves nothing dangling) and wait 40 ms for a check or suggestions (then "unknown"), 5 s to open a dictionary. One request at a time: while the worker is busy, a call returns "unknown" at once. The hook thread makes no COM call at all now.
- Runs (each after a fresh VM build): spell mode 3/3 (17 scenarios); plain mode 2/3. The failed plain run stalled the UI thread ~2.5 s right after start: the first word went uncorrected (password answer pending — fail closed, by design) and the Enter fix had erased the word but not retyped it when the harness stopped waiting. Not reproduced since; cause not found.

## After v1.3.16 — audit 17/20 and the small items: shared Core rules, stragglers

- 17: `Core/Learned.swift` holds what both apps did twice — the auto decision chain (`autoDecision`: trigram, then spell check and typo repair, with an optional suggestion budget; Windows passes one, macOS none) and the learned-verdict rules (`LearnedWords`: count misses and promote after `autoLearnRepeats`, undo, promote/demote, forget, clean). The platforms only store the lists (UserDefaults, registry) and show them. Windows counted a miss once per occurrence in the text, macOS once per word; it is once per word now. A count reaching the limit with no output word no longer promotes an empty conversion.
- 20: macOS `stopAutoMonitor` zeroed `autoPending` mid-correction, so `finishCorrection` took it to -1 and the keystroke gate stopped engaging; `unlearn` ran on the worker and raced the main thread's UserDefaults writes; trigram files with `nan` are rejected value by value (a `nan` floor rejects the model); the script-language list is built once.
- Words over 64 letters were trimmed to their last 64, so a fix erased and retyped only the tail; such a run is now dropped whole until whitespace.
- macOS `typeUnicode` caps an event at 20 UTF-16 units (a long indent ran in one event; the per-event limit is not documented, 20 is the known one).
- Windows: "Exclude current app" and the exclusion check named every UWP app `applicationframehost.exe`; `appWindow` finds the child window of the app's own process. The Exceptions and Learned windows used Settings' font, which Settings frees on every rebuild; they use a per-dpi font kept for the process's life. Overlapping update checks shared one result slot (a manual check could report a failure); each answer now travels with its request via `postToUI`. The fix watchdog dropped held keys: it now re-sends them (and the key that tripped it) and drops the stuck fix so it cannot run late. The double-tap window is 500 ms, as on macOS (was 350).
- Doc comments that sat above the wrong declarations (Engine, Auto) moved.
- Left: the Windows UI-helper duplication across Settings/Exceptions/Learned (a refactor of three windows nobody can check visually here).
- Checked: `swift test` 127, macOS run-tests 39, Windows build + e2e 15/15 in the VM, macOS e2e 11/11 (after the screen was unlocked). Its new held-key scenario first failed on the test itself: it reused a word fixed one scenario earlier, and a click plus retyping that word reads as reverting the fix (learning by revert, by design), so the word was kept. It uses its own word now. Not run: the spell option on Windows, a UWP app exclusion, the watchdog path.

## After v1.3.16 — audit 18/19: mixed words on punctuation keys, dead code

- A mixed word whose Latin half was typed on punctuation keys ("[jh" is "хор" before the switch, "ошо" after) was rejected by both the hotkey (`fixMixedWord`) and auto mode (`mixed` required pure letters). `isMixedWordMaterial` accepts keys that type a letter on an enabled Cyrillic layout; `convertScriptRuns` lets such a key join a run it touches, so a comma after the Cyrillic half stays a comma.
- `planRetype` fixed a mixed word only when the selection was exactly that word: a double-click that also took the trailing space ("ghjшто ") went to whole-text conversion ("ghjinj "). It now looks at the one word and retypes the surrounding whitespace as it was.
- Deleted `caretWord` (no caller since the hotkey converts only a selection) and its tests, and the engine tests duplicated in `macos/tests.swift` (`Tests/ReLayoutCoreTests` has each); macOS run-tests keeps its own 39.
- macOS e2e gains the held-key replay scenario; not run yet — the Mac's screen was locked (the harness aborted on focus, as designed).

## After v1.3.16 — Windows hooks on their own thread

- The keyboard and mouse hooks ran on the UI thread, so any slow UI work (a UIA read, typing a fix, the clipboard) delayed keys, and UIA calls sat in the hook itself (the password check per word, the Enter snapshot) — past LowLevelHooksTimeout Windows silently drops the hook. They now run on a dedicated thread that owns all hotkey/auto-correct state and the spell checker; the UI thread reaches it through `onHook` (synchronous), the hook thread hands work back through `postToUI`. The hook thread never waits for the UI thread.
- UIA left the hook: the password check is asked on the UI thread at each word start (`passwordPending` blocks corrections until the answer; a stale "yes" from another field does not drop keys meanwhile — the first e2e run lost the "g" of "ghbdtn" that way); Return is held back when a follow-up is likely, the UI thread reads the field, re-sends Return, then fixes.
- Held-key replay keeps the gate shut until the queue is empty (new keys queue behind it), stops when another fix is queued (also after the watchdog), and re-checks the field for a password first; after a replayed Tab the field counts as unknown (no corrections) until a typed word asks.
- `conversionEpoch` guards the undo record like macOS's `undoEpoch`: a click during a retype is no longer overwritten by the retype's record.
- Re-sent keys take Shift as it was when typed, whatever is held now.
- Cross-thread closures go through an in-process `CallQueue`; the window message carries no pointer (an automated security review flagged the first version, which passed an object pointer in `lParam` that any process could forge). The hook thread is woken through a message-only window (a COM wait drops thread messages) and runs one queued item per wake.
- A second security-review pass: an in-flight password answer asked for one field could clear the block for the next; answers now count only for the latest question (`passwordAsk`), a stale one asks again, and keys held over a fix that ended on Tab leave the field unknown instead of trusting a read taken before focus settled.
- Settings' hotkey capture results are dropped if the capture was cancelled before they reached the UI thread.
- Startup: tray first (the hook thread posts to it), then the hook thread.
- e2e: a password-field scenario (two words, the second after the answer); the runner waits for the app's process — the "first scenario fails now and then" flake was the harness typing before the app had started. 15/15 twice.
- An Opus review of the diff found two must-fix defects (an escaping-closure trap in `onHook`; replayed words never corrected because the password answer could not come back mid-replay) and four should-fix ones; all fixed.
- Not verified: hook removal under a really hung app (no such app in the VM), the spell-check option on the new thread (off in e2e).

## After v1.3.16 — Windows batch: foreign keys, held-key replay, installer autostart

- Keys reLayout sends now carry `ownInputMarker` in `dwExtraInfo`. Any other injected key-down (a remapper, an on-screen keyboard, a password manager's autotype) resets the run and ends the undo window: before, it was skipped, so the run no longer matched the screen and a fix erased the wrong text.
- Held keys (typed while a fix runs) were captured as text in the old layout but fed to the run in the new one at replay, so the screen said "rfr" and the run "как". Held keys now keep scan code and Shift; at replay one string is worked out in the layout the fix left and both fed and typed.
- Installer: the Startup shortcut (invisible to the app's "Launch at login" switch, so unchecking it did nothing) is gone, also on upgrade (`[InstallDelete]`); a default-on task writes the same Run value the app manages.
- e2e: +2 scenarios (an unmarked key mid-word leaves the word alone; keys typed during a fix land in the new layout), 14/14. The second also passes when no key happens to be held, so it guards the fix only partly.
- Not exercised: the installer itself (no Inno Setup in the VM).

## After v1.3.16 — Sparkle 2.6.4 -> 2.10.0

- 2.6.4 was simply the version pinned when Sparkle was added (`cb61f8f`). 2.10.0 hash = the release asset's GitHub digest (the user had it too).
- Release notes 2.7-2.10: appcast changes are additive; no change to EdDSA or `SUPublicEDKey`; framework minimum macOS 12.0 (app is 13.0); main-thread use enforced since 2.8 (the app creates and calls the updater on main); several security fixes (2.7.2, 2.9.2, 2.9.5, 2.9.6).
- Checked locally: a WITH_SPARKLE build signs and passes `codesign --verify --deep --strict`; 2.10's `generate_appcast` with a throwaway key signs the item, `appcast-informational.py` still patches it, and 2.6.4's `sign_update --verify` accepts the signature — so installed 2.6.4 clients can verify it. It now also emits `<sparkle:hardwareRequirements>arm64` (the CI build is arm64-only); 2.6.4 clients ignore it, as before.
- 2.9+ reads `.md` release notes; the `/markdown` render step still works and was left alone.
- `resign-appcast.yml` fetched Sparkle with `curl | tar` and ran `sign_update` with the private key; it now uses the same pinned version and hash, read from `scripts/sparkle.env` (sparse checkout) like `build.sh` — one place.
- Not verified: a real update from an installed 1.3.x to a 2.10.0 build.

## After v1.3.16 — audit security batch: Sparkle pin, update key, uninstall, CI token

- `build.sh`: the Sparkle tarball is cached as a file and checked against a pinned SHA-256 on every build, then extracted fresh — before, `curl | tar` ran unchecked and the extracted cache was trusted, then signed with Developer ID. Hash taken from the official 2.6.4 release asset (GitHub gives no digest for it); its framework binary matches the copy the local cache already held.
- `build.sh` fails on a feed with no EdDSA key (the updater would reject every update and users would stay on that version), a non-https feed, or a release with Sparkle and no feed (was a warning).
- Inno Setup: uninstall deletes `HKCU\Software\reLayout` (learned lists hold words the user typed) and the `reLayout` Run value.
- CI: checkouts no longer persist the write token in `.git/config` (no step relied on it: releases use `gh` with GH_TOKEN, gh-pages a token URL, the tap an SSH key); choco installs pinned (innosetup 6.7.1, 7zip 26.4.0).
- Not exercised: a real tagged release, the installer's uninstall, a CI run.

## After v1.3.16 — Windows end-to-end harness; Ctrl+Alt+R kept the typed word

- `scripts/e2e-win.ps1` + `scripts/e2e/win-harness.swift`: the macOS scenarios on Windows, plus the three-layout press-again cycle with ru + uk installed ("ghbdsn": привіт on uk -> привыт on ru -> ghbdsn on en); 12/12. Keys go in with SendInput scan codes marked in `dwExtraInfo`; only DEBUG builds' hook accepts the marker. Interception (driver-level keys, no injected flag) was the first choice and was dropped: x86/x64 drivers only, and the VM is Windows 11 on ARM64.
- Found by it: with nothing selected, the default hotkey Ctrl+Alt+R never converted the typed word. Alt's keydown arrives with Ctrl already down, reads as a shortcut, and `autoFeed` reset the run before R fired the hotkey. A modifier alone now returns early: it types nothing.
- A plain EDIT has no UI Automation text, so the selection read fell back to Ctrl+C and the Enter follow-up (UIA snapshot) never ran. The harness uses RichEdit, as Notepad does.
- The VM build script fetched the bundle into `audit-fixes` while that branch was checked out in its worktree; git refused and the build ran the old commit — so the earlier "builds in the VM" for audit batch 1 checked stale code. The script now removes the worktree first and checks HEAD.
- First run: scenario 1 failed once and passed on every rerun (warm-up).
- PowerShell variable names ignore case: `$trace` overwrote the `-Trace` switch.

## After v1.3.16 — audit batch 1: AX timeout, Tab, CRLF, clipboard, Dvorak

- macOS: a global AX messaging timeout (0.1 s, set on the system-wide element) so the key taps' inline AX calls cannot stall all input on a hung app.
- Engine: a Tab breaks the short-word chain. "d", Tab to the next field, "ljhjut " erased 8 characters there (2 never typed) and typed "в дорогу". The word before the Tab is still judged at it; only the chain past it ends.
- Engine: `enterOutcome` accepts "\r\n" (one Character, two UTF-16 units), so the Enter follow-up works in Windows CRLF controls.
- macOS Cmd+C fallback: waits up to 400 ms for the pasteboard to change instead of a fixed 120 ms (a late copy otherwise stayed on the clipboard after the restore), and posts the key that types "c" in the current layout (Dvorak sent Cmd+J). An empty probe now costs up to 400 ms.
- Windows Settings: `where colors.dark` covered only WM_CTLCOLOREDIT, so the language list was themed dark-path in light mode too.
- e2e gains a Tab scenario. Its first run failed on the word itself: the earlier undo scenario had learned it as kept, so it uses its own word.

## After v1.3.16 — macOS end-to-end harness

- `scripts/e2e.sh` + `scripts/e2e/harness.swift`: drives the real dev build with synthetic physical keys into a test window and checks the text and the layout. Nine scenarios: auto-fix, right word kept, hotkey on a selection, press-again undo, undo of an auto-fix, hotkey after typing on converts the new word (the stale-undo bug from the audit), Enter follow-up.
- Words depend on the Cyrillic layout found (ru "ghbdtn", uk "ghbdsn"); the first run assumed Russian and skipped on an ABC + Ukrainian-PC machine.
- The first real run lost its first two scenarios: the window was not yet key, so the keys went to whichever app had focus. The harness now waits for focus before each scenario and aborts instead of typing elsewhere.
- Prefs isolation: the dev domain is exported, the app's keys reset, and the export re-imported on exit; whichever reLayout was running is relaunched.
- Not covered: a click during a running retype (timing-dependent), Windows (its hook drops all injected keys, so SendInput cannot drive it).

## After v1.3.16 — audit fixes: parser crash, stale undo, cut selection, hook timeouts

- A repo audit (Core, macOS, Windows+CI) found four must-fix defects.
- `parseStrings` trapped on a key with no closing quote at end of file (`removeFirst` on an empty slice); the Windows app reads `lang/*.strings` at launch, so one truncated translation crashed it.
- macOS: `lastConversion` was cleared by the taps on main and written by the worker with no ordering. A click during a retype was overwritten by the worker's record, so the next hotkey "undid" at the new caret and erased text that was never converted; keys replayed after a correction skipped `autoFeed` when auto mode was off and never ended the window. Now main-only: user input bumps `undoEpoch`, the worker records only if the epoch is the one its correction began with. A key in the undo watch does not bump (it may be the boundary that began the correction; replay ends the window).
- Windows: a selection longer than 4095 UTF-16 units was cut to its tail and the retype overwrote the whole selection with the tail's conversion. The native read now returns the needed length and Swift retries.
- Windows: UI Automation calls inside the low-level hook had no timeout, so a hung app could hold the hook past LowLevelHooksTimeout and Windows silently removed it. UIA connection/transaction timeouts are 100 ms; trigram models load in `reloadAutoMode` instead of on the first word inside the hook. Open: the Enter snapshot still makes ~10 UIA calls in the hook.

## After v1.3.16 — press-again: erase instead of reselect, multi-tap hotkeys

- Trace from Terminal: the hotkey converted two letters, the second press (undo) left them and appended `;2D;2D` plus the original. Undo and the layout cycle selected the typed text with Shift+Left and typed over it; a terminal has no selection, so zsh got each arrow's `ESC[1;2D` and inserted its tail. Both now erase with Backspace (the caret is right after the typed text, as the undo window already guarantees), like the conversion itself — macOS `eraseBack`, Windows `sendBackspaces`; Windows `selectLeft` is gone.
- Press-again now works with multi-tap hotkeys too (owner: double Shift on Windows converted once and never undid). It was off there for fear of ambiguity with the trigger, but each completed sequence is one press, and the taps of a sequence never end the undo window.

## After v1.3.16 — Windows exceptions: check boxes centred

- Owner, comparing with macOS: the check images sat at the left of wide columns. A list view draws a sub-item image at the cell's left edge, so the check columns are now just the box wide, with pad columns around them, and the titles above are centred (SS_CENTER) over the same span.
- Exception rules moved into engine `AppExceptions` (rows = auto then hotkey-only, keys off = both, add turns auto-correct off, remove drops both), tested once; both platforms only store the two lists and draw the window.
- v1.3.16 re-released from this state (the first upload had 0 downloads).

---

## After v1.3.15 — exceptions follow Spotlight (macOS)

- Issue #2 (per-app layout, lsl87Serhii) noted that Spotlight takes focus without becoming the frontmost app. Measured: with Finder in front, opening Spotlight left `NSWorkspace.frontmostApplication` at Finder, while `kAXFocusedApplicationAttribute` on the system-wide element flipped to `com.apple.Spotlight` exactly with each open/close; the on-screen window list showed the panel ~2-5 s longer (fade). Over an Electron app (Claude, Figma) the attribute fails fast (-25204, 0-2 ms).
- So the exceptions used the app UNDER Spotlight: over a terminal (auto excluded) Spotlight had no auto-correct, over Figma no hotkey. Now `refreshKeyApp` picks the app with keyboard focus (AX, else Spotlight's window, else frontmost), refreshed on clicks, Cmd/Ctrl keys, Return/Esc/Tab (and 0.2 s later), word boundaries and the hotkey.
- The per-app layout itself is not taken: a forced layout fits Figma or a terminal, not Spotlight, where the owner searches in Russian too.

---

## After v1.3.15 — per-app exceptions for auto-correct and the hotkey (macOS)

- First outside contribution: PR #3 by lsl87Serhii (`d13a6db`, issue #1). In Figma a released Option fired the retype hotkey; the exceptions applied to auto-correct only, and our Unicode events carry key code 0 ("A", the Frame tool) while the erase backspaces delete layers. The PR added a "Fully off" checkbox per exception and Figma as a default. Merged as is, authorship kept.
- Fixed on top (`be3c552`): the PR's early return in the key tap also passed the tap-disabled notices through, so a tap disabled while such an app was frontmost would never be re-enabled.
- Owner's extension: two flags instead of "Fully off" — auto-correct and hotkey (`autoExcludedApps`, new `hotkeyExcludedApps`; both = no key read at all); table rows are the union, checkbox columns with header tooltips; a new app gets auto-correct off only. The Exceptions… button moved from the auto-correct row into its own Settings section, enabled regardless of auto-correct availability (it covers the hotkey too).
---

## After v1.3.15 — per-app exceptions: auto-correct and hotkey (Windows)

- Issue #1 (Figma: the hotkey's backspaces and typed letters act as canvas tool commands) on Windows, with the macOS semantics: two flags per program instead of the earlier "Fully off". `AutoCorrectExcluded` keeps its meaning (auto-correct off); new `HotkeyExcludedApps` turns the retype hotkey off. Both off → the hook feeds no key to auto mode (never while a fix is in flight); the auto-correct on/off hotkey still works everywhere.
- `figma.exe` joins both default lists, merged once into saved lists like earlier defaults.
- Exceptions window: two check columns titled like Learned words (labels over a header-less list). Sub-item check images are copied from a hidden list view with `LVS_EX_CHECKBOXES`, so they follow the dark theme. Settings: Exceptions… moves to its own section, always enabled.
- The foreground exe name is cached per foreground HWND: the "both off" check runs on every key inside the hook.

---

## After v1.3.14 — Windows spell-check timing, suggestion budget

- Measured in the VM (clang++ bench over the same COM API, ~2000 words per language, half misspelled): Check p50 0.07-0.09 ms, p99 0.2-0.5 ms, max 24 ms (5-7x faster than macOS); Suggest p50 1.9-6.9 ms, p99 13-39 ms, max 101-127 ms; first dictionary load 9-51 ms (already warmed up off the hook).
- Suggestions run inside the low-level keyboard hook (Windows skips and may drop a slow hook), and a Cyrillic target asks ru and uk: worst case ~250 ms. Budget: 50 ms from the first suggestion call; later languages are skipped, and a repair decided past it falls back to the plain decision.

---

## After v1.3.14 — Windows: modifier chords as a hotkey

- Owner: Ctrl+Shift could not be recorded on Windows (macOS has chord taps since the start). A hotkey there was a lone modifier tap or a combo with a real key; the recorder fired on the first modifier released. Now `vk` `chordVK` (0xFF, a reserved VK) with `mods` = the chord: the recorder waits until every modifier is up and reports the peak set; the detector tracks held/peak per press and fires when the last one is released (no other key, < 600 ms); Alt/Win in the chord get the masked release. Double tap works the same way.

---

## After v1.3.14 — no time windows for undo and learning

- Owner: the 1.5 s press-again undo and the 15 s revert window were limits a user cannot see. Now signals end them instead:
  - press-again undo lasts until any other key or click of the user's (macOS `startUndoWatch`, a listen-only tap running with auto-correct off too — the auto tap alone only covered auto mode; Windows already forgot on any key in its hotkey hook and on clicks in the always-on mouse hook);
  - a `RevertWatch` watches only the next word: retyped after an edit, it is a revert/unkeep/manual fix; typed with no edit, the user moved on.
- The three watches, their arming and the lessons moved from both platforms into engine `EditLearning` (+ `EditLesson`, tested once). The spell chain (`decideAutoTarget` -> `spellCheckedTarget` -> `spellRepairedTarget`) stays per platform: ~8 lines each, interleaved with platform trace lines.

---

## After v1.3.14 — a keep is dropped the same way it was learned

- Owner: a keep learned by revert could only be removed in the Learned words table (the hotkey does not clear it: `hotkeyMisses` counts only words auto mode would leave anyway, and a reverted word is one it converts). Caramba removes an exception by erasing and retyping the word, so: a second `RevertWatch` arms when a `keep` word is left alone; an edit plus the same word again within 15 s drops the keep and the word is judged afresh (converted). Both platforms.
- Teaching a conversion without the hotkey (owner: "учше" -> "exit"): a word left alone, erased and typed in its other-layout reading within 15 s is learned `convert` at once (owner chose once, not the hotkey's three). Third `RevertWatch` (`manualWatch`); retyping the same word is no signal.

---

## After v1.3.14 — abbreviations left alone (both platforms)

- From Caramba Switcher: a word typed in capitals (2+ letters, all upper: IBM, МФЦ, КПСС) is never auto-corrected; a learned `convert` still wins, the hotkey still converts. Cost, accepted: a word typed with Caps Lock in the wrong layout ("GHBDTN") is left too. Not measured — the frequency lists carry no case.
- Dot rule, owner's version: a trailing "."/"," is a letter only if it is one in the other layout; then both readings are scored — "ghbdtn." -> "привет." (dot kept) beats "приветю"; "стр." on the Russian layout reads "cnh/" the other way, junk, left. A learned convert with junk both ways now gives "привет," (was "приветб"). First version wanted the rest of the word to be plain letters, so "re,f," ("куба,": a "," inside is "б") got nothing; now the converted rest must be letters.
- Reverted (owner): read keys literally. The Russian comma/period are other keys (Shift+/ and /), so "re,f," is "кубаб" and "[kr," is "хлкб" ("хлеб" with a typo); the dual reading also let a fragment beat the real word ("хле" -3.1 vs "хлеб" -4.1). Back to mapped punctuation = letter. Typo repair now also takes words with letters on punctuation keys ("[kr," = "хлкб"); here it still stays: ru guesses "хлеб", uk "хліб" — two candidates, no repair.

---

## After v1.3.14 — learning by revert (both platforms)

- Idea from Caramba Switcher ("erase a wrong switch with Backspace and retype it — remembered"), widened on the owner's question: erasing may be letter by letter, a selection deleted at once, or typing over a selection. reLayout sees keys and clicks, not what is selected, so the signal is "an edit that may delete text, then the same word typed again": engine `RevertWatch` (15 s window; edits = Backspace, Delete, arrows/navigation, a click, a Cmd/Ctrl shortcut; synthetic keys ignored). The retyped word is left and stored as `keep`. Typing the same word twice with no edit between is not a revert. Typo repairs never arm it (they are never learned).
- First live test failed twice: the owner's word was a typo repair (never armed, by rule — owner confirmed: never learned), and the retype began in the layout the fix had switched to ("я"+"aaa"). The retype is now mapped back through the fix's layouts (`typedBack`, `convertScriptRuns`) before comparing; typing the correction itself again is no revert.
- Then "kpss" (an abbreviation): converted with a typo repair every time and never learnable. Owner's split: the repair is never learned as a conversion, but undoing/reverting it stores the TYPED word as `keep`. The `learn:` flag is gone on both platforms; every auto-correction arms the revert watch.
- macOS: a keep learned by revert did not show in an open Learned words list until reopened (`64e0000`); Windows already refreshed on save.

---

## After v1.3.14 — spell-check option on Windows (`autoSpell`, Windows)

- The macOS `autoSpell` option ported: Windows Spell Checking API in a new C++ shim (`windows/native/relayout_spell.cpp`), `WinSpell.swift` wraps it as the engine's `SpellCheck` / `SpellGuesses`; `WinAuto.autoDecide` runs the same chain as macOS for the boundary fix and the Enter follow-up; a repaired typo is never learned. Settings row + ⓘ under "Between similar layouts", registry `AutoCorrectSpell`, default off.
- Language mapping: the 2-letter layout code if the API supports it, else the first supported `<code>-…` tag. One checker cached per code.
- COM on the UI thread (STA), as the UIA reader. Dictionaries are opened when preferences load, not on the first word: a slow first load inside the low-level keyboard hook would hit its timeout.
- Debug trace logs only the outcome ("spell: left/converted", "typo: repaired len=N"), no words — the Windows log records no typed text.
- Not verified on Windows at commit time (no Windows build on the macOS host).

## After v1.3.14 — typo repair inside wrong-layout words (`autoSpell`, `98c2b56`)

- Owner's goal: "ghbddtn" / "gbhdtn" / "ghjdtn" -> "привет" in auto mode; a typo in a right-layout word is the app's business, the hotkey never repairs. Measured offline (FrequencyWords 20k, 1,000 typo'd words per class per direction, en<->ru/uk both ways, synthetic uniform typos; F = fixed / W = wrong word; FP = layout switch on correct words N0 / typo'd right-layout words N1):
  - A2g alone: F 0 everywhere (51-79% converted with the typo); FP 0.015% / 0.776%.
  - doubled + swap only: F 87% / 87% on those classes, W <= 0.3%; FP 0.075% / 1.11%.
  - + adjacent-key substitution: subK F 69%; FP 0.22% / 1.8%; ~45 checks/word.
  - + system guesses one edit away (shipped, owner's pick): F dbl 87%, swp 87%, random letter 47%, adjacent key 47%, insertion 68%, deletion 26%; W 1-7%; FP 0.52% / 4.2%; guesses() 6.8 ms mean, p99 21 ms, called for ~75% of eligible (junk, misspelled) words, up to 2 languages.
  - first guess regardless of ambiguity: more F but W up to 33%, FP 0.75% / 5.2% — rejected. Every-letter substitution: ~200 checks/word — rejected.
  - Several candidates -> no repair, the trigram/spell decision stands.
- The similar-layouts ⓘ got the same treatment: non-Cyrillic UIs explain it with en <-> de (“yeit” -> “zeit”; de UI: „zes“ -> „yes“), ru/uk/be keep «ъжа» -> «їжа».
- Repairs never enter the learned words. Hint examples per UI language: “рудддщ” -> “hello” (Latin UIs), «ghbddtn» -> «привет» (ru, be), «ghbdssn» -> «привіт» (uk).

---

## After v1.3.14 — auto-correct on/off hotkey + menu-bar dot (macOS)

- A second recordable hotkey toggles `autoMode` (Settings row "Auto-correct on/off:", restore button clears it; unset by default, nothing registered). Same kinds as the main hotkey: Carbon combo, modifier tap, tap sequence. The scattered `hotKey*` properties became a `Hotkey` value and two `HotkeySlot`s; the main hotkey keeps its `hk*` keys, the toggle uses `autoHk*`.
- Recording one hotkey with the other's activation is refused and shown on the conflict line; same chord with a different tap count counts as the same (the single tap would fire on the double's first tap).
- While auto-correct is unavailable (one script) the toggle does nothing, as the disabled checkbox can't change the preference either.
- The auto tap now passes our combo hotkeys' keyDown untouched (no run reset, no feed), which settles the open question from "After v1.3.2 — hotkey converts the word being typed": a combo retype hotkey no longer risks emptying the typed-word target.
- Menu-bar icon: a dot in the top-right corner while auto-correct is on and available. The icon is a template (only alpha survives), so the owner's "green, light for monochrome" resolves to the light variant: the glyph's tone at 60 % alpha. Not checked visually yet.
- Recording no longer outlives a commit (`24b7eed`): the field used to stay in recording mode until focus left it, and recording pauses both hotkeys and auto-correct — owner saw both stop right after setting the toggle.

---

## After v1.3.14 — auto-correct on/off hotkey + tray dot (Windows)

- A second recordable hotkey toggles auto-correct, with the Settings checkbox's effect (prefs, `reloadAutoMode`, Settings synced). Default unset; same kinds as the convert hotkey (combo, modifier tap, double tap). Prefs: `AutoHotkeyMods` / `AutoHotkeyVK` / `AutoHotkeyDoubleTap`; the convert keys are unchanged. Hotkey state became `Hotkey` + `HotkeySlot` + one `HotkeyDetector` per slot in the hook.
- Recording refuses the other hotkey's keys even if only the double tap differs: a single tap would fire alongside the double one.
- Unavailable auto-correct (one script): the toggle does nothing, like the disabled checkbox; the debug log notes it.
- Tray: a green dot in the glyph's corner while auto-correct is on, drawn at runtime. Windows has no monochrome tray variant (the ICOs are pre-tinted per taskbar), so the dot is always green: deeper on light, lighter on dark.
- Built in the VM on first try (`4c9c998`). Owner's review (`5c6536a`): a text-less checkbox drew its focus cue as a dotted sliver beside the box — hidden (WM_UPDATEUISTATE UISF_HIDEFOCUS); the ⓘ glyphs sat 2 px low. Captions (Language, both hotkeys) left-aligned like macOS. ⓘ glyphs: nudging the top (y+2 low, y high, y+1 still high) never fit — the icon font's glyph sits high in its cell; now SS_CENTERIMAGE over the label's one-line rect (`053f6e7`); Learned words column titles moved over the row text — missed; then (`ed26dd8`) the list became three columns: the check box alone in column 0, Typed and Becomes as sub-items, titles at list border + the cells' 4 px text inset. Label editing of column 0 gave way to the edit-box-over-cell used for Becomes, for both.

---

## After v1.3.14 — same-language doubled-letter fix removed

- Owner: a typo in a word typed in the right layout is visible and the app's own spelling handles it; reLayout targets typos inside wrong-layout words ("ghbddtn", "gbhdtn", "ghjdtn" -> "привет"; measurement pending). `undoubled`, `AutoRun.respell`, their tests and the hint sentence are gone (`ef61880`, `3caac67` superseded). Rule kept from `8a82e73`: typo fixes never enter the learned words.
- Settings: a disabled sub-option (Enter, similar layouts, system dictionary) shows unchecked; the stored preference is kept. Refined by the owner: only a system reason (no such layouts, no dictionary) shows it off; disabled because auto-correct is off, it keeps its state.

---

## After v1.3.14 — system spelling dictionary as an option (`autoSpell`)

- Owner's call: the OS spell checker is allowed (no dictionary of our own). Measured offline on FrequencyWords 2018 50k (first 20k words of 3+ letters per language, row-aligned maps, real `decideAutoTarget`, NSSpellChecker ru/uk/en; uk list filtered by the same checker, so uk-active FP is optimistic):
  - Layout rule (A2g, shipped): recall / FP, baseline -> spell en<->ru ABC 98.88/0.150 -> 99.27/0.100; ru 98.14/0.139 -> 98.54/0.059; en<->uk ABC 99.17/0.195 -> 99.61/0.130; uk 98.04/0.099 -> 98.55/0.015. Fixed e.g. "учше" -> "exit", "herf" -> "рука"; broken: names/acronyms the en dictionary lacks (manolo, cath), "мммм".
  - Rejected variants: never convert a dictionary word (loses "иге" -> "but", ru words that are junk typing); override for 3-letter words (breaks tim, ceo, gen into "ешь", "сущ", "пут"); spell only in an "uncertain" score band (40-60% of words fall in it, worse on both axes).
  - Doubled letter (B3, shipped): synthetic doubles fixed ru 87.7%, uk 97.0%, en 80.2%, wrong fixes <= 0.013%; real words altered ru 0.010%, en 0.055% (British spellings: travelling). Without the capital skip and 4-letter floor it altered 0.36-0.44% (Scott -> scot, хмм -> хм). Skipping words the app's own autocorrect would fix kept only 2-3% recall: dropped.
- Spell-check latency: median 0.5 ms, 1 in 100 calls 50-100 ms; the call is synchronous (`shortcut:`), only for words the trigrams convert or score as junk.
- Default off, experimental; macOS only (Windows passes no checker).
- The ⓘ hint's doubled-letter example is in the UI language (`3caac67`): "helllo" -> "hello", „gehhen“ -> „gehen“ …, each checked to be misspelled with a single dictionary fix (pl „dziękkuję“ passed the pl checker as a word, so pl uses „dobrrze“).

---

## After v1.3.14 — a late switcher re-post drops the word

- Vivaldi, "anthropic " + Globe + a Cyrillic word came out "anthropicооум": TextInputSwitcher re-posted the key it held while its HUD was up 100 ms after the NEXT key, so the `lastFedKey` filter (re-post == last fed key) missed it. The buffer kept the first sighting (Latin) plus the re-post, one char more than the screen; the fix erased 4 and took the space.
- Any TextInputSwitcher-sourced key that is not that immediate double now resets the word buffer and goes through unfed: no fix for that word rather than a wrong-span erase. The trace logs which recent fed key it matched.

---

## After v1.3.14 — the dev trace holds no typed text

- The secure-input skip left terminal passwords (sudo, ssh) in `/tmp/relayout.log`. `dbgRedact` now masks every quoted string in a trace line: letters -> `a`/`я` (script stays visible), digits -> `0`, symbols -> `·`; spaces and escapes stay. The tap line names only non-text key codes and carries `same=` (key equals the previous one) for spotting doubles.
- Cost: the log no longer shows which word was typed — repro reports carry the word.

---

## Docs pass for the SignPath application (`1a4a20e`, `74b3984`)

- README rewritten (139 → ~85 lines): tagline shared with the SignPath form, Windows install next to macOS, auto-correct as a short list; its fine print and the `--enabled`/`--selftest` diagnostics live in ARCHITECTURE. GitHub topics added for discoverability.
- Docs audited against code: CLAUDE.md (Windows is released on tags, AX is read-only), RELEASING (CI signs with `SPARKLE_ED_PRIVATE_KEY_NEXT`; forks pair that secret with their public key; the tap step has no repo-slug fallback), ARCHITECTURE (`RELAYOUT_DEBUG`, missing Windows files), ADR and BACKLOG (stale line refs, module map).
- `docs/fork-parameterization-plan.md` removed: fully implemented — `RELAYOUT_*` identity vars, PlistBuddy-filled Info.plist, `RLRepoSlug`/`windows/Identity.swift`, parameterised cask, bot-authored appcast commits, RELEASING "Forking" section — and went further with neutral `com.example.relayout` fallbacks instead of upstream defaults.
- `74b3984`: README Build from source covers Windows with winget install commands for VS Build Tools + Swift; `build-windows.ps1` no longer needs git (About slug falls back to the committed `example/reLayout`). Secure Input moved from Limitations to Privacy; the Windows update check is named next to Sparkle.
- Paragraph hard wraps removed across README and `docs/*.md`.

---

## v1.3.13 / v1.3.14 — released; Windows build fixed

- v1.3.13 (`0f2fef4`): macOS shipped (DMG/zip, appcast item signed, notes in the release body and the Sparkle window). Both Windows jobs and `core` failed: `WinSettings.swift` called `hasSimilarLayouts` but does not import `ReLayoutCore`. Fixed in `5a16b20` (helper moved to `WinAuto.swift`), `core` green; v1.3.14 re-ships the same code with the Windows installer/exe, macOS notes say "no changes".

---

## After v1.3.12 — ambiguous 3-letter words wait for a neighbour

- "рук" typed on Ukrainian-PC kept becoming "her" ("сколько нам понадобится рук для этой работы?"): typed −2.64, converted −1.52 — the same keys spell two real words, no threshold separates them.
- `decideAutoTarget` now returns `ambiguous` for a pure 3-letter cross-script candidate whose both readings score ≥ `autoAmbiguous` (−3.0); `AutoRun.plan` gives it the short-word treatment (fixed only next to a same-script conversion), the Enter follow-up skips it, a lone hotkey fix of one counts as a miss (learned after 3), a learned `.convert` fixes it alone.
- Measured on Leipzig news 2024 (5k sentences each of ru, uk, en, de, pl; 6 pairs, re-implemented rule): leaks in correct text 0.56 -> 0.51 per 1000 words; whole wrong-layout sentences −0.04 points; a lone foreign 3-letter word inserted into a sentence 96.5% -> 92.3% fixed (lost: "but" as "иге", "aby", "der", "tym"). That insertion scenario is synthetic (random words by frequency) and likely overstates the cost: lone foreign words in real text are mostly longer terms. T = −3.5 and N = {3, 4} cost more (85.6%).

---

## After v1.3.12 — absolute plausibility gate for pure-letter words (−4.0)

- Junk converted into lesser junk ("всы" -> "dcs", "якщо" -> "zroj" before the ru+uk gate): pure-letter words had only the relative margin. New `autoPlausible` = −4.0 on the converted reading (`autoPunctPlausible` −3.6 stays for punctuated words); a learned `.convert` bypasses it.
- Sweep, 12 pairs (one Latin + one Cyrillic), same lists/tables as the gate work above. Frequency-weighted: recall −0.06 points at most, uk/ru leaks 0.54% -> 0.14%, English on de/fr/es/pl/pt 3.05% -> 0.13%; unweighted recall −0.3 (worst en-uk L>C 99.13 -> 98.07). −4.5 / −5.0 cut leaks less; −2.5 / −3.0 / −3.6 cost 1.5–37% recall (36–48% of real words score below −2.5: the garbage line is the median, not a word/junk border). Lost: rare words just under −4 (aye, zero, tokyo, oak, sofa) — left to the hotkey.
- Lowering the typed-side garbage line was measured and rejected: −3.0 costs 0.8 weighted points of L>C recall (the → еру, when → црут read −2.6…−3.8), −4.0 costs 5. Short ambiguous pairs (рук/her, цру/whe, yen/нут) cannot be separated by any threshold — same keystrokes, two real words.

---

## After v1.3.12 — Cyrillic gate over ru + uk; similar-layouts tests; label example

- Testing "between similar layouts" with the favoured layout absent: no same- script switch ever targets a missing layout (by construction), but a uk word on the ru layout with uk absent could leave for Latin ("лише" -> "kbit"). The typed-side gate now always adds ru and uk on a Cyrillic layout (en on a Latin one, as before). Measured, one Latin + ru: uk words on ru converted to Latin 1.12% -> 0.91% (en-ru; 0.60–1.15% -> 0.42–0.91% over the six), recall of Latin words on ru −0.1…−0.25 points, FP flat. Most of the remainder are uk words with і/ї/є typed as ы/ъ/э, which no model reads.
- Also measured and rejected: max over ALL models of a script on both sides (typed gate and target reading). Recall of Cyrillic typed on Latin −0.15…−0.6 points (fr-uk 99.02 -> 98.40), FP on Cyrillic words ~0.15% -> ~0.25%, and the leaks grew (uk on ru 1.12% -> 1.46%, ru on uk 0.14% -> 0.26%): the best of six Latin models reads most Latin junk.
- `testAutoDecideSameScriptNeverTargetsAMissingLayout`: favoured similar layout absent / present, same-language twin, missing model, kept word, checkbox.
- Option label shows a Latin pair too: "(uk ↔ ru, en ↔ de)" in all 12 lproj; later moved out of the label into the ⓘ hint, which also says when the checkbox is available (two layouts of one script, different languages).
- The row is one checkbox title, "Between similar layouts (experimental)", and the ⓘ after it (`4543a3c`): the whole title grays out when the option is unavailable, the ⓘ stays live to say why. The "—"-split tag is gone.

---

## After v1.3.12 — "Between similar layouts" back, offered only when it can fire

- Revert of `b797c71`: the opt-in `autoSameScript` (`decideAutoTarget(sameScript:)`, margins `autoSameScriptMargins`, the switch-only path for `out == w`, Settings checkbox + ⓘ on macOS and Windows, strings in every lproj) is back unchanged.
- New: the checkbox is enabled only when `hasSimilarLayouts` (Core) finds two enabled layouts of one script and different languages, both with a model (uk + ru; also e.g. en + de, which the engine always allowed under the same option). The stored preference is kept while the checkbox is disabled; the engine needs no extra gate, a same-script target exists only in that setup.
- Same-script decisions still gate on the current layout's own model; the always-ru / always-en cross-script gate does not apply to them.

---

## After v1.3.12 — punctuated word read in the script's common language (`aeec8da`)

- "c,jhrf" (Russian "сборка", ABC + Ukrainian-PC) was not fixed: a word with mapped punctuation needs its conversion above `autoPunctPlausible` (-3.6), and it was scored by the target layout's language only (uk -3.91; ru -3.14).
- The target reading now takes the better of the target language and the script's common one (ru for Cyrillic, en for Latin) — the same rule the cross-script gate already uses for the typed word. Only words with б/ю/ж/э/х/ъ on punctuation keys are affected; pure-letter words skip the gate.
- Found with the dev trace (`RELAYOUT_DEBUG`, now default in `run.sh`). Not re-measured on the FrequencyWords sweep.

---

## After v1.3.12 — en always gates the Latin side too (`bead4d4`)

- Follow-up to the uk/ru gate: the same rule on the Latin side, en always consulted on a de/fr/es/pl/pt layout (`langs.append(cur.isCyrillic ? "ru" : "en")`). Measured on the shipped models, FrequencyWords 50k (first 20k words of 3+ letters), one Latin layout + ru or uk, pure-letter rule, row-aligned layout maps (pl = US, accented/AltGr letters skipped):
  - English words typed on L converted to Cyrillic: es/pl/pt 0.45–0.79% ->
    0.11–0.15% ("but" -> "иге", "when" -> "црут", "next" -> "туче"); de/fr (literal word) 0.35–0.48% -> 0.09–0.16%.
  - False positives on real L words roughly halved (de-ru 19 -> 10, pt-ru 19 -> 8).
  - Recall (Cyrillic typed on L) down 0.2–0.5 points, worst pl-uk 0.9937 -> 0.9890; those words are still fixed by the hotkey.
- The earlier "all six Latin models" gate (recall 0.989) stays rejected; only en is added.

---

## After v1.3.12 — uk always gated by the ru model too (`0be61af`)

- The owner still got "еще" -> "tot" with only ABC + Ukrainian-PC enabled: the cross-script gate (`d5ca6d2`) consulted enabled layouts only. Shipping the unfiltered uk model again was tried and reverted: it would also blur the hotkey's ru/uk choice (`bestConversion`) for users with both layouts.
- `decideAutoTarget` now adds the ru model to the gate whenever the current layout is uk, enabled or not. Same rule as measured with ru enabled (recall en<->uk 0.994 -> 0.992, Russian-on-uk junk 1.17% -> 0.15%); not re-measured. ru is not gated by uk in return: not reported, not measured.

---

## After v1.3.12 — "Between similar layouts" (auto ru <-> uk) removed (`b797c71`)

- The experimental opt-in never worked well enough in daily use and got in the way, so it is gone on both platforms: the Settings checkbox and its ⓘ, `autoSameScript` / `AutoCorrectSameScript`, engine `sameScript:` with `autoSameScriptMargins`, the switch-only path for an unchanged word, and the `settings.autoCorrectSimilar*` strings. Auto-correct is cross-script only again. Kept: the hotkey's model-based choice among same-script targets (`bestConversion`), the twin-layout fallback, the dict_uk-filtered uk model and the any-layout-of-the-script junk gate.

## After v1.3.10 — no second Cmd+C probe within a second

- With nothing selected and an empty word buffer in an app without an Accessibility selection, every hotkey press probed with a synthetic Cmd+C; two presses in a row were DeepL's Cmd+C-Cmd+C trigger and opened it. The probe is skipped for a second after one that found nothing. Same guard on Windows (`retypeViaClipboard`, Ctrl+C).

---

## v1.3.12 — Cyrillic junk gate, chain bridge, learned-words editor (2026-10-12)

- Tagged `dfa4a49`; notes `docs/release-notes/v1.3.12.md` + `-windows.md`. First release signed by CI with the rotated key (no manual re-sign); the appcast item carries the informational marker for installs below 1.3.8.
- Contents: the "After v1.3.11" blocks below — junk gate over every enabled model of the script (`d5ca6d2`), punctuation gate −3.6 (`5b4c634`), chain bridge (`f9fc48e`), learned words vetted / three corrections / phrase rule (`d3322fb`, `fa9a9c3`, `2036347`), the editor on both platforms (`91fbd75` … `7f4dbfa`), closable windows and hint placement (`ec1c21f`, `84eca95`).

---

## After v1.3.11 — the Learned-words window as an editor

- Shows all three kinds: confirmed `convert` verdicts, `keep` words and the candidates still being counted (their conversion is stored now: `autoLearnCandidates` / `AutoCorrectLearnCandidates`). A checkbox column (green on macOS) is on for convert and keep, off for a candidate; clicking it promotes a candidate, demotes a convert to a candidate (count 1), or drops a keep. Both lists (Learned words, Exceptions) draw like Login Items: table and a ⊕/⊖ footer in one bordered box, ⊖ only with a selection, multi-select with Cmd/Shift. ⊕ in Learned words opens an empty editable row (Typed → Becomes, lower-cased through `learnedKey`, an empty Typed drops it); in Exceptions it is the old Choose…. Buttons on the left: Clean candidates and Reset, both confirmed; Done on the right; Remove, Choose… and the exceptions rows' hover ⊖ are gone (the footer ⊖ does it). The two text columns are sized to the clip by hand (`fitLearnedColumns`): autoresizing left the table wider than the box and scrolled sideways. Later the same day: rows full-width (`style = .plain`), ⊕/⊖ as plain "+"/"−" text glyphs of one size with a divider, columns refitted on every clip resize, the scroll position kept on a checkbox toggle, Esc drops the new row, an empty "Becomes" committed with Enter means keep (its placeholder says so), unchecking a keep demotes it to a candidate (stored with an empty conversion), Reset gone from the Settings window, the window description explains candidates vs confirmed verdicts.
- Windows: `WinLearned.swift` rewritten by the agent with `LVS_EX_CHECKBOXES` (the list view draws the box only in the first column, before Typed), "+"/"−" square buttons, label editing for Typed and an EDIT overlay for Becomes. Compiled in the VM; not hand-tested.

---

## After v1.3.11 — learned words vetted by the target model

- Every word of a hotkey conversion landed in the learned list, single letters included. Two causes in `hotkeyMisses`: a 1–2 letter word counted as a miss unconditionally (added for "jr?" → "ок"), and a deliberate transliteration of correct text (select "та ще халепа", hotkey) made every word a `convert` verdict — then typing that word normally would auto-convert it to junk.
- Fix: a miss is learned only when its conversion reads in the target language (`autoLearnPlausible` −4.5 under the destination model): real misses do ("exit" −2.41, "ок" −2.78, "сброс" −3.41), transliterated correct text does not (−10…−18), a single letter has no trigram and sits at the floor. `hotkeyMisses` takes `dst`; both apps pass the plan's destination.
- Repeat threshold (owner's call): one hotkey press may be a one-off, the same correction three times is the model being wrong. A miss is counted (`autoLearnCounts` in UserDefaults, `AutoCorrectLearnCounts` in the registry) and promoted to `convert` on the third press (`autoLearnRepeats`); undo takes back the count or the verdict of that press. `keep` from an undone auto-correction stays immediate. Hint strings and README updated.
- Phrase rule (owner's call): when a whole phrase is still in the wrong layout with auto mode on, every word of 3+ letters evidently escaped it and is counted, whatever `decideAutoTarget` says now; short words are held on purpose and are not. A single word keeps the old rule.

---

## After v1.3.11 — hints live on ⓘ only

- Settings: the similar-layouts hint moved from the checkbox to an ⓘ, placed before the dash: "Between similar layouts (uk ↔ ru) ⓘ — experimental" (the string is split at the dash at runtime, no new keys). Both platforms.
- macOS: the Exceptions and Learned-words windows were sheets, which have no close button; they are titled windows now (`.closable`, centered over Settings, the name in the title bar instead of a bold label), like Windows.
- Tried and reverted the same day (`088d784`, `1fb2fee`): moving the Exceptions ⓘ out of the sheet to the Exceptions… button and dropping the sheet's sub-heading. The owner preferred the sheet as it was.

---

## After v1.3.11 — a short no-candidate word bridges the chain

- "nf ot [fktgf" (та ще халепа) converted only "халепа": "nf" waited as a short candidate, "ot" reads as English (−2.45, above the garbage line, and under the margin even at −2.2), and a word without a candidate broke the chain. Rule added: a 1–2 letter word with no candidate right after a chain word is bridged (`AutoRun.bridge`, its reading in the chain's layout via `transliterate`), and is retyped with the chain when a long candidate or a second short candidate commits it; alone it never converts, a long no-candidate word still breaks the chain. Both apps remember the last candidate's layout for the bridge. Tests in `AutoRunTests`.

---

## After v1.3.11 — punctuation gate relaxed to −3.6

- "та же халепа" typed on ABC: "[fktgf" stayed. Not the trigrams: "халепа" reads −3.15 under uk and the junk is at the floor, but "[" is х, so the word takes the absolute `autoPunctPlausible` gate, −3.0, and failed it. The gate's comment said real words score ≥ −2.6; measured on 20k-word lists, a third of real uk/ru words carry a punctuation-key letter (х ж э є ї б ю), and the gate at −3.0 rejected 14% of them (uk 0.864 / ru 0.862 pass), −3.2 → 0.92, −3.4 → 0.955, −3.6 → 0.978. On 39 English abbreviations only "vs"/"vs." fire at any setting (and they are held by the short-core rule). Set to −3.6, still above the ≤ −3.8 the original junk scored.
- "ot" (uk "ще") is a different, known case: "ot" reads −2.45 in English, above the garbage line, and even at −2.2 its margin is 0.45 < 0.5.

---

## After v1.3.11 — cross-script gate over every enabled model of the script

- Regression from the dict_uk cleaning, caught by the owner: "погоняем ещё недельку" typed on the Ukrainian layout came out "погоняем tot недельку". "еще"/"ещё" are not Ukrainian, so the clean uk model scores them −5.75 / −11.56 (the dirty one: −1.9), and their Latin reading "tot" is a real English word (−2.34): auto-correct converted. Measured on 3 933 Russian words typed on the uk layout: 1.17% converted to Latin junk with the current-layout gate (dirty model: 0.25%).
- Fix in `decideAutoTarget`: for a cross-script target the typed word is junk only if no enabled layout of its script reads it (max score over the ru and uk models when both layouts are enabled). Result 0.15%; en ↔ uk recall 0.994 → 0.992, pl ↔ uk 0.995 → 0.993. Gating the Latin side on all six Latin models was measured too (recall 0.989) and rejected; the gate uses enabled layouts only, so a uk-only install typing Russian is not shielded — the hotkey teaches those words. Same-script (ru ↔ uk) decisions keep the current layout's score: there the other model is the alternative.
- Also looked at the garbage threshold for "tot"-class words (real English words that read as Russian): −2.2 instead of −2.5 costs +0.02–0.04% false positives on en/de ↔ ru and gains nothing measurable on the lists; left at −2.5, the learned words cover "tot" after one hotkey.

---

## After v1.3.11 — Leipzig corpora tried for all eight models, not shipped

- Hypothesis: the subtitle-only lists (50k words) starve the models of normal prose, which is why the ru model underrates "ы" words ("тысяча" −3.00). Built every model from a 1 : 1 : 1 mass-normalized mix of the subtitle list, Leipzig News 2024 (1M sentences) and the most recent Leipzig Web crawl for the language (`scripts/trigram/merge.py`; uk re-filtered through dict_uk), then measured against the shipped models with the same scripts.
- Result: nothing to ship. Cross-script pairs with ru/uk: recall equal or 0.001– 0.002 lower, false positives equal or slightly higher, for all six Latin languages. ru ↔ uk same-script recall down (0.345 → 0.305 into ru, 0.253 → 0.200 into uk). "тысяча" −3.00 → −2.83, still garbage; "рыба" unchanged; "ё" words down ("всё" −1.53 → −1.75, "ещё" −1.75 → −1.97) because the press writes "е"; weighting subtitles 2 : 1 : 1 softens but does not reverse it. de ↔ en within Latin 0.971 → 0.960, fr/es unchanged.
- Weights on the shared trigrams (100 % of the old ones survive): mean |Δ| 0.6, a fifth of them move by more than 1 (the size of a margin), no systematic shift. The first build also taught the Cyrillic models Latin trigrams from the web crawl (88 third-letters in ru instead of 69); `merge.py --script` now drops words outside the language's script. The "ы" weakness is structural (the pronoun "ты" owns the "ты" context under frequency weighting), not a corpus-size problem.
- Kept: `merge.py` (with `--script`, `--weight`) for the next attempt; the shipped models are unchanged. Data: Leipzig 1M archives are CC BY, ~200 MB each, public downloads cap at 1M sentences.

---

## v1.3.11 — hotkey cycle, target after undo, pl/pt models (2026-10-11)

- Tagged `d3e331e`; notes `docs/release-notes/v1.3.11.md` + `-windows.md`. Contents: the "After v1.3.10" blocks below.
- Key-rotation mistake, found by the owner on 1.3.8 → 1.3.11: "The update is improperly signed". 1.3.8 (the transition release) already embeds the new SUPublicEDKey, so every later item must be signed with the NEW private key; 1.3.9, 1.3.10 and 1.3.11 had been re-signed with the OLD one (the transition recipe applied once too often). Fixed: `resign-appcast` takes `key=next` and replaces an existing signature; `build.yml` now signs with `SPARKLE_ED_PRIVATE_KEY_NEXT`; 1.3.11's item re-signed with the new key. Users still on ≤1.3.7 would see the same error on 1.3.11 (one signature per item): every item is now marked informational for installs below 1.3.8 (`scripts/appcast-informational.py` in `build.yml`, applied by hand to the live 1.3.11 item), so they get "a new version is available" with the release page as the link instead.

---

## After v1.3.10 — the Cmd+C fallback restores every clipboard flavor

- The hotkey's Cmd+C fallback (apps without an Accessibility selection, e.g. Electron) saved only the pasteboard's string flavor and put that back: a copied image or file was wiped, rich text came back plain, and an old text copy (Universal Clipboard from a phone included) resurfaced as the only content. Now every pasteboard item with every flavor is snapshotted and restored.

---

## After v1.3.10 — the Globe double is counted once

- The doubled first letter after a Globe switch (TextInputSwitcher re-posting the key its HUD held; see "After v1.3.8") turned out to reach the app once but the auto tap twice: "после гтвщ" buffered as "ггтвщ", the fix erased five characters for four on screen and typed "uundo" — space gone, letter doubled. Caught with three layouts enabled (Globe cycles ABC → Birman ru → uk, so the first letter of the next word lands on a Cyrillic layout).
- Fix in the auto tap: a keyDown with the same key code as the last fed one, within 300 ms, whose `eventSourceUnixProcessID` belongs to `com.apple.TextInputSwitcher`, passes through to the app untouched and is not fed to the word buffer. Dropping it was rejected earlier for the case where the physical press never reaches the app; counting it once is right either way. Not unit-testable (CGEvent); verified by the trace pattern only.

---

## After v1.3.10 — hotkey press-again cycles the layouts

- With three or more layouts the hotkey's first pick can be the wrong one, and the only recourse was undo + switch + hotkey. Now a repeat press within the undo window retypes the original into the next layout, and the press after the last reading is the undo. Engine `retypeAlternatives` (distinct conversions of the typed text into every other enabled layout, ranked by the destination model, modelless layouts last); macOS `performRetarget` reuses the undo's reselect and carries `learned`/`autoWords` so the final undo still unlearns. Two layouts: unchanged. Double-tap hotkeys: unchanged (no cycle, no undo). Auto-corrections: no alternatives, second press = undo.
- After an undo (or a retarget) the hotkey did nothing without a selection: the undo reset the word buffer, so `hotkeyTarget` was empty. Both apps now hand the restored text to `AutoRun.remember`, which keeps it whole (spaces and punctuation included) as the hotkey target until the next key, nothing visibly selected. Replaying it through the word buffer was tried first and split "б§kj" at the "§", shrinking the target to "kj".

---

## After v1.3.10 — hotkey past a same-script twin layout

- With three layouts where two share the script and the keys (US + Polish Programmers + a Cyrillic one), the hotkey from the Polish layout picked the positional target (US), converted nothing (same keys) and gave up; from US it picked Polish, same result. `planRetype` now falls back to the other-script target when the positional pick changes nothing. Test `testPlanFallsBackToTheOtherScriptPastASameScriptTwin`.
- Polish and Portuguese trigram models added (`pl.txt`, `pt.txt` from the FrequencyWords 50k lists, same `gen.py`): a Polish or Portuguese layout paired with a Cyrillic one had no auto-correct at all (the engine needs the current layout's model). Cross-script eval at the shipped thresholds, EN key rows as the Latin map: pl ↔ ru recall 0.995 / fp 0.03%, pl ↔ uk 0.995 / 0.05%, pt ↔ ru 0.996 / 0.07%, pt ↔ uk 0.996 / 0.05% — on par with en (0.994 / 0.1%). Belarusian still missing: its subtitle list needs a dictionary filter like uk.

---

## v1.3.10 — learned words, trigram layout choice, uk ↔ ru opt-in (2026-10-10)

- Tagged `b738f35`; notes `docs/release-notes/v1.3.10.md` + `-windows.md`. Still signed with the old Sparkle key (rotation due ~2026-10-22), appcast item re-signed by `resign-appcast` and verified on `gh-pages`.
- Contents: the "After v1.3.9" blocks below — learned words (`b420bf1`, `adca40f`), Windows port (`d74e8ef`, `50ec676`, `da58159`, `e41b174`), trigram layout choice and the experimental uk ↔ ru option (`39018b2`, `f166c86`, `75c5c78`), the dict_uk-cleaned uk model (`8960ec5`).

---

## After v1.3.9 — the Ukrainian model cleaned of Russian

- The uk FrequencyWords 50k list (OpenSubtitles) is 18 753 of 50 000 words and 25.5% of the mass Russian ("что", "ты", "это", "как" are in its top 10). That is why the uk model read Russian as plausible. `scripts/trigram/filter.py` keeps only words dict_uk (brown-uk, 3.9 M word forms) knows; `gen.py` then gives 31 095 words, 7 704 trigrams, 34 third-chars (was 49 420 / 15 379 / 74: ы, э, ъ, ё and Latin letters are gone). File 221 KB → 115 KB.
- Measured. Cross-script uk ↔ en at the shipped thresholds, 7 110 positives / 7 110 negatives from the list and en_50k: recall 0.993 → 0.994, false positives 10 → 9 (a holdout-trained variant: 0.992 / 23). Same-script set (70 wrong-layout, 85 right-language words): 33 → 36 converted, 0 → 0 false. Russian words typed on the uk layout: "что-то" uk −1.42 → −5.56 (fires), "как-то" −1.72 → −2.54 and "пожалуйста" −2.12 → −2.98 now count as garbage but miss the 1.5 margin against the ru model; "двигатель" stays (ru −2.46).
- The raw list reproduces the previously shipped model byte for byte, so the generator is unchanged; only the input is.
- Margin per target language (`autoSameScriptMargins`): the cleaned uk model is strict, the ru model loose, so the directions differ. Sweep on 6 000 Russian + 6 000 Ukrainian words from the lists: typing Russian on the uk layout — margin 1.0 gives recall 0.345 at 3/6000 false (1.5: 0.293, 1/6000); typing Ukrainian on the ru layout — 1.0 gives 11/6000 false ("пыль" among them), 1.5 gives 4/6000. Shipped: into ru 1.0, into uk 1.5. Hand-picked set: 46/78 converted ("кто-то", "как-то", "пожалуйста", "хорошо" now switch), 1/117 false ("сіно"). Still plausible Ukrainian to the uk model: "привет", "почему", "нужно".
- Tried and rejected: damping the word-frequency weight in `gen.py` (sqrt, log instead of raw count) to stop "ты" (the pronoun) swamping the "ты" context, which sinks "тыс" to −4.6 and "тысяча" to −3.0 in the ru model, so "тісяча" typed on the uk layout misses the margin (0.50 of 1.0). Regenerated all six models each way: ru/uk ↔ en unchanged, de/fr/es ↔ en recall down (0.61 → 0.46 → 0.40 for de), same-script recall down, and "тысяча" itself worse (−3.25 sqrt, −3.54 log). The generator stays as it is; a larger Russian corpus is the remaining lever for "ы" words.

---

## After v1.3.9 — auto mode converts between Cyrillic languages

- `decideAutoTarget` took only layouts of the other script. Now same-script layouts of another language are candidates too (ru ↔ uk: "ъжа" → "їжа", "єкран" → "экран"), under the usual gates plus `autoSameScriptMargin` 1.5 instead of 0.5: with 0.5 the Russian model's low scores for "ы" words sent "рыба", "дым", "пыль" to Ukrainian.
- Eval (scratch, real models, the four-letter ru/uk key difference): 30/54 wrong-layout words converted, 0/68 right-language words touched. Misses are words plausible in both languages ("місто"/"мысто", "дім"/"дым") and the uk → ru direction, where the Ukrainian model accepts most "і" words.
- Same-language pairs (ru / ru-PC) are never candidates: the text would not change.
- A word without the layouts' distinctive letters ("мабуть", "дякую" on the Russian layout) converts to itself: the engine returns it unchanged and both apps switch the layout only, no retype, no undo record. Needs the same 1.5 margin, so "якась халепа" (uk −2.58 vs ru −3.26, and a tie) stays.
- Known ceiling, uk → ru: the Ukrainian model reads common Russian words as plausible ("что-то" −1.42, "двигатель" −2.59, "пожалуйста" −2.12), gaps of 0.1–0.3, so typing Russian on the Ukrainian layout never switches back. A threshold cannot fix it; the uk model needs a cleaner corpus or a discriminative weight against ru trigrams in `scripts/trigram/gen.py`.
- Windows Settings: the learned-words buttons sit flush right like Exceptions….
- Windows: "Ybrmt" buffered as "ybrmt" and converted to "никте". The low-level hook translated keys with `GetKeyboardState`, which reflects the hook thread's own input queue, where Shift is never down. The live Shift/Ctrl/Alt state from `GetAsyncKeyState` (and the CapsLock toggle) is now overlaid before `ToUnicodeEx`.
- Shipped as an opt-in marked experimental (Settings → "Between similar layouts (uk ↔ ru)", `autoSameScript`, engine `sameScript:` default off): the miss rate above is too high to call it a feature. Custom layouts count by their declared languages (Ilya Birman's Russian Typography reports "ru").

---

## After v1.3.9 — the hotkey picks the layout by trigram score

- With several layouts of the other script enabled (ru + uk, en + de) the hotkey chose by position (`pickTarget`: the first, or the second). Now `planRetype` converts into every candidate and keeps the one whose language model reads the result best (`bestConversion`, length-weighted mean word score); the "switched after typing" path chooses its source layout the same way under the current layout's model. Only installed layouts' models are consulted; `pickTarget` stays as the fallback without models. Auto mode already chose its target this way.

---

## After v1.3.9 — learned words: the hotkey teaches auto mode

- Trigram-only detection has a known ceiling: a short word of rare letters loses to a substring of a frequent word in the other language ("учше" scores −1.94 in Russian, "exit" −2.41 in English), and a Russian word typed against a Ukrainian-only setup ("c,hjc" → "сброс", uk −3.41) fails the punctuation gate. A language dictionary is off the table by design, so the fix is the user's own verdicts: the hotkey already marks every auto-mode miss.
- Engine: `LearnedVerdict`, `learnedKey` (lowercased, trailing non-letters dropped), `hotkeyMisses` (words of a hotkey conversion that `decideAutoTarget` would leave), and a `learned` closure on `decideAutoTarget` — `keep` wins before any gate, `convert` bypasses garbage/margin/punctuation gates. The short-word neighbour rule still applies.
- macOS: `convert()` learns misses with auto mode on; the undo of a hotkey conversion forgets them, the undo of an auto-correction records `keep`. Settings: "Learned words: N" with View… (sheet, Remove) and Reset (confirmed: irreversible user data). Nine new `settings.learned.*` keys in all 12 languages.
- A short hotkey conversion ("jr?" → "ок,") is a miss too, and a learned word is fixed alone: `AutoRun.plan(trusted:)` skips the neighbour rule for it.
- Side fixes found on the way: a language change kept the cached sheets in the old language (now dropped); the version footer was hardcoded English; "Also fix on Enter" lost its "also" in all languages; the Settings window opens without the zoom animation.
- Security review after the push: learned words are persisted plaintext, and the hotkey path had no secure-field check, so a password converted in a password field would have been stored. Learning now runs under the same `isAutoExcluded` gate as auto mode (password fields, deny-listed apps).
- Windows port (same day): learned words and the uk ↔ ru option wired — registry `AutoCorrectLearned` / `AutoCorrectKept` (REG_SZ) / `AutoCorrectSameScript` (REG_DWORD), hooks on both hotkey paths and both undo paths, Settings checkbox plus "Learned words: N" with a confirmed Reset. A "View…" list window (`WinLearned.swift`, a copy of the exceptions editor with a two-column list view) followed. Built in the UTM VM, hand-testing pending. The port also exposed a macOS bug: the view list paired a miss with the wrong output word when an earlier selected word was not a miss (fixed).
- Rejected on the way: a typing-series history of judged words (the hotkey itself is the signal) and a pause-based series boundary (a pause is thinking, not proofreading).

---

## After v1.3.8 — two short words in a row are fixed together

- Auto mode trusted a 1–2 letter candidate only next to a long one, so a chain of short words ("пщ ещ еру" for "go to the") was never fixed: each short word replaced the previous pending one and a correct word after them dropped it.
- `AutoRun.planFix`: a short candidate right after a pending one of the same script commits both in one edit; the chain then continues under the existing "short after committed" rule. Test `testTwoShortWordsInARowAreFixedTogether`.
- By design: one pending short word followed by a correctly typed word after a manual layout switch ("пщ to the") is left alone — the hotkey covers it.

---

## After v1.3.8 — the doubled first letter is macOS, not reLayout

- Closes "the doubled first letter" (below, after v1.3.5). Rebuilt the per-key trace (uncommitted, removed after) with each keyDown's source pid, keyboard type, autorepeat flag and delta time. Seven duplicates caught in daily typing (`ґґ`, `сс`, `уу` …): each was a real keyDown from pid 0, then, right after a Globe press, a second keyDown of the same key code from `TextInputSwitcher` (keyboard type 91, pid of `/System/Library/CoreServices/TextInputSwitcher.app`), 30–200 ms later and typed in the new layout (`kл`). reLayout held nothing at the time (`pending=0`).
- Reproduced with reLayout quit, via a listen-only tap logging key codes and source pids only: one injection in ~25 Globe switches, none in ~50 more on purpose (double/triple Globe + letter) — intermittent, trigger not found.
- Not filtered: the switcher probably re-posts keys it swallowed while its HUD had the keyboard, and a tap cannot tell whether the physical key also reached the app, so dropping the injected copy could lose a letter. Workaround for a user who hits it: switch input sources with Ctrl+Space instead of Globe.
- Seen on macOS 26.7.1 (25G241). The listen-only tap is kept as `scripts/keyspy.swift` to re-check after a macOS update (27+): if no `<<< INJECTED` line shows up over a day of Globe switching, Apple fixed it.

## v1.3.6 — terminals: hotkey on the typed word, no Enter follow-up (`44ef948`, notes `a68e73d`)

- The typed-word buffer is fed everywhere, so the hotkey with nothing selected already worked in macOS terminals. Windows blocked the hotkey in consoles outright (selection read sends Ctrl+C); now a console converts only the typed word, never a selection or the clipboard. Verified by hand in the UTM VM.
- The Enter follow-up could misfire in a terminal: a silent command (`ssh host`) leaves just the line break for >75 ms, which reads as `.newline`, and the backspaces would go to the running program. Skipped where the focused text view's `AXValue` is not settable (Terminal, Ghostty) — a field property, no app list; kitty reports a settable value like a normal field and stays covered only by the default exclusions. Windows skips it via `foregroundIsConsole()`.
- Probed later: Warp (non-settable `AXTextArea`, no `AXStringForRange`) and WezTerm (focus reports the `AXWindow`, no text element) are skipped too. iTerm and Alacritty not probed.

## After v1.3.5 — the doubled first letter (`ччасть`), investigated, not fixed (macOS)

- Report: auto mode sometimes turned a word into one with its first letter doubled (`xfcnm` → `ччасть`). Caught once in a trace (Claude desktop): the buffer held `rкакю`, the mixed-word reading converted the Latin head, and `ккакю` was typed over 5 erased characters. The field there is unreadable over AX, so whether the stray head was on screen or only in the buffer stayed unknown.
- Measured over two days of traced typing: after a Globe press the current input source reported by TIS lags ~0.5 s — the next two keys still read in the old layout (`зуpr` buffered for `pepr`), while the event's own string lags further. Harmless when the lengths match: the mixed-word reading converts the stale head and erases exactly the typed length. No duplicate or phantom key events were seen (2085 keys, 2085 events).
- Likeliest reading of the catch: a typo right after Globe, three backspaces for four letters, the word retyped — so the doubled letter was already on screen and the fix retyped it unchanged. Unconfirmed; the trace instrumentation (buffered `dbg`, per-key keycode/event/layout lines, backspaces, held/replayed keys, the field tail after a fix) was reverted. If it recurs: rebuild it and catch the case in an app whose field AX can read.

## After v1.3.4 — VS Code selection on Windows

- The hotkey in VS Code converted a line the user never selected. VS Code reports no selection over UI Automation unless its accessibility support is on, and `Ctrl+C` with nothing selected copies the whole line, which the old guess (does the text end in a line break?) could not reliably tell from a real selection.
- `copiedFromEmptySelection` reads the mark Chromium puts on its own copy (`isFromEmptySelection` in its clipboard metadata, the same signal the macOS app uses); the trailing-newline guess stays as the fallback when the mark is absent. `performRetype` now prefers the word it saw typed when UIA reports nothing selected, and asks the clipboard only when there is no such word.
- Verified in the UTM VM on a worktree build off `dd997c6`: a real selection, a just-typed word with nothing selected, and a caret parked in existing text (which must do nothing). `cb9ce50`

## After v1.3.3 — the typed character comes from the layout, not from the event (macOS)

*(`b2eec3e`)*

- Auto mode read each typed character from the key event itself (`keyboardGetUnicodeString`). The tap sits at the head of the session tap, upstream of the window server applying the keyboard layout, so after reLayout switched the layout the event kept carrying the previous layout's letters while the app already inserted the new ones. Both reported symptoms are that one gap: a word typed as `ghjcnj` buffered as `просто` — a plausible Russian word, so the conversion never fired — and the mirror case buffered Latin for a word actually typed in Cyrillic and "converted" it into the text already on screen, retyping it unchanged.
- `layoutChar(_:)` now derives the character from the physical key and modifiers through the current layout's `strokeToChar` (Shift/Option via the event flags, Caps Lock as upper case). The event's string stays as the fallback for keys no layout maps: Return, Tab, dead keys, IME input. This matches what the Windows port always did (`ToUnicodeEx` with the focus window's HKL).
- Measured, not guessed: a debug trace comparing the event's character, the current layout's character and the text the app inserted, across TextEdit and a Chromium app, in both directions. The layout's character matched the screen every time; the event's did not. TIS was never the liar — two earlier fixes built on that assumption (layout inferred from the buffered characters, and the word re-read from the field over Accessibility) were dropped once the trace showed where the divergence came from; the Accessibility route is dead in Chromium windows anyway.
- The debug trace it took to find this is kept: the switch's TIS status (`selectLayout`), the applied fix, and the focused app on every `feed` line. `dbg` takes its message as an `@autoclosure`, so none of it costs anything in a release build.

## After v1.3.2 — hotkey converts the word being typed (both platforms)

- With nothing selected, the hotkey converts the word typed before the caret: the auto-mode `AutoRun` buffer (word + trail). The key monitor now feeds the buffer whether or not auto-correct is on; only the boundary/Enter corrections stay behind `autoMode` (macOS `autoFeed`, Windows `autoFeed`). Every reset condition is unchanged, so an empty buffer (after a space, a click, an arrow, a shortcut, a focus change) still means nothing to convert. macOS snapshots the buffer in `triggerHotkey` and `retypeTyped` erases it with `eraseBack`; Windows `retypeTyped` backspaces it and types the conversion with `typeText`. Undo works as for a selection. Verified in VS Code on macOS ("ghbdtn" → "привет" → undo; "a ghbdtn" → "a привет").
- Spaces after the word keep it the target (a word is usually finished with a space by reflex): engine `AutoRun.hotkeyTarget` = the word being typed, else the last word + the count of spaces after it; the hotkey erases word + spaces and types the conversion + the same spaces. Any other key after the spaces, Tab/Return, and any conversion (`plan` drops it on a fix; platforms reset after hotkey and undo) end it; backspacing all the spaces rejoins the word and drops `previous` so the short-word rule cannot pair the word with itself.
- macOS: two typed spaces fired the system's "period with double-space", which VS Code applied at the wrong place ("ghbdtn  " → "прив.  т"). `typeUnicode` now sends a run of spaces as one event. Verified in VS Code with auto-correct off: one and two spaces, each with the undo.
- Unknown on macOS: whether a Carbon combo hotkey's keyDown reaches the session tap first — if so its Cmd/Ctrl reset empties the buffer before the hotkey fires. The default modifier-tap hotkey is unaffected; on Windows the hook swallows the combo before `autoFeed`.

## After v1.3.1 — macOS: line breaks and empty selection in VS Code

- A line break retyped by the hotkey vanished in VS Code: a lone Unicode `\n` key event inserts nothing there (tested: per-character `\n` joined the lines, `\n` inside a multi-character event did not). A triple-clicked line lost its break, two selected lines were joined, and the press-again undo then selected one character too many and ate the break before the line. `typeUnicode` now sends a line break in one event with its neighbour.
- With nothing selected, VS Code's Cmd+C copies the whole caret line, which the hotkey converted. The text is identical to a triple-clicked line; only VS Code's clipboard metadata (`"isFromEmptySelection":true` inside `org.chromium.web-custom-data`) tells them apart, so `copySelection` treats that copy as no selection. Verified end to end in VS Code: one line, two lines, no selection, each with the undo.
- Cmd+Z after a hotkey retype still undoes in pieces in VS Code: each synthetic key event is its own undo step there (20-character events only cut the count). One step would need a paste, which the no-clipboard write rules out.

## After v1.3.0 — macOS: auto-correct in VS Code

- Auto-correct in VS Code (Electron) could leave the wrong word half-erased: "ЬфсЩІ " became "ЬфсЩMa", and Cmd+Z showed "ЬфсЩMacOS". VS Code applied one delete, then the retyped text, then the remaining deletes. The deletes went out as one unpaced burst, 10 ms ahead of the text. `eraseBack` now paces them (1.5 ms each) and waits 30 ms before typing; it is shared by `autoCorrect` and the Enter follow-up. A synthetic replay did not reproduce the bug; the user confirmed the fix on a dev build.

## After v1.3.0 — Windows fixes

- Disabled check-box titles in Settings read clean in dark mode (`1c4ebe0`): a disabled static ignores WM_CTLCOLORSTATIC and draws etched text, smeared on the dark background ("Also fix on Enter" while auto-correct is off). Only the box is disabled; its title stays enabled and is painted gray. Checked in the UTM VM in both themes.
- The VK_PACKET batching limit is recorded as an observation, not a documented rule (`148416d`).

## v1.3.0 — Windows port (preview), shared engine, selection-only hotkey

Released 2026-09-19 (tag `v1.3.0` on `ce2e535`, 50 commits from `5b51064`). The frozen Windows MVP was audited, rebuilt to feature parity with macOS and shipped as a preview; the platform-free logic moved into the engine; the hotkey became selection-only on both platforms. Entries below run oldest-last within the block.

- Release: macOS dmg/zip + Sparkle appcast + Homebrew cask, and — first time — the Windows installer and portable exe for x64/ARM64 (CI build `35401084438`). Notes split per platform: `docs/release-notes/v1.3.0.md` (macOS, Sparkle window) and `v1.3.0-windows.md`, one line per bullet (hard wraps rendered as `<br>`); the published release body and the appcast item were corrected by hand (`a7e3669`, gh-pages `c9b6cc1`). `.claude/commands/release.md` updated for both.
- Landing page (`index.html` on `gh-pages`, `95907cd`): macOS and Windows downloads (the visitor's OS picks the primary button), per-platform install sections, the stale "Nothing selected? grabs the line" item replaced. Backlog (`a7b13d5`): a Windows default hotkey closer to macOS', and a Windows keyboard in the demo.
- Dev loop: Windows builds and runs in the user's UTM VM over SSH (`scripts/build-windows.ps1`, ~30 s vs ~6 min on CI), launched into the desktop session with a scheduled task; `-DebugLog` adds the keystroke diagnostics.

### Windows port — audit fixes, batch 1

An audit of the frozen Windows port (written by an older model) found 15 bugs and 31 risks. The first batch fixes input and layout handling:

- Layout maps skip numpad VKs and probe modifiers before keys, so `.`/`,`/`/` convert and plain strokes win. Layouts compare by the full HKL, not the LANGID.
- Waits pump messages (`pumpWait`) instead of `Sleep`: the low-level hook runs on the same thread, and Windows drops a hook that keeps timing out.
- Ctrl+C read polls the clipboard sequence up to 500 ms and retries `OpenClipboard`. A copy ending in a line break counts as "no selection" (VS Code/JetBrains copy the whole line). Non-text copies no longer fall back to Shift+Home over the user's selection.
- Home/Right go out with scan codes and the extended bit (NumLock broke Shift+Home).
- The combo key is swallowed; Alt/Win combos inject mask key 0xE8.
- Modifier wait covers Win and aborts on timeout. A blocked `SendInput` skips the layout switch. A named mutex keeps one instance.
- Batch 2: layout maps cached per HKL (built once, not on every press). A failed `SetWindowsHookExW` shows an error and exits instead of running without a hotkey. The hook stays on the main thread: with `pumpWait` and the cache there is no long stall left, and a hook thread would share hotkey state across threads.
- Batch 3: tray icon re-added on `TaskbarCreated` (Explorer restart, early autostart); `WM_NULL` after the tray menu; launch-at-login counts only when the Run value points at this exe, and is disabled in the portable build (CI puts a `portable` marker in the SFX). Settings frees its `HFONT` on `WM_NCDESTROY` and re-reads the checkbox after each toggle. CI: SFX stub from the hash-pinned LZMA SDK 26.03 (plain `7z.sfx` ignores `RunProgram`; 7-Zip Extra has no SFX stubs), app-local MSVC CRT, `gha-setup-swift` pinned to a SHA, `ref_name` passed via env, `core.yml` gets `workflow_dispatch`.
- Batch 4: no conversion in terminal windows (Ctrl+C would interrupt the program). Line breaks type as a real Enter, not a VK_PACKET U+000D — so a break inside a one-line field submits it. A bare Alt/Win tap hotkey replays its swallowed release behind mask key 0xE8. Layout read and switch go through the focused window (`GetGUIThreadInfo`, for UWP). `keyName` sets the extended bit right.
- Batch 5: the user's clipboard is saved before the Ctrl+C read and restored after it (memory-backed formats only, up to 64 MB; the tray window owns the restore; tagged `ExcludeClipboardContentFromMonitorProcessing` to stay out of Win+V history).
- The rule is now both platforms': macOS lost both Shift+Cmd+Left line grabs, the `lineGrab` branch of `convert()` and the Cmd+X read that existed only for them (`6317f9d`). A shipped behavior is gone with it: after typing a word, the hotkey no longer fixes it unless it is selected — that case returns with the auto mode and its typed-word buffer, whose agreed rules are: on by option only, fires on space/Enter/Tab, resets after firing and on arrows, a mouse click or a focus change. Modifier combos still to decide.
- UIA needed `objbase.h` before `uiautomation.h`: `WIN32_LEAN_AND_MEAN` keeps it out of `windows.h`, and the `interface` keyword was undefined (`0af53e4`). Green on x64 and arm64 (run 35277002142).
- Nothing here is hand-tested yet; only the macOS engine tests (54) run, and they cover neither `convert()` nor the read paths.
- Hand test on Windows (UTM, arm64): Enter follow-up, hotkey recording incl. double tap, tray and autostart OK. Undo "didn't work" because the hotkey was a double tap, where undo is off by design (as on macOS). Password fields were corrected on Google's login page: the check ran only on a focus-window change, and a browser page is one window — it now runs as each word starts (one UIA call per word; a password never enters the run), matching macOS' per-evaluation AX check.
- Windows Settings polish: the hotkey field is a button (no selectable text or caret; click/Space records, losing focus cancels); the window width follows the widest row, like the macOS window; the update check and its menu item exist only in release builds (a numeric version) — local "dev" and CI's "0.0.0-dev" skip it. The tray glyph follows the taskbar theme like the macOS menu-bar icon: two new icon resources (2, 3) built from `Resources/for-{light,dark}-text-1024.png`, picked by `SystemUsesLightTheme` and swapped on WM_SETTINGCHANGE "ImmersiveColorSet". Tap sequences stay at ×2: five Shift presses open Windows' Sticky Keys prompt. Settings, Exceptions and the tray menu follow the theme too (`WinTheme.swift`, `native/relayout_theme.cpp`): a DWM dark title bar, the system's DarkMode_Explorer / DarkMode_CFD control styles, background, text and 1 px separators painted in the theme's colors, and the tray menu via uxtheme's undocumented SetPreferredAppMode (ordinal 135; a no-op if missing). A themed check box draws its title black in dark mode, so each title is a separate label that clicks its box. Settings' logo stays the app-icon tile in both themes, as on macOS (a themed bare glyph was tried and rejected); both windows rebuild on a theme switch — once, 300 ms after the burst of setting broadcasts and only if light/dark really changed, with painting held off (WM_SETREDRAW) and one redraw after; tearing the controls down in view flickered. Settings' logo was then settled as the app-icon tile in contrast to the window: a dark tile with white letters in light mode, the app icon's light tile in dark mode (resources 4/5, drawn like the macOS icon in build.sh). The keystroke diagnostics log is compiled into DEBUG builds only (`scripts/build-windows.ps1 -DebugLog`); a release exe no longer contains it, matching the macOS rule for dbg(). The local build script stamps the About link's repo from the origin remote, like scripts/build.sh, and restores Identity.swift afterwards.
- Windows unfrozen: `build-windows` now also runs on `v*` tags and attaches the installer and portable exe (x64, arm64) to the Release, versioned from the tag. Still unsigned. A light update check replaces auto-update for now (`WinUpdate.swift`): GitHub's latest release a minute after start and daily, over WinHTTP (not in Swift's WinSDK module, so `relayout_http.cpp` joins the UIA code in the C++ target, renamed `RelayoutNative`, `windows/native/`); a newer one (engine `isNewerVersion`, tested) is announced once per version in the tray and listed at the top of the menu, which opens the release page; "Check for Updates…" checks on demand. Dev builds skip it. The tray menu now matches macOS: Check for Updates…, Settings…, Quit — launch at login moved to Settings only.
- Typing is real keys now (`typeText`): the focused window is switched to the target layout first (polled until `GetKeyboardLayout` agrees, ≤300 ms), then the text goes out as that layout's key presses (+Shift/AltGr) in one SendInput batch. VK_PACKET could not be batched: a busy Windows 11 Notepad read the same character for several presses ("цштвщц оооооо …", "xnjnj" -> "ооото", and a character sent right after a packet space became a space). Undocumented; the explanation we worked with — one pending packet character per thread, overwritten before the app reads it — is an inference, and the tests ran in UTM (QEMU, Windows on ARM), so virtualization may carry part of it. Pacing only made it rarer and typed slower than a hand. Characters the layout lacks fall back to Unicode events paced at 1 ms (`timeBeginPeriod(1)`, winmm). Line breaks, spaces and tabs are real keys everywhere. Undo types the original the same way in the source layout.
- The UTM "aaaa" floods came from the reLayout on the Mac host: its auto mode corrected what it saw typed into the UTM window, and UTM forwarded the Unicode events' key code 0 — kVK_ANSI_A — to the guest. Quitting it on the Mac stopped them (confirmed twice). VM and remote-desktop apps are now default auto-correct exceptions on both platforms (macOS: UTM, Parallels, VMware Fusion, VirtualBox, Microsoft Remote Desktop; Windows: Hyper-V's vmconnect, VMware, VirtualBox, mstsc, msrdc) — removable and extensible like the terminals. A first cut hard-coded them outside the list and off for the hotkey too; the user rejected it (a new VM would be missing, and one may want reLayout on in a VM). New defaults reach a saved list once each via the engine's `mergeExclusions` and a "seen defaults" record, so a removed entry stays removed. The hotkey ignores exceptions, as before. An ⓘ in the Exceptions window (both platforms, key `settings.exc.info` in all 12 languages) says why a fresh install already lists apps. Auto mode in Windows consoles now follows the list alone (the hard-coded console check went), as on macOS: remove a terminal and auto-correct works there from the typed-word run. The hotkey stays off in consoles: typing goes to the shell's cursor, not over a mouse selection, so it can't replace a word in the middle of a line. The Windows Exceptions window became a real list like the macOS sheet (it was a text area of executable names): program icon and description (from the running copy or PATH, else a generic icon and the file name), "Exclude current app" (the last foreground program, tracked with a WinEvent hook), "Choose…" (the Open dialog), "Remove"/Delete, "Done"/Esc; every change saves at once. The inner title duplicating the caption became a one-line hint (`settings.exc.hint`, shown under the title on macOS too); the text-area keys were dropped from all 12 languages.
- Testing in UTM (QEMU, Windows on ARM): an endless "aaaa" after a Ctrl+Alt+R and once after typing with auto-correct off. Suspects: the 0xE8 mask key (now sent only for a lone Alt or Win — with Ctrl held, Alt's release opens no menu), or QEMU dropping a key-up. An opt-in log (`WinDebug.swift`, registry `DebugLog`=1) records every hook event with its injected flag and every SendInput batch to `%TEMP%\relayout-debug.log` to tell which.
- Windows Settings re-laid out after the macOS window: logo + bold name, launch at login, right-aligned gray captions for Language/Hotkey, a hotkey field that records on click (a bare-modifier tap waits 350 ms for a second tap: the double tap that macOS records as a tap sequence, so the separate checkbox is gone) with an ↺ restore button, auto-correct with an ⓘ tooltip when unavailable and Exceptions… on the same row, "Also fix on Enter" indented, and a centered gray footer. The Set/Reset/Close/Keyboard-settings buttons and the tagline went away; Esc closes. Six `win.*` keys became unused and were dropped from all 12 tables. Switching the language crashed on real Windows: the controls (the combo box among them) were rebuilt inside the combo's own CBN_SELCHANGE, so it returned into freed memory; the rebuild is now posted (`WM_REBUILD`) and runs after it. The ⓘ tooltip did not show on real Windows; it is now a rectangle tool on the window (the static lets the mouse through) instead of a tool on the static. A layout added while Settings was open went unnoticed (macOS reacts to the enabled-input-sources notification; Windows sends a background app none): the window now re-reads the layout list every 2 s and on activation, and rebuilds on a change.
- First run on real Windows (arm64): every string after the first `//` comment showed as its key. GitHub's Windows runners check files out with CRLF, and in Swift "\r\n" is ONE Character, never equal to "\n": the `.strings` comment skip ran to the end of the file, and `TrigramModel(text:)`'s `split(separator: "\n")` left each model one line — auto mode would never have fired. Both now split on `isNewline`; `.gitattributes` pins LF for `*.strings` and the models; two CRLF tests. The hotkey field got a themed sunken edge instead of a flat border, and Settings now says why auto-correct is unavailable (`settings.autoCorrectUnavailable` with the installed layouts) in place of its dead sub-options — macOS shows the same text in an ⓘ tooltip, which Windows can't do on a disabled control.
- Windows UI is localized from the macOS `Localizable.strings` (CI ships them as `lang/<code>.lproj` next to the exe; `parseStrings` in `Core/Strings.swift` reads them; a test checks every language carries every English key). 13 Windows-only keys (`win.*`) were added to all 12 tables. Settings got a language picker (system default + shipped languages by their own name) that rebuilds the window live. Also: Settings rebuilds itself on `WM_DPICHANGED`, Tab/arrows work in Settings and Exceptions (`IsDialogMessageW` in the loop), the tray icon loads at the small-icon size for the DPI, and the Settings class flag is set only when `RegisterClassW` succeeds.
- The hotkey's layout choice moved into the engine as `planRetype` (mixed word -> `fixMixedWord`; no current-script text -> convert back into the active layout; else `pickTarget`: the other of two, the first of many unless current is first, then the script of the rest of the text or the second). macOS lost its copies of `pickTarget`/`restTextLayout`/`mixedWordFix`; Windows swapped its simpler "other script, else the other one" rule for it. 6 new tests.
- Press-again undo is back on Windows (it was removed with the old MVP): a second hotkey within 1.5 s reselects what the last conversion typed and types the original back, for hotkey, auto and Enter fixes alike; off in double-tap mode. Any real key, a click or keys replayed after a fix end the window. A click now ends it on macOS too: undo reselects from the caret, and after a click that is no longer right after the typed text.
- `mixedWordFix` moved into the engine as `fixMixedWord` (both readings of a mid-word layout switch, trigram-scored; 3 tests) and now also serves the Windows hotkey for a single-word selection like "ghjсто".
- The typed-word run moved into the engine too (`AutoRun` in `Core/Auto.swift`): word material, the word/trail/new-run state machine, Backspace, the short-word rule with the erase/undo text of a swallowed preposition, and the Enter settle loop (`awaitSettledField`). macOS and Windows both drive it; 16 new tests. Drift it removed on Windows: digits now end the run, a mapped char or connector counts only before any trail, Backspace forgets the previous word once the word is empty, erase counts characters not UTF-16 units. Also fixed on Windows: AltGr (Ctrl+Alt) types instead of ending the run, Backspace during a fix un-types a held key, a replayed Return skips the Enter follow-up, and Shift survives on a re-sent boundary.
- Auto mode on Windows (`windows/WinAuto.swift`, opt-in): the keyboard hook feeds typed characters into a word buffer; space/Tab evaluates it through the shared `decideAutoTarget`; the fix is backspaced in, retyped, the boundary key re-sent and the layout switched. The buffer resets on Return, a click (a second WH_MOUSE_LL hook), a foreground change, any Ctrl/Alt/Win shortcut and after each fix; keys typed during a fix are swallowed and replayed. Trigram models ship next to the exe as `trigram/<lang>.txt`. Short words follow the macOS rule: a 1-2 letter word is only fixed next to a real conversion of the same script, either folded into the following long word's correction or right after a committed one. The Enter follow-up is ported too (sub-option "Also fix on Enter", on by default): Return is never swallowed; the field is snapshotted through a new UIA call (length, caret, selection, 64 units before the caret), the UI thread polls until three reads agree, and only the engine's `.newline` outcome deletes the break and the word and retypes the fix with a real Return. Auto mode also honours a deny-list of executables (defaults: terminals and editors; edited in a new Exceptions window, `windows/WinExceptions.swift`) and stays out of password fields, which UIA reports once per focused control, not per keystroke.
- The decision itself moved into the engine as `decideAutoTarget` (`Core/Auto.swift`, `57e57d4`) with five tests — macOS behavior unchanged, Windows reuses it.
- Batch 6 — the hotkey acts only on what the user pointed at. Selection is read through UI Automation (`windows/uia/relayout_uia.cpp`, one C++ target because Swift has no COM), the clipboard only when a control exposes no UIA text. The Shift+Home line grab and every guess at the word before the caret are gone: unselected text belongs to the (opt-in) auto mode and its typed-word buffer.
- Batches 1–3 built green on x64 and arm64 (runs 35251878493, 35253746849, 35254652193); not tested by hand yet.
- Open: `WM_DPICHANGED`, keyboard navigation in Settings, tray icon DPI, Authenticode signing; UI Automation read, caret-word narrowing, auto-correct, localization.

## v1.2.27 — Settings row order

Settings now read language → hotkey → auto-correct + "Also fix on Enter", as the user laid out from a screenshot of v1.2.26 (`ee73f91`).

## v1.2.26 — Enter fixes the word when it made a new line

Feature `5c411f7`. The user asked whether an app's handling of Enter (line break vs submit) can be told apart, after v1.2.24 stopped correcting on Enter.

- Not before the key: `AXTextField` never breaks lines, but chat inputs are `AXTextArea` too. After the key it can: a probe (`axprobe`, scratch) polling the focused element showed, for TextEdit, Notes and Telegram, count +1 / caret +1 / `"\n"` before the caret on a line break and an emptied field on a Telegram send. Vivaldi and VS Code answer `AXFocusedUIElement` with -25212 (Chromium/Electron expose no tree unless `AXManualAccessibility` is set — not done). The system capitalizes the word ~50 ms after the break appears (`test\n` -> `Test\n`), so the read must settle and the word compare is case-insensitive.
- Probe mishaps, both mine: stdout buffering lost the user's first run; `NSWorkspace.frontmostApplication` does not update without a run loop, which lost the second.
- Engine `enterOutcome(before:after:word:)` + `FieldSnapshot`, 15 table tests; any mismatch is `.unknown` = leave the text. macOS: `autoEnterFollowUp` reads the field before Return, `finishEnter` polls under the gate (25 ms, 3 equal reads, 0.5 s cap), then deletes break + word and retypes fix + real Return. Held Returns are not followed up (their "before" read would race the replayed key). Settings sub-option "Also fix on Enter" (`autoEnterNewline`, default on). Verified live by the user: TextEdit, Telegram (Shift+Enter fixed, two sends untouched), a Notes list item, Raycast unchanged.

## v1.2.25 — trailing layout-mapped char converts; auto-correct off for one-script layouts

Fix `39c23f0`, settings `41b5fd1`, tests `1d43a8d`. User reports: `rfhf,f[` (карабах), `vj]` (мої), `vj'` (моє), `vj«` (моё), `gj[j;` (похож) never converted.

- Cause: `autoWordCore` refused any word whose last char is not a letter — the "`pyf.` is `знаю` or `зна.`" ambiguity rule. Scores were never the blocker (`карабах` -2.64 ru against the -3.0 punct gate). Comparing the two readings does not work either: `зна` outscores `знаю`, `мо` outscores `мої`.
- The user's argument settled it: a wrong-layout typist errs on punctuation too ("привет," arrives as `ghbdtn?`), so a trailing mapped char is the key pressed. A first attempt allowing only Unicode Ps/Pi (`[`, `«`) was dropped for that reason.
- English guard: the core check strips trailing punctuation too. Probed via a temporary `--selftest` block on the live ABC + Ukrainian-PC pair: 80 English negatives ending in mapped punctuation, 5 false fires, all a 2-letter core plus `.` (`vs.` -> `мію`, `cf.`, `Ph.`, `Vs.`, `Lt.`). `autoEvaluate` now judges length without the trailing mapped run, so those (and `vj]`) take the short-word path: converted only with a neighbouring correction. The user accepted that standalone `vj] ` stays as typed.
- Known: `yj;` (нож) scores -3.5 and stays below the -3.0 punct gate.
- **Settings:** with every enabled layout in one script (ABC + German) auto-correct can never fire — the v1.2.11 calibration found Latin↔Latin not viable, so `autoDecide` only takes other-script targets. The checkbox is now shown off and disabled (stored preference kept) with an ⓘ tooltip naming the enabled layouts. Iterated with the user: a click popover and a hover popover were tried and dropped for the system tooltip with `NSInitialToolTipDelay` = 0 (app-wide).
- **`LayoutPairTests`**: engine over real `UCKeyTranslate` dumps (QWERTZ, AZERTY, Dvorak, Czech/Kazakh digit-row letters, Polish, Turkish ı, Mac vs PC Russian comma, Russian→Ukrainian, Belarusian ў, Serbian, Latin→Georgian/Greek/Hebrew/ Arabic). Probed but not fixed: Georgian/Greek/Hebrew/Arabic → Latin returns nil (`convertWrong` knows only Cyrillic vs not), `dominantScript` is nil for Greek text, Belarusian `'` is not auto-mode word material, Greek tonos is a dead key.

## v1.2.24 — auto-correct: punctuation trail, Return submits, stale run on click/shortcut

Shipped as `v1.2.24` from `main` (`54cd393`): the fix is `8a6e25d` (README and ARCHITECTURE synced in it), notes `docs/release-notes/v1.2.24.md`; CI `build` and `core` green, notes verified in the release body and the appcast. Started from the user report "`ltkfq?` does not become `делай,`"; the follow-ups were diagnosed with a `RELAYOUT_DEBUG` trace before any fix.

- **Trailing punctuation.** `?` is not word material on ЙЦУКЕН (it maps to `,`), so `autoFeed` cleared the buffer and the word was never judged. A first fix used a hard-coded `?!,.;:)` set and fired on the punctuation key; rejected by the user as a character table that breaks the layout-driven design. Now any punctuation/symbol after a word collects in `autoTrail`, the word is judged only at whitespace, and the trail is transliterated with it. `@`/`/` inside an address or path are never followed by whitespace, so they break nothing.
- **Return in Raycast** (trace: `sym` + Enter -> `інь`, wrong app launched). Two causes: the swallowed Return was retyped as a Unicode `"\r"` on key 0, which apps ignore, and the correction ran before the submit. Returning the real key alone still launched a search on the converted text. By the user's choice Return never corrects now; it only ends the run. Tab and replayed Return go out as real keys with Shift/Option (`typeKey`).
- **Held-key replay** typed all held text before feeding it, so a boundary inside the replay made the correction delete from the end of the screen, past its word. Each key is now fed before it is typed; keys after a firing boundary go back on hold. `boundaryTyped` removed.
- **"An earlier word appears at the start"**: the tap saw only keyDown, so the buffer and a pending preposition survived clicks, Cmd/Ctrl shortcuts and a chat Enter, and the next correction deleted text before the moved caret. Mouse-downs and Cmd/Ctrl combos now end the run.
- Open: `gateSince` is not refreshed across a chain of corrections (after 3 s the gate passes keys through); a click during a correction still replays held keys at the new caret; launchers still convert on space (no default exclusion).

## v1.2.23 — retype races closed, line grab converts one word, hyphen/apostrophe words

Shipped as `v1.2.23` from `main` (`6b2db27`): the fix is `9c9e92d`, README sync `46ce4d0`, notes `docs/release-notes/v1.2.23.md`. Reported by the user as "half a word converts, a space becomes the last character typed"; four independent causes, each reproduced or measured before the fix.

- **Hyphenated words never fired in auto-correct** (user report: `rfrjuj-nj` stayed as typed). Three separate gates rejected them: `autoFeed` treated `-` as punctuation and cleared the word buffer mid-word, `autoWordCore` demanded every non-letter map to a Cyrillic letter (`-` maps to `-`), and the trigram score was floor-dominated — the models come from a plain word list, so all three trigrams spanning a hyphen are unseen (floor -16.4 each). Now: `isWordConnector` (`-`, `–`, `—`, and NOT the apostrophe — that is э on ЙЦУКЕН) keeps the run alive when the buffer is non-empty, `autoWordCore` skips connectors, `autoDecide` treats such a word as pure-letter, and `TrigramModel.score` scores hyphen parts separately, length-weighted. Measured on the shipped models: `rfrjuj-nj` -> `какого-то` margin 8.3, `rjt-xnj` -> `кое-что` 10.5, while `e-mail` stays at 0.32 (below the 0.5 gate) and is left alone.
- **Same for the Ukrainian apostrophe** (`v\zrj` -> `мʼяко`), with one twist: it has no key of its own on a Latin layout, so the typed character is `\` and only the layout maps it to `ʼ` (U+02BC) — verified against the live Ukrainian-PC layout via `--selftest`. `mapsToConnector` reads that mapping, so `\` counts as word material in `feedsAsCyr`/`autoWordCore`, and `autoDecide` gates such a word as pure-letter (`pureFor`) instead of applying the mapped-punctuation floor — with the parts-scoring, `мʼяко` lands at -2.80 and would have failed the -3.0 gate. U+02BC/U+2019 are connectors; the ASCII `'` is not (it is э on ЙЦУКЕН).
- **Backspace desynced the word buffer from the screen** — the pattern the user isolated: type `g\'`, delete the `'`, type `æcf`, and only `æcf` converted. A keystroke that produces no letter ended the run (`autoBuffer = ""`), so a typo fixed mid-word split it in two; and had the buffer been kept instead, the retype would have deleted one character too many, splicing the fix into the text. Both failure modes are the same missing edit: `autoBackspace` now drops the last buffered character, and Option/Cmd+Delete (a word / the whole line) ends the run. Handled before the Cmd/Ctrl filter — Cmd+Delete used to slip past it untracked — and while the gate holds keystrokes, backspace un-types the last held character instead of reaching the app out of order.

- **The line-grab heuristic is gone** (user request). With nothing selected the hotkey grabbed the whole caret line and `lastWrongWindow` guessed which tail was "wrong" — anchor on the last letter, walk back over neutrals, stop at another script, trim a mid-word remainder. It guessed wrong on some lines and retyped text the user was not thinking about. Replaced by `caretWord(_:)`: the trailing run of non-whitespace, so mid-word punctuation (`кое-что`, `e-mail`, `d'jhl`) stays in the word. `convert` now also returns `replaced` (the run it actually converted) and `performRetype` narrows the grabbed selection to it — Right to collapse, then Shift+Left per character — so the head of the line is never retyped at all. Exception: the Cmd+X fallback has already cut the line, so there the head is typed back together with the conversion. Undo records whichever run was written.
- **The `a457c84` keystroke gate closed only one of four holes.**
- **Mixed injection points.** `postKey` posted at `.cghidEventTap` while `typeUnicode` posts at `.cgSessionEventTap` — two entry points into the same chain, the HID one upstream of the session one, so a delete posted first could be delivered after a character posted later. `autoCorrect` (deletes, then text) and `performUndo` (Shift+Left, then text) both depend on that order, with only a 10–20 ms sleep between them. `postKey` now posts at `.cgSessionEventTap`: one queue, FIFO. This is the likeliest cause of the half-converted words.
- **The boundary keystroke raced its own correction.** The space that triggers `autoEvaluate` was returned from the tap unmodified and travelled to the app while `beginCorrection` was already posting deletes for it. The tap now swallows a boundary key that starts a correction (`autoFeed` returns "consumed"), and `autoCorrect` deletes the boundary only on the replay path, where it really is on screen (`boundaryTyped`). Explains the "space became the last typed character".
- **The hotkey retype had no gate at all.** `autoPending`/`autoHeld` existed only in the auto-correct tap, and that tap was installed only in auto mode, so `performRetype` — a much longer sequence (AX read, Cmd+C/Cmd+X with 120 ms sleeps, per-character typing) — ran with the user's keystrokes flowing straight into the field being rewritten. The keyDown tap is now installed whenever the app is live (auto mode only decides whether keys also feed the word buffer), and `triggerHotkey` dispatches `performRetype` through `beginCorrection`.
- **Gate timeout.** With the hotkey path behind the gate, a retype that hangs on an unresponsive app would swallow keys indefinitely; the gate now passes keys through after `gateMaxHold` (3 s).

---

## v1.2.21 / v1.2.22 — release notes in the update window, typing race in auto-correct

- **The Sparkle "a new version is available" panel was blank.** `generate_appcast` was run on the archive alone, so the appcast item carried no `<description>` and the hand-written notes lived only on the GitHub release page, which the updater never shows. Fixed in `3e35f74`: `docs/release-notes/vX.Y.Z.md`, committed before the tag, is now the single source. The tag build prepends it to the release body (`gh release create --notes-file` alongside `--generate-notes`, so the auto `Full Changelog` link survives) and renders it through the GitHub `/markdown` API into `reLayout.html` next to `reLayout.zip` — `generate_appcast` embeds a `DOCTYPE`/`body`-less HTML sibling of the archive as the item description, so no markdown converter and no hosting for the notes are needed. Sparkle 2.6.4's `generate_appcast` reads only `.html`/`.txt` siblings (`.md` support is later than the pinned version), hence the render step. `/release` grew a step for the file; `RELEASING.md` documents the flow.
- **Fast typing raced the retype** (user report): keys pressed while a finished word was being corrected landed between the synthetic deletes and the retype, so the fix was spliced into the new text and the wrong characters got converted. The auto-mode tap was `.listenOnly` and `autoCorrect` runs async on `worker`, so nothing held the keystrokes back. Fixed in `a457c84`: the auto tap is now a `.defaultTap`; while a correction is in flight (`autoPending`, bumped in `beginCorrection` on the tap's thread before the dispatch) the callback swallows text-producing keys into `autoHeld` and returns nil, and `finishCorrection` types them back and re-feeds them through the word buffer once the queue drains. A replay that itself hits a word boundary just starts another gated correction. Only character keys are held — modifiers, Globe, arrows and delete always pass through, so a stuck correction can never freeze the keyboard.
- **Shipped as two tags on purpose** (to verify the appcast change against a real updater before the behavior change rode along): `v1.2.21` from branch `release/v1.2.21` (`5e9cb43`, notes machinery only, no engine/app change) and `v1.2.22` from `main` (`86171be`). Both CI `build` runs green; the notes were confirmed in the release body, in `appcast.xml` on `gh-pages` (`f3691e9`), and in the live Sparkle panel updating 1.2.20 → 1.2.21.
- **Note for future notes:** GitHub renders in GFM mode, so hard line breaks inside a bullet become `<br>` in the update window. Write each bullet as one long line.

---

## v1.2.20 — mid-word layout switch (auto-correct + hotkey)

- **`"ghj" + [layout switch] + "сто"` stayed `"ghjсто"`** (user report). Switching the layout in the middle of a word leaves ONE word carrying both scripts, and every auto-correct path assumed a single-script word: `convertWrong` (called from `autoDecide`) converts whole tokens through the active layout, so the Latin run `ghj` — typed on a layout that is no longer current — passed through unmapped, the score stayed junk, and nothing fired.
- **The Globe key itself broke the run.** Before any of the scoring mattered: `autoFeed` treated a keystroke that produces no character as "punctuation / navigation" and cleared the word buffer, and the Globe/fn layout switch is exactly such a key. So "ghj" was dropped at the switch and only "сто" — a plain Russian word — reached `autoEvaluate`. Empty input now returns without touching the run (⌘Space switching was already safe: Cmd-flagged events never reach the feed).
- **Fix — sub-word conversion.** New engine `convertScriptRuns(_:src:dst:)` converts every maximal run of `src`-script letters and leaves the rest verbatim. `autoDecide` gets a mixed-word branch that tries both readings of such a word: fix the pre-switch run into the current script (`"ghjсто"` → `"просто"`, target stays the current layout — no input-source switch) or fix the current-layout run into the cross-script candidate; each is scored under the model of the script it ends up in and must clear the usual margin. Mixed words carrying punctuation are left alone — the existing shape gates (`autoWordCore`) reason about a single-script word.
- **Hotkey path too.** `lastWrongWindow` anchors on the line's last letter and trims a mid-word remainder, so a mixed token windowed to nothing — the hotkey did nothing at all on "ghjсто". Two changes: engine `convertWrong` now routes a mixed-script token through `convertScriptRuns` (converting it whole dragged the already-correct half through an unrelated layout), and `convert()` intercepts the caret word (line grab) or a single-word selection with `mixedWordFix`. Which half is wrong is *not* decidable from the layouts: "ghjсто" wants its head fixed ("просто"), "мирqwerty" its tail ("мирйцукен"), and the two are structurally identical — head in the non-current script, tail in the current one. So both readings are scored with the trigram models and the better one wins (measured on the shipped models: просто −1.3 vs ghjcto −9.5; мирйцукен −5.8 vs vbhqwerty −10.6). No confidence gates there — unlike auto-mode the hotkey is an explicit user request. Windows keeps the `convertWrong` half of the fix; it has no trigram path of its own.
- Landed as `3534db4` (engine + macOS + tests), docs `c599b9d` / `31e38e9`. Released **v1.2.20**: ff-merge to `main`, tag pushed, hand-written notes + auto Full Changelog applied; tag `build` and `core` CI green, dmg/zip published, appcast + cask bumped. Confirmed live by the user on the dev build ("просто").

---

## v1.2.19 — auto-correct: short prepositions via adjacency

- **`"d ljhjut" → "d дороге"` fixed** (user report: "пропускает первый символ слова… как правило, предлоги"). Nothing was truncated — `дороге` was complete; the preposition `d`→в was simply left in the wrong layout. Three gates blocked 1-2 char words: `autoDecide` and `autoEvaluate` both required `count >= 3`, and engine `autoWordCore` separately requires `letters >= 2`. So every short preposition (в к с у на по за из от до …) never converted.
- **Fix — adjacency, not a blanket gate drop.** Measured trigram scores first (throwaway harness loading `Resources/trigram/{en,ru}.txt`): every wrong-layout preposition clears the garbage/margin gates by ~2.7+ (model pads `^^w$`, so short words score), while real English function words (`in on to is of`) score too high to fire — but a few short junk tokens (`vs`→мы) would false-fire if the gate simply dropped. So: `autoDecide` loses its `>= 3` guard and bypasses `autoWordCore` for pure-letter words (no punctuation ambiguity there); precision for short words moves to a new adjacency rule in `autoEvaluate`. A short candidate never fires alone — it's remembered (`autoPrev` run-state) and only converted when it borders a real same-script conversion. A following long word **swallows** a pending preposition into one delete/retype edit (folded into the undo record via `autoCorrect`'s new `swallow:` arg); a lone short junk token with no anchor is left untouched. One-neighbour lookback (a stacked pair fixes only the last preposition) — noted in-code with the widen-to-a-list path.
- Engine untouched (`Core/` unchanged); all logic in `macos/main.swift`. Tests 46/46 + engine 19/19 green. Commits `43e4b53` (fix), `13a8c60` (ARCHITECTURE note). Shipped as tag `v1.2.19`.

## v1.2.18 — auto-correct: layout-mapped punctuation joins the word

- **`",ßkj" → ",ыло"` fixed** (user report). Auto-mode's key monitor treated every non-letter as a word-boundary reset, but on ЙЦУКЕН `,`=б `'`=э `;`=ж `[`=х — so "было" typed on US arrived as `,skj`, only `skj` was evaluated, and the fix left the comma behind. The same half-mangle hit every б/э/ж/х-initial word ("это", "жизнь", "хорошо"). Now `autoFeed` buffers a punctuation char when an enabled Cyrillic layout reads its key as a letter (decided by the live maps, no char table), and a new engine-level `autoWordCore` vets the shape before conversion. Guards, all placed on measured model scores (not vibes): trailing mapped chars never convert (`pyf.` is both "знаю" and "зна." — the trigram score gaps overlap in both directions on common words, so the ambiguous case keeps the old no-fire behavior); ≥2 real letters (per-language floor deltas otherwise fire on `"..."` → `"ююю"`); plausible-core suppression (`'hello` keeps its quote); and an absolute converted-side gate `autoPunctPlausible -3.0` for punctuation-bearing words (real fixes score ≥ −2.6, junk that beat the relative margin like `e.g` → `уюп` scored ≤ −3.8). Letters-only words run the exact pre-change pipeline. Engine tests + macos tests + `ARCHITECTURE.md` updated (`db176d2`).
- Tagged **v1.2.18** via `/release` (ff-merge of `claude/autoreplace-bkj-ylo-ced3e8` into main at `b6696bf`): hand-written notes + auto Full Changelog; tag `build` and `core` CI green, dmg+zip published, Sparkle appcast deployed. Live-plumbing smoke (type `,skj ` with auto-correct on) still manual-only.

## v1.2.17 — copy (not cut) explicit selections: smart cut ate a space

- **Leading-space swallow fixed.** User report: in some apps, converting a selected word glued it to the previous one (`просто ckjdj` → select `ckjdj` → `простослово`). Only the clipboard-fallback path could do this: it read the selection via `Cmd+X`, and smart cut-and-paste (Word's default, `smartInsertDelete` text views) deletes an adjacent space together with a cut word — outside the selection, so the app eats it invisibly and the retyped conversion lands flush. The AX path was immune (type-over replaces exactly the selection), hence "sometimes". Fix: an explicit selection is now read via `Cmd+C` — copy keeps the selection and typing replaces exactly it, so smart cut never fires; `Cmd+X` stays only for the no-selection line-grab, whose selection starts at the line start (nothing before it to eat). The sequence is C-then-X at most — still no `Cmd+C+C` pair for DeepL's watcher, preserving the reason `60042a8` chose cut. Synced `ARCHITECTURE.md` + `README.md` in the same commit (`d7779a3`); the dou-ua article's fallback paragraph rewritten in the `articles` repo (`5c69f72`).
- Tagged **v1.2.17** with hand-written release notes + auto Full Changelog; tag `build` and `core` CI both green. Manual smoke in a smart-cut app (Word) still pending — the keystroke plumbing has no unit coverage.

## v1.2.16 — no-selection line-grab + recorder-scoped hotkey gate

- **Implicit line-grab narrowing.** Pressing the hotkey with nothing selected grabs the caret line, which mixes already-correct text with the wrong-layout tail. New `lastWrongWindow(_:)` (`Core/Engine.swift`) anchors the wrong script on the line's last letter, walks back over same-script + neutral chars, stops at the first letter of another script, and trims a mid-word remainder. `convert(_:lineGrab:)` converts only that window and types the correct prefix back verbatim — fixing `привіт ghbdsn` (active uk) from mangling into `ghbdsn ghbdsn` to `привіт привіт`. Target selection factored into `pickTarget()`. Pure string function → hermetic tests, shared with the Windows port (`a405580`).
- **Hotkey focus-gate rescoped to the recorder field.** The hotkey was muted whenever the Settings (or Exceptions) window was key, so merely opening Settings disabled it. Replaced the window-level gate (`settingsIsKey`/`gateOnWindow`/`refreshConfigGate`/`setConfigKey`) with a flag tied to the shortcut recorder's capture state (`recordingHotkey`, set by `ShortcutField.onRecordingChanged`). `finalizeSequence` re-applies the hotkey mid-recording while the field is still focused, so the gate holds that re-apply off until the recorder stops. The hotkey is now live everywhere except while it's actually being recorded (`a405580`).
- **Engine tests switched to Ukrainian fixtures.** `EngineTests.swift` + `macos/tests.swift`: fixture key S maps to `і` (so `ghbdsn` ⇄ `привіт`), sample words Ukrainianized, the Option layer maps `ß/æ → є/ї` (the real `ß/æ ↔ ы/э` overlap stays documented in the README). Added 9 `lastWrongWindow` cases. Gate green: 17 SwiftPM + 33 macOS (`3dfcfbf`).
- **README Privacy & Security + Credits.** Spelled out the data-handling guarantees behind the Accessibility grant (no network except the Sparkle update check, nothing written to disk in release, no telemetry, clipboard untouched, password fields skipped) and attributed the Hermit Dave *FrequencyWords* corpus (MIT) the trigram models derive from (`57d8597`, `ec74cdb`).
- **`/release` slash command + docs-sync discipline.** Added `.claude/commands/release.md` to run the release flow (preflight → doc-sync → hand-written notes → tag/push → apply notes while preserving the auto `Full Changelog` link → CI report), codifying that every tag ships written notes and current docs (`974ecbf`). Synced `ARCHITECTURE.md` + `README.md` to the line-grab and focus-gate changes (`6ad284d`).
- Released **v1.2.16** (notarized, Sparkle, Homebrew) with hand-written release notes. The companion dou.ua article (separate `articles` repo) was updated in step: Ukrainian-first calibration chart/table, corrected focus-gate passage, new line-grab paragraph.

## Website + identity rename (post-v1.2.13)

- Added a presentation landing page on the `gh-pages` branch (`index.html` + `logo.png`, alongside the Sparkle `appcast.xml`), served at [relayout.forfutdinov.com](https://relayout.forfutdinov.com/) by a DigitalOcean static site that deploys from `gh-pages`. Self-contained single file (dark theme, animated wrong→right demo over a Mac keyboard, bento features, a "How it compares" table, Homebrew + DMG install). Iterated through the `design-taste-frontend` skill for an anti-slop pass.
- Renamed the bundle id `com.vlad.relayout` → **`com.vladforfutdinov.relayout`** (dev: `.dev`) across `build.sh`, `Info.plist`, the Homebrew cask zap path, and docs. Note: this resets the Accessibility grant + saved UserDefaults on first launch of the renamed build (macOS treats it as a new app).
- Aligned the author name to **Volodymyr Forfutdinov** (appcast commit identity, Windows installer publisher) to match the app copyright and the site. Added the MIT `LICENSE`.

## v1.2.13 — per-app auto-correct exceptions

- Auto-correct's hardcoded terminal/IDE exclusion set became a user-editable deny-list (`autoExcludedApps` in `UserDefaults`, seeded with the old defaults) (`e88999d`).
- "Exceptions…" button (next to the Auto-correct checkbox) opens an editor presented as a **sheet** on Settings — modal to it (`fed34de`). Add apps via "Exclude current app" (the last non-self frontmost app, tracked via `didActivateApplication`; stored as a bundle-id string after a weak-ref bug nilled it) or "Choose…" (`NSOpenPanel`). Remove via a per-row button that appears on hover (`ExcRowView` + `NSTrackingArea`, `68e6faa`).
- The hotkey/auto focus-gate now covers both config windows (Settings + Exceptions), recomputed from the actual key window (`37fe683`, `fed34de`).
- `settings.exc.*` localization across all 12 languages. Tagged **v1.2.13**.

## v1.2.12 — Settings rework (single window, three sections)

- Merged the standalone About panel into the Settings window: one auto-sizing window (logo / name / sections / footer); removed `showAbout`, `aboutResignObserver`, `menuGlyphImage` (`112ba26`, later cleanup `7168935`).
- Fixed the window opening invisible (content view had no width constraint → `fittingSize` collapsed) — pin the stack on both sides + auto-fit width (`879f303`, `e384b3a`).
- Regrouped into three separator-divided sections: login + auto-update + language / auto-correct + hotkey / version + link + copyright (`52c27e3`). Checkbox rows and grid captions left-aligned, logo/name/footer kept centered, Hotkey caption vertically centered with the field (`82b467f`, `0eccd12`). Hotkey field width == language popup (`034bbed`).
- `Cmd+W` (close) and `Cmd+Q` (quit) handled in `SettingsWindow` by physical keyCode so they work on any layout (no main menu in an agent app) (`8e693b1`, `0d85bf3`, `554ff9b`). First checkbox no longer grabs focus on open (`c979861`).
- Tagged **v1.2.12**.

## v1.2.11 — auto-correct mode + tap-sequence hotkey

- **Auto-correct (trigram detector).** Phase 0: char-trigram language model (`Core/Trigram.swift`) + offline calibration (`scripts/trigram/gen.py`, `calibrate.py`) sweeping θ_garbage/θ_margin for ≥99% precision; confirmed Latin↔Latin (de/fr/es) not viable, so the mode is **cross-script only** (ru/uk ↔ en) (`363808d`, `cf5f12c`). Phase 1: decision logic + bundled models in `Resources/trigram/`, then a live `keyDown` monitor that auto-fixes the last word; default **off** (`098f040`, `4542cc9`). Engine gained `dominantScript` / `textHasScript` (`Core/Engine.swift`).
- **Hotkey is now a recorded tap-sequence** — dropped the "Trigger on double-tap" checkbox; the recorder accumulates N taps within a window (`b08782a`). Reset works mid-recording; Esc closes Settings instead of cancelling (`71be83a`, `aaacfe4`). Press-again-undo simplified — the standalone double-tap-to-undo hint removed (`b234723`, `cf6e002`).
- **Focus-gate fix:** live hotkey + auto-correct suspended while the Settings window is key — committing a tap-sequence no longer re-arms the hotkey under the still- focused recorder (which fired a retype and fed the synthetic Cmd+X back into the field) (`5d97a22`, `5355bc3`).
- Removed the "Keyboard settings" menu item (`d8040b7`). CI appcast commits now authored by the repo owner — no stray bot/user contributor (`343c1d2`, `f11d85d`).
- **Refactor, no behavior change:** extracted `installEventTap`/`removeEventTap`, `makeCheckbox`/`makeSecondaryLabel`, `markSynth`, and Core `wordTokens`; removed 9 unused localization keys (`6d0f5b6`, `7168935`).
- Tagged **v1.2.11**. (Windows excluded from tag releases — macOS-only.)

## Repo reorg + handoff docs

- Added cross-session context machinery: `CLAUDE.md` (lean onboarding) + `docs/SNAPSHOT.md` (operational state, overwrite) + `docs/HISTORY.md` (this file, append-only). Deep reference split into `docs/ARCHITECTURE.md`.
- Reorganized the tree: scripts → `scripts/`, macOS sources (`main.swift`, `tests.swift`, `Info.plist`) → `macos/` (mirrors `windows/`), docs → `docs/`, source art (`rL-logo.svg`) → `assets/`. Build output (`.app`/`.dmg`/`.zip`) now lands under `dist/` (gitignored) instead of the repo root. `Core/`, `Tests/`, `Resources/`, `windows/`, `packaging/` unchanged.
- Updated all path references: `scripts/*.sh` internals (`cd` to repo root, source paths), `build.yml` CI invocations, README / RELEASING / ARCHITECTURE / CLAUDE. Build + tests re-verified green post-move.

## Windows port — Phase 2b MVP (current arc)

- Extracted the platform-free conversion engine into `Core/Engine.swift`; macOS app
  + Windows port + tests all consume it (`215bc45`, `f4f7ba7`).
- SwiftPM `Package.swift` exposes `ReLayoutCore`; cross-platform engine tests run on macOS and Windows CI (`core.yml`).
- `WinLayout` builds `LayoutMaps` via `ToUnicodeEx`; lists/switches HKLs (`ee4a7d7`, `cb140aa`).
- Windows MVP: hotkey (Ctrl+Alt+R), clipboard read, `SendInput` write, layout switch (`d338c68`), system tray with right-click Quit (`f96905c`, `8925c37`).
- CI: bumped Windows Swift toolchain to 6.1 (ucrt module-cycle fix, `d98432b`).
- **Open:** UI Automation selection read (clipboard-only now), Settings UI, Windows release packaging + signing in CI, storage adapter (Registry/AppData).

## v1.2.6 — mod-tap correctness

- Mod-tap ignores cycles where an out-of-set modifier appeared, so Option+Control no longer spuriously fires a retype (was triggering DeepL) (`eecff27`).

## Distribution pipeline (v1.2.x)

- Developer ID signing + notarization (App Store Connect API key) + staple in CI (`4160320`, `4941d87`).
- Sparkle auto-update for release builds; real `SUPublicEDKey`; Settings checkbox + "Check for Updates" menu item (`cb61f8f`, `7375244`, `c0cea4b`).
- Homebrew cask + CI tap auto-bump via SSH deploy key (`db046be`, `54630f1`).
- Dev vs release split: distinct bundle id + suffixed `.app` name so macOS keeps separate TCC grants / prefs (`a506346`, `17f7f04`); About shows full git version (`ffab7e6`).
- Build fixes: brace-delimit `$SPARKLE_VERSION` (C-locale unbound var, `e94f962`), retry `hdiutil` on transient busy (`f72fb05`), drop Node-20 JS actions (`902a5e6`).

## Icons

- App icon (keycap) → rL wordmark; opaque tile so it's visible in Sparkle/Finder (`5504905`, `776d1ed`, `766ee12`).
- Menu-bar icon: live layout-state mode or static template icon, appearance-aware (`3fa3e3e`, `f459ced`, `4276476`).

## Localization + UI (RuSwitcher gap-closing)

- 12-language localization; language list derived from shipped `.lproj` bundles (`deeee10`, `40c2e09`).
- Language picker in Settings, undo hint, spacing/focus polish (`527b2d3`, `f6610b3`, `9a82453`, `2d655db`).
- Double-tap undo to reverse the last conversion (`5ddbbd6`).

## Apple HIG + quality pass

- HIG + accessibility polish for menu and Settings; standard About panel (`5aaf867`, `a49b0e8`).
- Unit-test harness for the conversion engine + hotkey helpers (`c6fd5b6`).
- Fixes: stop clipboard wipe on AX path, guard AX downcasts (`8fe11da`); never write selected text to `/tmp` in release builds (`436c6b1`); cache enabled-layout list (`6de830c`).

## Initial build (v1.0.0)

- macOS menu-bar layout-retype tool: hotkey → read selection → convert via active OS layouts → type back → switch input source (`b3cf89b`).
- Caramba-style write + AX-strict read (`80d3b80`); HIG settings + inline shortcut recorder, default = tap left Option (`65498ee`).
- Versioning from git tag; GitHub Actions build + release on tag (`ecb7c9f`, `26d4d51`, `c62e247`).
