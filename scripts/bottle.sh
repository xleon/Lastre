#!/usr/bin/env bash
# Builds Lastre through its Homebrew formula and packages the result as a bottle (a prebuilt binary).
#
# Usage: scripts/bottle.sh --url URL --root-url URL [--tap USER/TAP] [--output DIR]
#   --url       source tarball the formula builds; Homebrew reads the version from its name
#   --root-url  folder the bottle will be downloaded from
#   --tap       installed tap that holds Formula/lastre.rb (default: xleon/tap)
#   --output    folder the bottle goes in (default: build/bottle)
#
# It rewrites url, sha256 and the bottle block of the tap's formula without committing, and leaves
# the built Lastre installed. It is meant for a CI runner or a throwaway virtual machine: the bottle
# only installs on the macOS version it is built on and later ones.
set -euo pipefail

TAP="xleon/tap"
OUTPUT="build/bottle"
URL=""
ROOT_URL=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        --url) URL="$2"; shift 2 ;;
        --root-url) ROOT_URL="$2"; shift 2 ;;
        --tap) TAP="$2"; shift 2 ;;
        --output) OUTPUT="$2"; shift 2 ;;
        *) echo "Unknown argument: $1" >&2; exit 64 ;;
    esac
done
if [[ -z "$URL" || -z "$ROOT_URL" ]]; then
    echo "--url and --root-url are required" >&2
    exit 64
fi

export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1

FORMULA="$(brew --repository "$TAP")/Formula/lastre.rb"
if brew list --versions lastre > /dev/null; then
    echo "Lastre is already installed; uninstall it first" >&2
    exit 1
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

curl -fsSL --retry 3 -o "$WORK/source.tar.gz" "$URL"
SHA256="$(shasum -a 256 "$WORK/source.tar.gz" | cut -d ' ' -f 1)"
sed -i '' -E \
    -e "s|^  url \".*\"$|  url \"${URL}\"|" \
    -e "s|^  sha256 \".*\"$|  sha256 \"${SHA256}\"|" \
    "$FORMULA"
grep -qF "  url \"$URL\"" "$FORMULA"
grep -qF "  sha256 \"$SHA256\"" "$FORMULA"

brew install --build-bottle "$TAP/lastre"

mkdir -p "$OUTPUT"
OUTPUT="$(cd "$OUTPUT" && pwd)"
cd "$WORK"
brew bottle --json --no-rebuild --root-url "$ROOT_URL" "$TAP/lastre"
brew bottle --merge --write --no-commit --no-all-checks ./*.bottle.json

# `brew bottle` names the local file with two dashes, but downloads it from a URL with one.
read -r LOCAL REMOTE < <(ruby -rjson -e '
  tags = JSON.parse(File.read(ARGV[0])).values.first["bottle"]["tags"]
  abort "Expected one bottle, got #{tags.keys}" if tags.size != 1
  puts tags.values.first.values_at("local_filename", "filename").join(" ")
' ./*.bottle.json)
mv "$LOCAL" "$OUTPUT/$REMOTE"

echo "Built $OUTPUT/$REMOTE"
