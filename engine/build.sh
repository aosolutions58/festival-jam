#!/usr/bin/env bash
# Bouwt de kleine webversie van Godot (ongeveer 20 minuten op 4 kernen) -> engine/web.zip.
# Alleen nodig bij een nieuwe Godot, of als het spel een onderdeel gaat gebruiken dat in festival.py uit staat.
set -euo pipefail
GODOT=4.7.2 EMSDK=4.0.11                 # EMSDK: zie EM_VERSION in .github/workflows/web_builds.yml van Godot
here="$(cd "$(dirname "$0")" && pwd)"
work="${1:-$(mktemp -d)}"
cd "$work"
curl -fsSL "https://github.com/godotengine/godot-builds/releases/download/$GODOT-stable/godot-$GODOT-stable.tar.xz" | tar xJ
curl -fsSL "https://github.com/emscripten-core/emsdk/archive/refs/tags/$EMSDK.tar.gz" | tar xz
python3 -m venv venv && venv/bin/pip -q install scons
(cd "emsdk-$EMSDK" && ./emsdk install "$EMSDK" && ./emsdk activate "$EMSDK")
source "emsdk-$EMSDK/emsdk_env.sh"
cd "godot-$GODOT-stable"
../venv/bin/scons platform=web arch=wasm32 target=template_release production=yes optimize=size lto=full threads=no \
	profile="$here/festival.py" -j"$(nproc)"
cp bin/godot.web.template_release.wasm32.nothreads.zip "$here/web.zip"
ls -l "$here/web.zip"
