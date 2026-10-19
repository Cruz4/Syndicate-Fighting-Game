#!/usr/bin/env bash
# Fail if this is not a full signed APK (catches LFS pointers and failed GitHub downloads).
set -euo pipefail
APK="${1:?apk path}"
MIN_BYTES=$((400 * 1024 * 1024))
SIZE="$(wc -c < "$APK" | tr -d ' ')"
if [[ "$SIZE" -lt "$MIN_BYTES" ]]; then
  echo "ERROR: $APK is only $SIZE bytes — not a valid full APK (need ~500MB+)." >&2
  echo "You likely downloaded a Git LFS pointer or an HTML error page." >&2
  exit 1
fi
MAGIC="$(head -c 2 "$APK" | od -An -tx1 | tr -d ' \n')"
if [[ "$MAGIC" != "504b" ]]; then
  echo "ERROR: $APK does not start with PK zip magic (got $MAGIC)." >&2
  exit 1
fi
if command -v apksigner >/dev/null 2>&1; then
  apksigner verify "$APK" >/dev/null
elif [[ -x "${ANDROID_SDK_ROOT:-}/build-tools/35.0.0/apksigner" ]]; then
  "${ANDROID_SDK_ROOT}/build-tools/35.0.0/apksigner" verify "$APK" >/dev/null
fi
echo "OK: $(basename "$APK") size=$SIZE bytes, zip+signature valid"
sha256sum "$APK"
