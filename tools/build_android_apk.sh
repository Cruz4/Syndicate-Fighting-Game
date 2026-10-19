#!/usr/bin/env bash
# Build build/syndicate.apk from the current game/ tree (Godot 4.7.2).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
GAME="$ROOT/game"
OUT="$ROOT/build/syndicate.apk"
ANDROID_SDK="${ANDROID_SDK_ROOT:-$ROOT/tools/android-sdk}"
GODOT="${GODOT:-$ROOT/tools/godot/Godot_v4.7.2-stable_linux.x86_64}"

if [[ ! -x "$GODOT" ]]; then
  echo "Missing Godot binary at $GODOT" >&2
  echo "Download Godot 4.7.2 Linux and export templates, or set GODOT=..." >&2
  exit 1
fi

if [[ ! -f "$ROOT/tools/android-debug.keystore" ]]; then
  keytool -genkeypair -v \
    -keystore "$ROOT/tools/android-debug.keystore" \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -storepass android -keypass android \
    -dname "CN=Android Debug,O=Android,C=US"
fi

CMD="$ANDROID_SDK/cmdline-tools/latest-linux/bin/sdkmanager"
if [[ -x "$CMD" ]]; then
  export PATH="$ANDROID_SDK/cmdline-tools/latest-linux/bin:$ANDROID_SDK/platform-tools:$PATH"
  if [[ ! -x "$ANDROID_SDK/platform-tools/adb" ]]; then
    yes | sdkmanager --sdk_root="$ANDROID_SDK" "platform-tools" "build-tools;35.0.0" "platforms;android-34" >/dev/null
  fi
fi

mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}/godot"
SETTINGS="${XDG_CONFIG_HOME:-$HOME/.config}/godot/editor_settings-4.tres"
if [[ ! -f "$SETTINGS" ]] || ! grep -q android_sdk_path "$SETTINGS" 2>/dev/null; then
  JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v java)")")")}"
  cat >"$SETTINGS" <<EOF
[gd_resource type="EditorSettings" format=3]

[resource]
export/android/android_sdk_path = "$ANDROID_SDK"
export/android/java_sdk_path = "$JAVA_HOME"
EOF
fi

"$ANDROID_SDK/platform-tools/adb" start-server >/dev/null 2>&1 || true
"$GODOT" --headless --path "$GAME" --export-release "Android" "$OUT"
BT="$ANDROID_SDK/build-tools/35.0.0"
if [[ -x "$BT/zipalign" && -x "$BT/apksigner" ]]; then
  AL="$OUT.aligned"
  "$BT/zipalign" -f -p 4 "$OUT" "$AL"
  mv "$AL" "$OUT"
  "$BT/apksigner" sign \
    --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
    --ks "$ROOT/tools/android-debug.keystore" --ks-pass pass:android \
    --ks-key-alias androiddebugkey --key-pass pass:android "$OUT"
fi
"$ROOT/tools/check_apk.sh" "$OUT"
ls -lh "$OUT"
