#!/usr/bin/env bash
# Fix Godot Android manifest entries that break sideload on some devices (invalid required="false" encoding).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APK="${1:-$ROOT/build/syndicate.apk}"
ANDROID_SDK="${ANDROID_SDK_ROOT:-$ROOT/tools/android-sdk}"
BT="$ANDROID_SDK/build-tools/35.0.0"
KEYSTORE="$ROOT/tools/android-debug.keystore"
APKTOOL="$ROOT/tools/apktool.jar"

if [[ ! -f "$APK" ]]; then
  echo "Missing APK: $APK" >&2
  exit 1
fi

if [[ ! -f "$APKTOOL" ]]; then
  curl -L -o "$APKTOOL" "https://github.com/iBotPeaches/Apktool/releases/download/v2.11.1/apktool_2.11.1.jar"
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
java -jar "$APKTOOL" d -f "$APK" -o "$WORK/dec" >/dev/null
MAN="$WORK/dec/AndroidManifest.xml"
sed -i '/android.hardware.vulkan/d' "$MAN"
sed -i 's/org.godotengine.rendering.method" android:value="mobile"/org.godotengine.rendering.method" android:value="gl_compatibility"/' "$MAN" || true
java -jar "$APKTOOL" b "$WORK/dec" -o "$WORK/unsigned.apk" >/dev/null
"$BT/zipalign" -f -p 4 "$WORK/unsigned.apk" "$WORK/aligned.apk"
"$BT/apksigner" sign \
  --v1-signing-enabled true \
  --v2-signing-enabled true \
  --v3-signing-enabled true \
  --ks "$KEYSTORE" --ks-pass pass:android \
  --ks-key-alias androiddebugkey --key-pass pass:android \
  --out "$APK" "$WORK/aligned.apk"
"$BT/apksigner" verify --verbose "$APK" | tail -6
"$BT/aapt2" dump badging "$APK" 2>&1 | head -3
echo "Patched: $APK"
sha256sum "$APK"
