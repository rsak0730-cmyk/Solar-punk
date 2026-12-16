#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"
aab="${1:-$ROOT/build/android/solarworld-mobile-release.aab}"
expected_package="com.solarworld.game"
bundletool_jar="${BUNDLETOOL_JAR:-}"

if [[ ! -s "$aab" ]]; then
  echo "Expected Android App Bundle was not created: $aab" >&2
  exit 1
fi
if [[ ! -s "$bundletool_jar" ]]; then
  echo "A pinned bundletool JAR is required; set BUNDLETOOL_JAR." >&2
  exit 1
fi

unzip -tq "$aab"
java -jar "$bundletool_jar" validate --bundle="$aab"
manifest="$(java -jar "$bundletool_jar" dump manifest --bundle="$aab" --module=base)"
printf '%s\n' "$manifest" | sed -n '1,12p'
if ! grep -Fq "package=\"$expected_package\"" <<<"$manifest"; then
  echo "AAB manifest does not declare expected package '$expected_package'." >&2
  exit 1
fi
aab_entries="$(unzip -Z1 "$aab")"
if ! grep -q '^base/lib/arm64-v8a/' <<<"$aab_entries"; then
  echo "AAB does not contain the configured arm64-v8a native libraries." >&2
  exit 1
fi
if ! grep -Eq '^META-INF/[^/]+\.(RSA|DSA|EC)$' <<<"$aab_entries"; then
  echo "AAB does not contain a JAR signature block." >&2
  exit 1
fi

signature_log="${RUNNER_TEMP:-/tmp}/solarworld-aab-signature.log"
jarsigner -verify -verbose -certs "$aab" > "$signature_log"
if ! grep -qi 'jar verified' "$signature_log"; then
  cat "$signature_log" >&2
  echo "The Android App Bundle signature could not be verified." >&2
  exit 1
fi
cat "$signature_log" | tail -n 8
printf 'Verified Android App Bundle package ID: %s\n' "$expected_package"
printf 'AAB SHA-256: '
sha256sum "$aab"
