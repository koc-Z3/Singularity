#!/bin/bash
# install.sh — download the latest Singularity release, check its SHA-256, and copy Singularity.app
# to /Applications. Usage (see README.md):
#   curl -fsSL https://raw.githubusercontent.com/koc-Z3/Singularity/main/scripts/install.sh | bash
set -euo pipefail

repo="koc-Z3/Singularity"
dest="/Applications"

[ "$(uname -s)" = "Darwin" ] || { echo "error: Singularity runs only on macOS" >&2; exit 1; }
major="$(sw_vers -productVersion | cut -d. -f1)"
[ "$major" -ge 14 ] || { echo "error: Singularity needs macOS 14 or later" >&2; exit 1; }

work="$(mktemp -d /tmp/singularity-install.XXXXXX)"
mnt=""
cleanup() { [ -n "$mnt" ] && hdiutil detach -quiet "$mnt" 2>/dev/null || true; rm -rf "$work"; }
trap cleanup EXIT

echo "==> Finding the latest release"
urls="$(curl -fsSL "https://api.github.com/repos/$repo/releases/latest" \
  | grep -o '"browser_download_url": *"[^"]*"' | sed 's/.*"\(https[^"]*\)"/\1/')"
dmg_url="$(grep -E '\.dmg$' <<<"$urls" | head -1 || true)"
sum_url="$(grep -E '\.dmg\.sha256$' <<<"$urls" | head -1 || true)"
[ -n "$dmg_url" ] || { echo "error: no DMG in the latest release of $repo" >&2; exit 1; }

echo "==> Downloading $(basename "$dmg_url")"
curl -fL --progress-bar -o "$work/Singularity.dmg" "$dmg_url"
if [ -n "$sum_url" ]; then
  want="$(curl -fsSL "$sum_url" | awk '{print $1}')"
  got="$(shasum -a 256 "$work/Singularity.dmg" | awk '{print $1}')"
  [ "$want" = "$got" ] || { echo "error: SHA-256 does not match ($got, expected $want)" >&2; exit 1; }
  echo "==> SHA-256 OK"
fi

mnt="$(hdiutil attach -nobrowse -readonly "$work/Singularity.dmg" | awk -F'\t' '/\/Volumes\//{print $NF}' | tail -1)"
[ -d "$mnt/Singularity.app" ] || { echo "error: Singularity.app is not in the DMG" >&2; exit 1; }

if pgrep -xq Singularity; then
  echo "==> Quitting the running Singularity"
  osascript -e 'tell application id "io.github.koc-z3.singularity" to quit' >/dev/null 2>&1 || true
  sleep 2
fi

echo "==> Copying Singularity.app to $dest"
sudo_cmd=""; [ -w "$dest" ] || sudo_cmd="sudo"
$sudo_cmd rm -rf "$dest/Singularity.app"
$sudo_cmd ditto "$mnt/Singularity.app" "$dest/Singularity.app"

echo "==> Opening Singularity"
open "$dest/Singularity.app"
echo "Done. Give Singularity the permissions it asks for (README.md, \"Give the permissions\")."
