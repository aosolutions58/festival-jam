#!/usr/bin/env bash
# Bouwt twee versies naast elkaar: de vorige (een vaste commit) in build/web, deze in build/web/nieuw.
set -euo pipefail
cd "$(dirname "$0")/.."
old="$(mktemp -d)"
git cat-file -e "$1^{commit}" 2>/dev/null || git fetch -q --depth 1 origin "$1"
git archive "$1" | tar x -C "$old"
rm -rf build/web
mkdir -p build/web/nieuw
build() {   # map, uitvoer
	mkdir -p "$1/build/web"
	godot --headless --path "$1" --import
	godot --headless --path "$1" --export-release Web "$2/index.html"
	cp "$1/web/poster.jpg" "$2/"
}
build "$old" "$PWD/build/web" & first=$!
build "$PWD" "$PWD/build/web/nieuw"
wait "$first"
cp web/privacy.html build/web/
rm -rf "$old"
