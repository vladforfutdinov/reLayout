---
description: Cut a reLayout release — preflight, tag, push, and write user-facing release notes
---

Cut a tagged release of reLayout. Pushing a `vX.Y.Z` tag triggers the GitHub
Actions `build` job (notarized DMG/zip, Sparkle appcast, Homebrew cask bump),
which is **outward-facing and ships to all users via auto-update** — so the
preflight gate and the notes matter. Arguments: `$ARGUMENTS` (an explicit
version like `1.2.16` or `v1.2.16`; if empty, default to the next patch).

Steps:

1. **Pick the version.** If `$ARGUMENTS` names one, use it (normalize to
   `vX.Y.Z`). Else `git describe --tags --abbrev=0` → bump the patch. State the
   chosen version and the previous tag.

2. **Preflight gate — all must pass, else stop and report:**
   - On `main`, working tree clean (`git status --short` empty). A release tags
     committed code; uncommitted work means the tag won't contain it.
   - `./scripts/run-tests.sh` green (and `swift test` if the engine changed).
   - The version tag does not already exist (`git tag | grep`).

3. **Sync the docs.** Scan `git log <prevtag>..HEAD` for behavior changes and make
   sure the current-state docs still match: `README.md` (user-facing behavior /
   Use / Settings / Privacy), `docs/ARCHITECTURE.md` (engine algorithm, macOS app
   description), `CLAUDE.md` (layout/conventions). Grep the docs for the old
   behavior's terms and the touched symbol names; fix anything that now lies. Docs
   that describe old behavior are worse than no docs. If a fix is needed, commit it
   to `main` **before** tagging (the tag must contain it). `docs/HISTORY.md` gets a
   new append-only block via `/handoff`, not here; `docs/SNAPSHOT.md` is the
   gitignored working note.

4. **Draft the release notes — one per platform.** Read `git log <prevtag>..HEAD
   --oneline` and the actual diffs for anything user-visible. Write short markdown
   for each platform that changed: a `## What's new in vX.Y.Z — macOS` (or
   `— Windows`) header, one bullet per **user-visible** change in plain
   language (not raw commit titles), with a concrete before/after example where it
   helps. **One line per bullet** — no hard wraps: a line break inside a bullet
   renders as a break in the Sparkle window and on GitHub. Skip pure internal/
   refactor/test/doc commits; a Mac user's notes don't mention Windows and vice
   versa. **Show the drafts and get the user's OK before tagging** — wording is the
   point of this command.

5. **Commit the notes before the tag** — CI reads them from the tagged commit:
   - `docs/release-notes/vX.Y.Z.md` — macOS. Rendered via the GitHub `/markdown`
     API into the Sparkle appcast item's `<description>` (the "new version
     available" window) and put first in the GitHub release body.
   - `docs/release-notes/vX.Y.Z-windows.md` — Windows, if it changed. Appended to
     the release body after the macOS section.
   CI prepends both to the auto-generated body, keeping the Full Changelog link.
   Keep them self-contained markdown (headers, bullets, inline code); no relative
   links, since they are rendered outside the repo.

6. **Tag and push.** Annotated tag (`git tag -a vX.Y.Z -m "<one-line summary>"`),
   then `git push origin main` and `git push origin vX.Y.Z`. This starts CI.

7. **Ask the owner to approve, then report CI.** The `build` run waits: the owner opens it → Review deployments → `release` → Approve. Never approve it yourself. `gh run list --limit 3` — confirm the `build` (tag) and `core`
   runs, surface any failure. Then verify the notes landed in both places:
   `gh release view vX.Y.Z --json body` and the `<description>` of the newest item
   in `appcast.xml` on `gh-pages`.

Don't bump version files (the version comes from the git tag). The same tag also builds the Windows
installer and portable exe (x64, arm64) and attaches them to the Release — check
those jobs in step 7 too, and mention Windows changes in the notes. Two standing rules apply: notes
are mandatory on every tag, and the docs must be current before tagging.
