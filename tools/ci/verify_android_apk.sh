#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"

apk="$ROOT/build/android/solarworld-mobile-debug.apk"
expected_package="com.solarworld.game"
aapt="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/aapt"
apksigner="$ANDROID_HOME/build-tools/$ANDROID_BUILD_TOOLS/apksigner"

if [[ ! -s "$apk" ]]; then
  echo "Expected Android debug APK was not created: $apk" >&2
  exit 1
fi
for tool in "$aapt" "$apksigner"; do
  if [[ ! -x "$tool" ]]; then
    echo "Required Android SDK verification tool is missing: $tool" >&2
    exit 1
  fi
done

unzip -tq "$apk"
"$apksigner" verify --verbose --print-certs "$apk"
badging="$("$aapt" dump badging "$apk")"
printf '%s\n' "$badging" | sed -n '1,8p'
package_id="$(printf '%s\n' "$badging" | awk -F"'" '/^package: name=/ { print $2; exit }')"
if [[ "$package_id" != "$expected_package" ]]; then
  echo "APK package ID '$package_id' does not match expected '$expected_package'." >&2
  exit 1
fi
if ! unzip -Z1 "$apk" | awk '/^lib\/arm64-v8a\// { found = 1 } END { exit !found }'; then
  echo "APK does not contain the configured arm64-v8a native libraries." >&2
  exit 1
fi

printf 'Verified Android package ID: %s\n' "$package_id"
printf 'APK SHA-256: '
sha256sum "$apk"
