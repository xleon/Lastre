#!/usr/bin/env bash
# Packages the app, quits the running instance and opens the new build.
# Arguments are passed to the app, e.g. scripts/run.sh -AppleLanguages '(de)'.
set -euo pipefail

cd "$(dirname "$0")/.."

scripts/bundle.sh
pkill -x Lastre || true
open build/Lastre.app --args "$@"
