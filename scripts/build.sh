#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# Version, in precedence order:
#   1. RELAYOUT_VERSION env (manual override)
#   2. exact git tag on HEAD            -> release version  (e.g. 1.2.3)
#   3. git describe (nearest tag + dev) -> dev version      (e.g. 1.2.3-4-gabc123)
#   4. 0.0.0-dev                        -> no git / no tags
version_from_git() {
    git describe --tags --exact-match 2>/dev/null && return
    git describe --tags --always --dirty 2>/dev/null && return
    return 1
}
VERSION="${RELAYOUT_VERSION:-$(version_from_git || echo 0.0.0-dev)}"
VERSION="${VERSION#v}"
SHORT="${VERSION%%-*}"   # CFBundleShortVersionString must be plain dotted numbers
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 0)"

# Release vs dev: a release is built on an exact version tag (CI). Dev builds get
# a distinct bundle id, name AND .app filename so macOS keeps SEPARATE
# Accessibility / Input Monitoring grants and UserDefaults, and Finder/Settings
# show the suffix. Override with RELAYOUT_RELEASE=1 / RELAYOUT_DEV=1.
if git describe --tags --exact-match >/dev/null 2>&1; then IS_RELEASE=1; else IS_RELEASE=0; fi
[ "${RELAYOUT_RELEASE:-}" = "1" ] && IS_RELEASE=1
[ "${RELAYOUT_DEV:-}" = "1" ] && IS_RELEASE=0
# Fork/owner identity — no owner values are hardcoded in the repo. Resolution:
#   1. RELAYOUT_* env vars (CI sets these from repository variables)
#   2. scripts/identity.env (gitignored local file; copy identity.env.example)
#   3. neutral fallbacks below (repo slug derived from the git origin remote)
# SUPublicEDKey pairs with the SPARKLE_ED_PRIVATE_KEY secret: replace BOTH
# together (see docs/RELEASING.md).
if [ -f scripts/identity.env ]; then . scripts/identity.env; fi
RELAYOUT_BUNDLE_ID="${RELAYOUT_BUNDLE_ID:-com.example.relayout}"
RELAYOUT_DISPLAY_NAME="${RELAYOUT_DISPLAY_NAME:-reLayout}"
RELAYOUT_REPO_SLUG="${RELAYOUT_REPO_SLUG:-${GITHUB_REPOSITORY:-$(git remote get-url origin 2>/dev/null \
    | sed -E 's#^(git@github\.com:|https://github\.com/)##; s#\.git$##' | grep -E '^[^/]+/[^/]+$' || true)}}"
RELAYOUT_FEED_URL="${RELAYOUT_FEED_URL:-}"
RELAYOUT_SU_PUBLIC_KEY="${RELAYOUT_SU_PUBLIC_KEY:-}"

# Build artifacts (.app/.dmg/.zip) live under dist/ — kept out of the repo root
# and gitignored. Distinct from SwiftPM's .build/.
OUT="dist"
if [ "$IS_RELEASE" = "1" ]; then
    # Refuse to produce a release artifact under the neutral placeholder id —
    # set repository variables (CI) or scripts/identity.env (local).
    if [ "$RELAYOUT_BUNDLE_ID" = "com.example.relayout" ]; then
        echo "ERROR: release build without identity. Set RELAYOUT_BUNDLE_ID (and friends)" >&2
        echo "       via repository variables or scripts/identity.env — see docs/RELEASING.md." >&2
        exit 1
    fi
    APP="$OUT/ReLayout.app";        BUNDLE_ID="$RELAYOUT_BUNDLE_ID";     DISPLAY_NAME="$RELAYOUT_DISPLAY_NAME"
else
    APP="$OUT/ReLayout (dev).app";  BUNDLE_ID="$RELAYOUT_BUNDLE_ID.dev"; DISPLAY_NAME="$RELAYOUT_DISPLAY_NAME (dev)"
fi

mkdir -p "$OUT"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp macos/Info.plist "$APP/Contents/Info.plist"

# localizations: copy each <lang>.lproj/Localizable.strings into the bundle
mkdir -p "$APP/Contents/Resources"
cp -R Resources/*.lproj "$APP/Contents/Resources/"

# auto-mode trigram language models (Resources/trigram/<lang>.txt)
cp -R Resources/trigram "$APP/Contents/Resources/" 2>/dev/null || true

# app icon: composite the black "rL" wordmark onto an OPAQUE light rounded tile,
# so it stays visible on any background (Finder, the Sparkle updater window, Get
# Info) — a transparent glyph would vanish dark-on-dark. CFBundleIconFile=AppIcon.
ICON_SRC="$(mktemp -d)/appicon.png"
swift - "$ICON_SRC" Resources/for-light-text-1024.png <<'SWIFT'
import Cocoa
let out = CommandLine.arguments[1], glyphPath = CommandLine.arguments[2]
let S: CGFloat = 1024
let img = NSImage(size: NSSize(width: S, height: S))
img.lockFocus()
let inset: CGFloat = 64
let rect = NSRect(x: inset, y: inset, width: S - 2*inset, height: S - 2*inset)
let tile = NSBezierPath(roundedRect: rect, xRadius: 180, yRadius: 180)
tile.addClip()
NSGradient(colors: [NSColor(white: 0.97, alpha: 1), NSColor(white: 0.80, alpha: 1)])?
    .draw(in: rect, angle: -90)
if let glyph = NSImage(contentsOfFile: glyphPath) {
    let pad: CGFloat = 250
    glyph.draw(in: NSRect(x: pad, y: pad, width: S - 2*pad, height: S - 2*pad))
}
img.unlockFocus()
let rep = NSBitmapImageRep(data: img.tiffRepresentation!)!
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
SWIFT
if [ -f "$ICON_SRC" ]; then
    ICONSET="$(mktemp -d)/AppIcon.iconset"; mkdir -p "$ICONSET"
    for pair in "16:16x16" "32:16x16@2x" "32:32x32" "64:32x32@2x" \
                "128:128x128" "256:128x128@2x" "256:256x256" "512:256x256@2x" \
                "512:512x512" "1024:512x512@2x"; do
        px="${pair%%:*}"; nm="${pair##*:}"
        sips -z "$px" "$px" "$ICON_SRC" --out "$ICONSET/icon_${nm}.png" >/dev/null
    done
    iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns"
    rm -rf "$(dirname "$ICONSET")"
    echo "icon: AppIcon.icns from $ICON_SRC"
fi

# "rL" wordmark variants for the static menu-bar icon + About panel
# (appearance-aware: white glyph on dark, black on light), loaded via NSImage(named:)
cp Resources/for-dark-text-1024.png Resources/for-light-text-1024.png "$APP/Contents/Resources/" 2>/dev/null || true

# inject version (short = release number; build = commit count)
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $SHORT" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD" "$APP/Contents/Info.plist"
# full git version (e.g. 1.2.3 for a release tag, 1.2.3-4-gabc123[-dirty] for a
# dev build) — shown in the About panel so dev vs prod is obvious.
/usr/libexec/PlistBuddy -c "Set :RLVersionFull $VERSION" "$APP/Contents/Info.plist"

/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier $BUNDLE_ID" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleName $DISPLAY_NAME" "$APP/Contents/Info.plist"
/usr/libexec/PlistBuddy -c "Set :CFBundleDisplayName $DISPLAY_NAME" "$APP/Contents/Info.plist"
# Identity into the bundle: Sparkle feed/key + the repo slug shown in the About
# link (read at runtime via RLRepoSlug; empty slug hides the link). With no feed
# the Sparkle keys are removed and automatic checks disabled, so a keyless local
# WITH_SPARKLE build can't phone nowhere or crash the updater.
/usr/libexec/PlistBuddy -c "Set :RLRepoSlug $RELAYOUT_REPO_SLUG" "$APP/Contents/Info.plist"
# A feed without its key ships an updater that rejects every update (users stay
# on this version); a plain-http feed can be swapped in transit.
if [ -n "$RELAYOUT_FEED_URL" ]; then
    case "$RELAYOUT_FEED_URL" in https://*) ;; *) echo "ERROR: RELAYOUT_FEED_URL must be https://" >&2; exit 1 ;; esac
    if [ -z "$RELAYOUT_SU_PUBLIC_KEY" ]; then
        echo "ERROR: RELAYOUT_FEED_URL is set but RELAYOUT_SU_PUBLIC_KEY is empty" >&2; exit 1
    fi
elif [ "$IS_RELEASE" = "1" ] && [ "${WITH_SPARKLE:-0}" = "1" ]; then
    echo "ERROR: release with WITH_SPARKLE=1 needs RELAYOUT_FEED_URL and RELAYOUT_SU_PUBLIC_KEY" >&2; exit 1
fi
if [ -n "$RELAYOUT_FEED_URL" ]; then
    /usr/libexec/PlistBuddy -c "Set :SUFeedURL $RELAYOUT_FEED_URL" "$APP/Contents/Info.plist"
    /usr/libexec/PlistBuddy -c "Set :SUPublicEDKey $RELAYOUT_SU_PUBLIC_KEY" "$APP/Contents/Info.plist"
else
    /usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$APP/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Delete :SUPublicEDKey" "$APP/Contents/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Set :SUEnableAutomaticChecks false" "$APP/Contents/Info.plist"
    [ "${WITH_SPARKLE:-0}" = "1" ] && echo "WARNING: WITH_SPARKLE=1 but RELAYOUT_FEED_URL is unset — updater disabled"
fi
echo "version: $VERSION (short $SHORT, build $BUILD) — $DISPLAY_NAME [$BUNDLE_ID]"

# Without a target swiftc builds for the macOS it runs on, and the app opens on nothing older.
MIN_MACOS=$(/usr/libexec/PlistBuddy -c 'Print LSMinimumSystemVersion' macos/Info.plist)
SWIFT_FLAGS=(-O -parse-as-library)
# A release runs on Apple silicon and Intel; a dev build only on this Mac's processor.
if [ "$IS_RELEASE" = "1" ]; then ARCHS="arm64 x86_64"; else ARCHS="$(uname -m)"; fi
ARCHS="${RELAYOUT_ARCHS:-$ARCHS}"
# RELAYOUT_DEBUG=1 -> dbg() writes a trace to /tmp/relayout.log (see dbg in main.swift)
[ "${RELAYOUT_DEBUG:-0}" = "1" ] && SWIFT_FLAGS+=(-D DEBUG)
LINK_FLAGS=(-framework Cocoa -framework Carbon)

# Sparkle auto-update is opt-in (WITH_SPARKLE=1, set by release CI) so local/test
# builds stay framework-free. Fetch a pinned Sparkle, embed the framework, compile
# the #if SPARKLE code, and rpath-link to the embedded framework.
# The tarball is checked against a pinned SHA-256 on every build, cached or not,
# and extracted fresh: what gets signed with Developer ID is exactly that release.
. scripts/sparkle.env
if [ "${WITH_SPARKLE:-0}" = "1" ]; then
    SPARKLE_TAR=".sparkle/Sparkle-$SPARKLE_VERSION.tar.xz"
    SPARKLE_DIR=".sparkle/$SPARKLE_VERSION"
    mkdir -p .sparkle
    if [ ! -f "$SPARKLE_TAR" ]; then
        echo "fetching Sparkle ${SPARKLE_VERSION}..."
        curl -fsSL -o "$SPARKLE_TAR.part" \
            "https://github.com/sparkle-project/Sparkle/releases/download/$SPARKLE_VERSION/Sparkle-$SPARKLE_VERSION.tar.xz"
        mv "$SPARKLE_TAR.part" "$SPARKLE_TAR"
    fi
    if ! echo "$SPARKLE_SHA256  $SPARKLE_TAR" | shasum -a 256 -c - >/dev/null 2>&1; then
        echo "ERROR: $SPARKLE_TAR does not match the pinned SHA-256 — delete it to re-fetch" >&2; exit 1
    fi
    rm -rf "$SPARKLE_DIR" && mkdir -p "$SPARKLE_DIR"
    tar -xJf "$SPARKLE_TAR" -C "$SPARKLE_DIR"
    mkdir -p "$APP/Contents/Frameworks"
    cp -R "$SPARKLE_DIR/Sparkle.framework" "$APP/Contents/Frameworks/"
    # Not needed at run time: the headers, and the XPC services, which only a sandboxed app
    # uses (sparkle-project.org/documentation/sandboxing).
    for extra in Headers PrivateHeaders Modules XPCServices; do
        rm -rf "$APP/Contents/Frameworks/Sparkle.framework/$extra" "$APP/Contents/Frameworks/Sparkle.framework/Versions/B/$extra"
    done
    cp "$SPARKLE_DIR/LICENSE" "$APP/Contents/Resources/Sparkle-LICENSE.txt"   # MIT/BSD notices, shown in Settings → Credits
    SWIFT_FLAGS+=(-D SPARKLE)
    LINK_FLAGS+=(-F "$SPARKLE_DIR" -framework Sparkle
                 -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
fi

SLICES="$(mktemp -d)"
trap 'rm -rf "$SLICES"' EXIT
for arch in $ARCHS; do
    swiftc "${SWIFT_FLAGS[@]}" -target "$arch-apple-macosx$MIN_MACOS" -o "$SLICES/$arch" macos/main.swift Core/*.swift "${LINK_FLAGS[@]}"
done
lipo -create "$SLICES"/* -output "$APP/Contents/MacOS/ReLayout"

# Signing, in precedence order:
#   1. SIGN_IDENTITY set (CI / release) -> Developer ID Application + Hardened
#      Runtime + secure timestamp. This is what notarization requires.
#   2. local self-signed "ReLayout Self Signed" (run ./scripts/make-cert.sh once) so the
#      Accessibility grant survives rebuilds during development.
#   3. ad-hoc fallback.
# When Sparkle is embedded, sign it (and its nested XPC/helpers) FIRST, then the
# app, so the seal is valid inside-out.
#
# Hardened Runtime (--options runtime) is applied ONLY for Developer ID — it's a
# distribution/notarization requirement, and its library validation rejects an
# embedded framework that isn't signed by the SAME Team ID. With Developer ID both
# app and framework get your team, so it passes. Self-signed/ad-hoc have no team,
# so we skip hardened runtime locally (the Sparkle build still runs for testing).
SELF="ReLayout Self Signed"
sign_app() {   # $1 = identity, $2 = "yes" to harden (Developer ID only)
    local id="$1" opts=""
    [ "$2" = "yes" ] && opts="--options runtime --timestamp"
    if [ -d "$APP/Contents/Frameworks/Sparkle.framework" ]; then
        codesign --force --deep $opts --sign "$id" "$APP/Contents/Frameworks/Sparkle.framework"
        codesign --force $opts --sign "$id" "$APP"
    else
        codesign --force --deep $opts --sign "$id" "$APP"
    fi
}
if [ -n "${SIGN_IDENTITY:-}" ]; then
    sign_app "$SIGN_IDENTITY" "yes"
    echo "signed: Developer ID ($SIGN_IDENTITY), hardened runtime"
elif security find-identity -v -p codesigning | grep -q "$SELF"; then
    sign_app "$SELF" "no"
    echo "signed: $SELF (local dev)"
else
    echo "WARNING: no signing identity — run ./scripts/make-cert.sh first. Ad-hoc signing (grant will re-prompt)."
    codesign --force --deep --sign - "$APP"
fi

echo "Built $APP"
echo
echo "Run:   open \"./$APP\""
echo "First launch: System Settings > Privacy & Security > Accessibility -> enable \"$DISPLAY_NAME\", then relaunch."
echo "Hotkey: Shift twice (select text or type a word, then press)."
