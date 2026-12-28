#!/usr/bin/env bash
# Bouwt de app voor Google Play: build/android/festival-jam.aab (voor de winkel) en .apk (om zelf te testen).
#   ANDROID_HOME, JAVA_HOME            waar de Android SDK (platform 36) en Java 17+ staan
#   GODOT_ANDROID_KEYSTORE_RELEASE_PATH, _USER, _PASSWORD   de uploadsleutel; NOOIT in de repository
#   CODE=2 tools/build_android.sh      versienummer; moet bij elke upload hoger zijn
set -euo pipefail
cd "$(dirname "$0")/.."
: "${ANDROID_HOME:?zet ANDROID_HOME}" "${JAVA_HOME:?zet JAVA_HOME}" "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?zet de uploadsleutel}"
if grep -q "ca-app-pub-3940256099942544" project.godot; then
	echo "LET OP: dit zijn nog de TEST-reclames van Google. Prima om te testen, niet om uit te brengen (store/STAPPEN.md)."
fi
version=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
export GRADLE_OPTS="${GRADLE_OPTS:-} -Dorg.gradle.daemon=false"

# De koppeling met Google opnieuw bouwen als de bron nieuwer is.
aar=addons/winkel/bin/winkel.aar
if [ ! -f $aar ] || [ android_plugin/src/main/java/com/aosolutions/winkel/Winkel.java -nt $aar ]; then
	(cd android_plugin && "${GRADLE:-gradle}" -q assembleRelease)
	mkdir -p addons/winkel/bin && cp android_plugin/build/outputs/aar/winkel-release.aar $aar
fi

mkdir -p build/android
touch build/.gdignore
# Godot leest de paden uit de instellingen van de editor. Eigen map, dan blijven we van die van jou af.
export XDG_CONFIG_HOME="$PWD/build/android/config"
mkdir -p "$XDG_CONFIG_HOME/godot"
printf '[gd_resource type="EditorSettings" format=3]\n\n[resource]\nexport/android/java_sdk_path = "%s"\nexport/android/android_sdk_path = "%s"\n' "$JAVA_HOME" "$ANDROID_HOME" > "$XDG_CONFIG_HOME/godot/editor_settings-4.7.tres"
presets=$(mktemp)
cp export_presets.cfg "$presets"
trap 'cp "$presets" export_presets.cfg; rm "$presets"' EXIT
sed -i "s/^version\/code=.*/version\/code=${CODE:-1}/; s/^version\/name=.*/version\/name=\"$version\"/" export_presets.cfg
make() {
	godot --headless --path . --install-android-build-template --export-release Android "$1" 2>&1 | tee build/android/log.txt | grep -E "ERROR|error:|FAILED|What went wrong" -A4 || true
	test -s "$1"
}
rm -f build/android/festival-jam.*
make build/android/festival-jam.aab
sed -i "s/^gradle_build\/export_format=1/gradle_build\/export_format=0/; s/^gradle_build\/compress_native_libraries=false/gradle_build\/compress_native_libraries=true/" export_presets.cfg
make build/android/festival-jam.apk
ls -la build/android
