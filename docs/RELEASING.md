# Releasing reLayout

A release is a git tag `vX.Y.Z`. Pushing it runs `.github/workflows/build.yml`, which builds, **signs with Developer ID + Hardened Runtime, notarizes, staples**, and publishes a GitHub Release with `reLayout.dmg` + `reLayout.zip`.

Manual `workflow_dispatch` builds without `release` skip signing and notarization (ad-hoc), so they need no secrets.

## One-time: release secrets

Set these under **Settings → Environments → `release` → Environment secrets**. Never repository-wide: a workflow on any branch could read them there. The environment has the owner as required reviewer and takes runs only from `v*` tags and the branch `main`. A tag ruleset keeps `v*` tags from being moved or deleted.

Create the environment and the ruleset **before** the first tag: GitHub creates a missing environment by itself, without protection.

`RELAYOUT_*` values (see "Forking") are repository variables, which any collaborator can change. A release stops before publishing when the app's public key does not pair with `SPARKLE_ED_PRIVATE_KEY_NEXT`; look at `RELAYOUT_FEED_URL` yourself if you have collaborators.

### Developer ID certificate

1. In Xcode (or developer.apple.com) create a **Developer ID Application** certificate; make sure its private key is in your login keychain.
2. Export it from Keychain Access as a `.p12` (set an export password).
3. Base64 it:
   ```sh
   base64 -i DeveloperID.p12 | pbcopy
   ```
   - `DEVELOPER_ID_CERT_P12_BASE64` ← that base64
   - `DEVELOPER_ID_CERT_PASSWORD` ← the export password

### App Store Connect API key (for notarytool)

1. App Store Connect → **Users and Access → Integrations → App Store Connect API** → generate a key with the **Developer** role. Download the `.p8` (one-time).
2. Note the **Key ID** and the **Issuer ID** shown on that page.
3. Base64 the key:
   ```sh
   base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
   ```
   - `AC_API_KEY_ID` ← the Key ID
   - `AC_API_ISSUER_ID` ← the Issuer ID (UUID)
   - `AC_API_KEY_P8_BASE64` ← that base64

### Homebrew tap (for `brew install --cask`)

Already wired: the public repo **`homebrew-relayout`** has a write **deploy key**, whose private key is the secret **`TAP_DEPLOY_KEY`**. On each release, CI renders the cask from `packaging/homebrew/relayout.rb.tmpl` (version + DMG sha256) and pushes it to the tap over SSH. Users then:

```sh
brew install --cask vladforfutdinov/relayout/relayout
```

If `TAP_DEPLOY_KEY` is unset the release still succeeds — the tap bump is skipped. To rotate: regenerate the key, replace the deploy key on the tap, update the secret.

### Sparkle auto-update (EdDSA + appcast)

Release builds embed [Sparkle](https://sparkle-project.org) and check `SUFeedURL` (injected at build time from the `RELAYOUT_FEED_URL` variable).

1. Build once with Sparkle to fetch the tools, then generate the EdDSA keypair:
   ```sh
   WITH_SPARKLE=1 ./scripts/build.sh
   .sparkle/*/bin/generate_keys            # stores the private key in your keychain
   .sparkle/*/bin/generate_keys -p         # prints the PUBLIC key
   ```
   - Put the **public** key in the `RELAYOUT_SU_PUBLIC_KEY` repository variable (and `scripts/identity.env` for local Sparkle builds) — `build.sh` injects it into `Info.plist` → `SUPublicEDKey` at build time.
   - Export the **private** key and add it as the secret **`SPARKLE_ED_PRIVATE_KEY_NEXT`** (the one CI signs with):
     ```sh
     .sparkle/*/bin/generate_keys -x sparkle_private.key   # the file's contents = the secret
     ```
2. The **`gh-pages`** branch holds both the Sparkle `appcast.xml` and the **landing page** (`index.html`, favicons `favicon.ico` / `icon.svg` / `apple-touch-icon.png` / `manifest.webmanifest` + `icon-192/512.png`, `logo.png` for `og:image`). It is served only at **`https://relayout.forfutdinov.com/`** by **Cloudflare Pages** (project `relayout`, connected to this repository: production branch `gh-pages`, no build command, output `/`), which deploys every push to `gh-pages`, the CI appcast commit included; the domain is a proxied `CNAME` to `relayout.pages.dev` in the Cloudflare zone. GitHub Pages is not published for this repository. The CI appcast step only touches `appcast.xml`. On a tag it fails without `SPARKLE_ED_PRIVATE_KEY_NEXT`, and the next step waits up to 10 minutes for the feed at `RELAYOUT_FEED_URL` to list the new version, failing the release otherwise. `.github/workflows/feed-check.yml` checks the feed daily and by hand: HTTPS answers, the XML parses, the latest GitHub Release is listed.

On release, CI signs the embedded `Sparkle.framework` with your Developer ID (same Team ID as the app, so Hardened Runtime's library validation passes), notarizes, generates the signed appcast from `reLayout.zip`, and publishes it to `gh-pages`. CI signs with `SPARKLE_ED_PRIVATE_KEY_NEXT` (see rotation below); the appcast step runs only when the tag is the latest release, and fails (exit 1) when the secret is unset.

**Rotating the EdDSA key.** Installed apps accept only updates signed with the key they embed, so rotation takes two releases:
1. Put the new public key in `RELAYOUT_SU_PUBLIC_KEY` and the new private key in `SPARKLE_ED_PRIVATE_KEY_NEXT`; keep the old `SPARKLE_ED_PRIVATE_KEY`. Tag the transition release. `generate_appcast` leaves its item **unsigned** (the app's key ≠ signing key) — sign it with the old key by hand (`sign_update`): the `resign-appcast` workflow signs only with `SPARKLE_ED_PRIVATE_KEY_NEXT`.
2. **Every release after the transition one** is signed with the new key: `build.yml` reads `SPARKLE_ED_PRIVATE_KEY_NEXT`. The transition release embeds the new public key, so its users reject old-key items ("The update is improperly signed"): re-signing such an item with the old key breaks updates for them. Users still on a pre-transition version get the same error on the newest item and must install the transition release by hand. A wrongly signed item is fixed in place: `gh workflow run resign-appcast -f version=vX.Y.Z`. Delete the old secret once no one needs it.
3. Pre-transition installs: `build.yml` runs `scripts/appcast-informational.py` after `generate_appcast`, marking every item informational for installs below 1.3.8 (`<sparkle:informationalUpdate><sparkle:belowVersion>`), so they see the release page instead of a signature error. Remove the step when they are gone.

### Release notes in the update window

`docs/release-notes/vX.Y.Z.md` (committed **before** the tag) is the single source of the user-facing notes. On a tag, CI:

- prepends it to the GitHub release body (`gh release create --notes-file` + `--generate-notes`, so the Full Changelog link survives);
- renders it through the GitHub `/markdown` API into `reLayout.html` next to `reLayout.zip`. `generate_appcast` embeds a `DOCTYPE`/`body`-less HTML sibling of the archive as the item's `<description>` — that is what Sparkle shows in the "new version available" window.

No file for the tag → the release gets only auto-generated notes and the appcast item no description. Writing it is part of `/release`.

## Forking: release under your own identity

**No owner identity is hardcoded in the repo** — it comes entirely from configuration. Create the environment `release` with its secrets and the `v*` ruleset (top of this file). Set these as **repository variables** (Settings → Secrets and variables → Actions → **Variables** — they are public values, NOT secrets):

| Variable | Meaning |
|---|---|
| `RELAYOUT_BUNDLE_ID` | base bundle id (dev builds append `.dev`) |
| `RELAYOUT_DISPLAY_NAME` | app display name |
| `RELAYOUT_FEED_URL` | Sparkle `SUFeedURL` (your appcast location) |
| `RELAYOUT_SU_PUBLIC_KEY` | Sparkle `SUPublicEDKey` |
| `RELAYOUT_TAP_REPO` | Homebrew tap `owner/name` |

Without them, **release builds fail on purpose** (`build.sh` rejects the neutral placeholder id; `update-cask.sh` demands its variables once `TAP_DEPLOY_KEY` is set). Dev builds don't need any of this: they fall back to a neutral identity — bundle id `com.example.relayout.dev`, repo slug from the git origin remote, Sparkle disabled.

For local development with a real identity, copy `scripts/identity.env.example` → `scripts/identity.env` (gitignored) and fill in your values; `build.sh` sources it, env vars still win.

Notes for a fork:

- **`RELAYOUT_SU_PUBLIC_KEY` and the `SPARKLE_ED_PRIVATE_KEY_NEXT` secret (the one CI signs with) are a keypair — always replace BOTH** (generate with `generate_keys`, see the Sparkle section above). Shipping upstream's public key with your private key (or vice versa) breaks update verification.
- `RELAYOUT_FEED_URL` should point where *your* CI publishes `appcast.xml` (the gh-pages step publishes to your fork's gh-pages automatically — e.g. `https://<owner>.github.io/<repo>/appcast.xml`).
- For the Homebrew tap, create your own `homebrew-<name>` repo, add a write deploy key as the `TAP_DEPLOY_KEY` secret, and set `RELAYOUT_TAP_REPO`.
- The Windows port's About link (`windows/Identity.swift`) is stamped by CI from `github.repository` — nothing to edit.
- On a tag, `build-windows` (x64 + arm64) builds the installer and the portable SFX with a read-only token, and `attach-windows` attaches whatever built to the Release the macOS job created; the version comes from the tag. No Windows secrets: the files are not Authenticode-signed yet.
- Workflows grant `GITHUB_TOKEN` nothing at the top level; each job asks for what it needs, and `contents: write` sits only on the jobs that publish (`build` on macOS, `attach-windows`, `resign-appcast`). Actions are pinned by commit SHA. The `guardrails` workflow runs `jactionlint` over the workflows and `agnix` over the agent configs on `main` and pull requests, with no baseline: a new finding fails it.
- The remaining signing/notarization secrets (top of this file) are yours to create — they were never shared with the upstream repo.

## Cutting a release

```sh
git tag vX.Y.Z
git push origin vX.Y.Z
```

`check-tag` refuses a tag that is not `vX.Y.Z` on a commit of `main` and writes the commit to the run's summary. Then the macOS `build` job waits for approval: open the run → Review deployments → `release` → Approve. So do `resign-appcast` (it signs the zip as it is on the Release: look that nobody replaced it) and a rebuild with `platforms=windows`, before it attaches the files. A pushed tag can't be moved or deleted: if the run fails for the code, fix it and tag the next version; for outages `gh run rerun ID --failed`, or the rebuild below when the Release already exists.

CI then signs, notarizes, staples, and attaches the DMG/zip to the Release. Watch it: `gh run watch` · verify: `gh release view vX.Y.Z`.

Rebuild an existing release from its tag and replace its files (notes kept); `platforms` picks `all`, `macos` or `windows`. A macOS rebuild is signed and notarized like a release; the appcast and the Homebrew cask are updated only when the tag is the latest release:

```sh
gh workflow run build.yml --ref main -f release=vX.Y.Z -f platforms=windows
```

## Local signed build (optional)

```sh
SIGN_IDENTITY="Developer ID Application: NAME (TEAMID)" ./scripts/build.sh
ditto -c -k --keepParent dist/ReLayout.app notarize.zip
AC_API_KEY_PATH=AuthKey.p8 AC_API_KEY_ID=… AC_API_ISSUER_ID=… ./scripts/notarize.sh notarize.zip dist/ReLayout.app
./scripts/make-dmg.sh
```

Without `SIGN_IDENTITY`, `build.sh` falls back to the local self-signed identity (`./scripts/make-cert.sh`) or ad-hoc — fine for development, not for distribution.
