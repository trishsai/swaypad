#!/bin/sh
# Quick compile. Build products live outside the repo so exFAT and iCloud volumes can sign them.
cd "$(dirname "$0")" || exit 1
# exFAT does not bump a folder's date when a file is added, so SwiftPM would miss new files.
find Sources Tests -type d -exec touch {} +
exec swift build --scratch-path "${SWAYPAD_BUILD:-$HOME/Library/Caches/Swaypad-build}/spm" "$@"
