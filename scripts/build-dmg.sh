#!/bin/bash
# build-dmg.sh — build a Release Singularity.app (arm64 + x86_64) with an ad-hoc signature
# (SINGULARITY_SIGN_IDENTITY=<certificate> picks a certificate instead), check that it holds
# nothing personal, and package it as a .dmg. Not notarised: on the first launch, users open it with
# System Settings → Privacy & Security → Open Anyway. Nothing is published.
# The build runs on a copy of the tracked files in /tmp, so the builder's home folder path
# is not compiled into the app.
#
# Usage:  scripts/build-dmg.sh [output-dir]      (default: ./build)
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
out_dir="${1:-$repo/build}"
mkdir -p "$out_dir"
out_dir="$(cd "$out_dir" && pwd)"

version="$(sed -n 's/^ *MARKETING_VERSION: *"\{0,1\}\([^"]*\)"\{0,1\} *$/\1/p' "$repo/project.yml" | head -1)"
[ -n "$version" ] || { echo "error: MARKETING_VERSION not found in project.yml" >&2; exit 1; }

# SwiftTerm ships Metal shaders; Xcode 27 needs the separate Metal Toolchain.
if ! xcrun metal --version >/dev/null 2>&1; then
  echo "error: Xcode's Metal Toolchain is missing. Install it with:" >&2
  echo "  xcodebuild -downloadComponent MetalToolchain" >&2
  exit 1
fi

work="$(mktemp -d /tmp/singularity-dmg.XXXXXX)"
trap 'rm -rf "$work"' EXIT

# Build from a copy at a neutral path: Swift and clang compile source paths into the binaries.
src="$work/src"
mkdir -p "$src"
(cd "$repo" && git ls-files -z | while IFS= read -r -d '' f; do if [ -e "$f" ]; then printf '%s\0' "$f"; fi; done \
  | tar --null -T - -cf - | tar -xf - -C "$src") || {
  echo "error: could not copy the tracked files (is $repo a git checkout?)" >&2
  exit 1
}

echo "==> Building Singularity $version (Release, universal)"
xcodebuild \
  -project "$src/Singularity.xcodeproj" \
  -scheme Singularity \
  -configuration Release \
  -destination 'generic/platform=macOS' \
  -derivedDataPath "$work/dd" \
  CODE_SIGNING_ALLOWED=NO \
  build >"$work/build.log" 2>&1 || {
    echo "error: build failed; last lines of the log:" >&2
    tail -20 "$work/build.log" >&2
    exit 1
  }

app="$work/dd/Build/Products/Release/Singularity.app"
[ -d "$app" ] || { echo "error: $app was not produced" >&2; exit 1; }
[ -x "$app/Contents/Resources/singularity-bridge" ] || { echo "error: singularity-bridge is missing from the app bundle" >&2; exit 1; }

binaries=("$app/Contents/MacOS/Singularity" "$app/Contents/Resources/singularity-bridge")
for fw in "$app"/Contents/Frameworks/*.framework; do
  [ -e "$fw" ] || continue
  name="$(basename "$fw" .framework)"
  if [ -e "$fw/Versions/Current/$name" ]; then
    binaries+=("$fw/Versions/Current/$name")
  else
    binaries+=("$fw/$name")
  fi
done
for bin in "${binaries[@]}"; do
  archs="$(lipo -archs "$bin")"
  if ! grep -qw arm64 <<<"$archs" || ! grep -qw x86_64 <<<"$archs"; then
    echo "error: $bin is not universal ($archs)" >&2
    exit 1
  fi
done
echo "==> Universal: arm64 + x86_64"

strings "$app/Contents/MacOS/Singularity" > "$work/strings.txt"
if grep -q debugAutoApproveHooks "$work/strings.txt"; then
  echo "error: the debug auto-approver is in the Release build" >&2
  exit 1
fi

# Signing: ad-hoc by default, because a certificate puts its owner's name and Apple ID email
# into the signature, where everyone who has the app can read them. With ad-hoc signing,
# macOS asks users again for permissions after each update.
# SINGULARITY_SIGN_IDENTITY=<name or SHA-1> picks a certificate; one that Gatekeeper reports
# as revoked or expired stops the build.
sign_all() {   # sign_all <identity>: inside-out, then verify; non-zero on any failure
  local id="$1" fw
  for fw in "$app"/Contents/Frameworks/*.framework; do
    [ -e "$fw" ] || continue
    codesign --force --timestamp=none --sign "$id" "$fw" >/dev/null 2>&1 || return 1
  done
  codesign --force --timestamp=none --sign "$id" "$app/Contents/Resources/singularity-bridge" >/dev/null 2>&1 || return 1
  codesign --force --timestamp=none --sign "$id" --entitlements "$src/AA/Singularity.entitlements" "$app" >/dev/null 2>&1 || return 1
  codesign --verify --deep --strict "$app" >/dev/null 2>&1
}
usable() {     # usable <identity>: signs with it; false when Gatekeeper reports revoked/expired
  sign_all "$1" || return 1
  ! grep -qE "REVOKED|EXPIRED" <<<"$(spctl -a -vv -t exec "$app" 2>&1 || true)"
}
if [ -n "${SINGULARITY_SIGN_IDENTITY:-}" ]; then
  identity="$SINGULARITY_SIGN_IDENTITY"
  if [ "$identity" != "-" ] && ! usable "$identity"; then
    echo "error: the certificate \"$identity\" is revoked, expired or not usable; Gatekeeper would refuse the app." >&2
    echo "       Use SINGULARITY_SIGN_IDENTITY=- for ad-hoc signing." >&2
    exit 1
  fi
else
  identity="-"
fi
sign_all "$identity" || { echo "error: signing failed" >&2; exit 1; }
if [ "$identity" = "-" ]; then
  label="ad-hoc"
else
  label="$(security find-identity -v -p codesigning | grep -F "$identity" | sed -n 's/^[^"]*"\([^"]*\)".*/\1/p' | head -1 || true)"
  label="${label:-certificate} ($identity)"
fi
echo "==> Signed with: $label"
if [ "$identity" != "-" ]; then
  echo "    Note: the certificate's name, organisation and Apple ID email are readable in the app's signature."
fi

echo "==> Staging"
stage="$work/stage"
mkdir -p "$stage"
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"
# The licences travel with the app: GPL-3.0 and the third-party notices.
mkdir -p "$stage/Licenses"
cp "$repo/LICENSE" "$repo/THIRD_PARTY_LICENSES.md" "$repo"/LICENSES/* "$stage/Licenses/"

# Privacy check: nothing in the DMG may hold this Mac's home folder path, the account's full
# name, the git email or (with ad-hoc signing) a certificate.
echo "==> Privacy check"
personal=("$HOME/" "/Users/$(id -un)/")
if [ "$identity" = "-" ]; then
  full_name="$(id -F 2>/dev/null || true)"
  [ "${#full_name}" -ge 4 ] && personal+=("$full_name")
  git_email="$(git -C "$repo" config user.email 2>/dev/null || true)"
  case "$git_email" in ""|*noreply*) ;; *) personal+=("$git_email") ;; esac
  if codesign -dvv "$stage/Singularity.app" 2>&1 | grep -q '^Authority='; then
    echo "error: the app has a certificate signature, not an ad-hoc one" >&2
    exit 1
  fi
fi
for text in "${personal[@]}"; do
  found="$(grep -rlaiF -- "$text" "$stage" 2>/dev/null | head -3 || true)"
  if [ -n "$found" ]; then
    echo "error: personal data in the DMG: these files hold \"$text\":" >&2
    echo "$found" | sed "s|$stage/|    |" >&2
    exit 1
  fi
done
echo "    no home folder path, name or email"

dmg="$out_dir/Singularity-$version.dmg"
rm -f "$dmg"
echo "==> Creating $dmg"
hdiutil create -quiet -volname "Singularity $version" -srcfolder "$stage" -format UDZO -ov "$dmg"

echo "==> Done: $dmg ($(du -h "$dmg" | cut -f1))"
echo "    Not notarised: first launch needs System Settings → Privacy & Security → Open Anyway."
