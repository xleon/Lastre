#!/usr/bin/env bash
# Checks a Lastre that Homebrew installed from its bottle: poured instead of built, validly signed,
# not quarantined, translated and able to stay open.
set -euo pipefail

fail() { echo "check-install: $1" >&2; exit 1; }

PREFIX="$(brew --prefix lastre)"
APP="$PREFIX/Lastre.app"

grep -qE '"poured_from_bottle": ?true' "$PREFIX/INSTALL_RECEIPT.json" || fail "it was built from source, not poured"
codesign --verify --deep --strict "$APP" || fail "the signature is not valid"
if xattr -lr "$PREFIX/" | grep -q com.apple.quarantine; then fail "it is quarantined"; fi
for lang in en es de fr ja pt-BR ru zh-Hans; do
    [[ -s "$APP/Contents/Resources/Lastre_Lastre.bundle/Contents/Resources/$lang.lproj/Localizable.strings" ]] \
        || fail "the $lang translation is missing"
done

"$APP/Contents/MacOS/Lastre" &
pid=$!
sleep 15
kill -0 "$pid" 2> /dev/null || fail "Lastre quit within 15 s"
kill "$pid"

echo "Lastre $(brew list --versions lastre | cut -d ' ' -f 2) is installed correctly"
