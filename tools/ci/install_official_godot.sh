#!/usr/bin/env bash
set -Eeuo pipefail
trap 'status=$?; printf "::error file=tools/ci/install_official_godot.sh,line=%s,title=Godot release installer failed::exit %s while running: %s\n" "$LINENO" "$status" "$BASH_COMMAND"; exit "$status"' ERR

fail() {
  printf '::error file=tools/ci/install_official_godot.sh::%s\n' "$1"
  exit 1
}

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
source "$ROOT/tools/versions.env"

: "${RUNNER_TEMP:?RUNNER_TEMP must be set by the CI runner}"
: "${GITHUB_ENV:?GITHUB_ENV must be set by the CI runner}"

if [[ "$GODOT_VERSION" != "4.8-stable" || "$GODOT_EXPORT_TEMPLATES_VERSION" != "$GODOT_VERSION" ]]; then
  fail "The CI installer is pinned to the official Godot 4.8-stable editor and matching templates."
fi
if [[ ! "$GODOT_SHA512_SUMS_SHA256" =~ ^[0-9a-f]{64}$ ]]; then
  fail "The pinned official SHA512-SUMS.txt SHA-256 digest is missing or malformed."
fi

host_os="$(uname -s)"
host_arch="$(uname -m)"
case "$host_os:$host_arch" in
  Linux:x86_64)
    godot_host_platform="linux"
    godot_host_arch="x86_64"
    ;;
  Linux:aarch64|Linux:arm64)
    godot_host_platform="linux"
    godot_host_arch="arm64"
    ;;
  Darwin:arm64|Darwin:aarch64)
    godot_host_platform="macos"
    godot_host_arch="arm64"
    ;;
  Darwin:x86_64)
    godot_host_platform="macos"
    godot_host_arch="x86_64"
    ;;
  *)
    fail "Unsupported official Godot host: $host_os/$host_arch."
    ;;
esac

release_url="https://github.com/godotengine/godot/releases/download/${GODOT_VERSION}"
download_dir="$RUNNER_TEMP/solarworld-godot-release"
godot_dir="$RUNNER_TEMP/solarworld-godot"
editor_asset="Godot_v${GODOT_VERSION}_${godot_host_platform}.${godot_host_arch}.zip"
templates_asset="Godot_v${GODOT_EXPORT_TEMPLATES_VERSION}_export_templates.tpz"
manifest="$download_dir/SHA512-SUMS.txt"
editor_archive="$download_dir/$editor_asset"
templates_archive="$download_dir/$templates_asset"

mkdir -p "$download_dir" "$godot_dir"

fetch_official_asset() {
  local asset_name="$1"
  local destination="$2"
  echo "Downloading official Godot release asset: $asset_name"
  curl --fail --location --silent --show-error \
    --retry 5 --retry-all-errors --retry-delay 2 --connect-timeout 30 \
    "$release_url/$asset_name" --output "$destination"
  test -s "$destination"
}

fetch_official_asset "SHA512-SUMS.txt" "$manifest"
fetch_official_asset "$editor_asset" "$editor_archive"
fetch_official_asset "$templates_asset" "$templates_archive"

# Anchor the downloaded upstream SHA-512 manifest to the SHA-256 digest reported
# by GitHub's official release API, then verify both release archives against it.
printf '%s  %s\n' "$GODOT_SHA512_SUMS_SHA256" "$manifest" | sha256sum --check

extract_manifest_entry() {
  local asset_name="$1"
  local selected_entry="$download_dir/${asset_name}.sha512"
  if ! awk -v asset="$asset_name" '
    NF >= 2 {
      filename = $2
      sub(/^\*/, "", filename)
      if (filename == asset) {
        print
        count++
      }
    }
    END { if (count != 1) exit 1 }
  ' "$manifest" > "$selected_entry"; then
    fail "Expected exactly one official SHA-512 entry for $asset_name."
  fi
  printf '%s\n' "$selected_entry"
}

cd "$download_dir"
for asset in "$editor_asset" "$templates_asset"; do
  checksum_file="$(extract_manifest_entry "$asset")"
  sha512sum --check "$checksum_file"
done

editor_binary_name="Godot_v${GODOT_VERSION}_${godot_host_platform}.${godot_host_arch}"
if [[ "$godot_host_platform" == "linux" ]]; then
  if ! unzip -Z1 "$editor_archive" | awk -v expected="$editor_binary_name" '$0 == expected { found = 1 } END { exit !found }'; then
    fail "The checksum-verified editor archive does not contain the expected Linux ${godot_host_arch} binary."
  fi
  unzip -q -o "$editor_archive" "$editor_binary_name" -d "$godot_dir"
  GODOT_BIN="$godot_dir/$editor_binary_name"
else
  unzip -q -o "$editor_archive" -d "$godot_dir"
  app_binary="$(find "$godot_dir" -type f -path '*/Contents/MacOS/Godot' -print -quit)"
  if [[ -n "$app_binary" ]]; then
    GODOT_BIN="$app_binary"
  elif [[ -x "$godot_dir/$editor_binary_name" ]]; then
    GODOT_BIN="$godot_dir/$editor_binary_name"
  else
    find "$godot_dir" -type f -name 'Godot' -print >&2 || true
    fail "The checksum-verified macOS ${godot_host_arch} editor archive has no runnable Godot binary."
  fi
fi
chmod +x "$GODOT_BIN"
editor_version="$("$GODOT_BIN" --version | tr -d '\r\n')"
echo "Official editor reports: $editor_version"

mapfile -t version_entries < <(unzip -Z1 "$templates_archive" | awk '/(^|\/)version\.txt$/ { print }')
if [[ "${#version_entries[@]}" -ne 1 ]]; then
  fail "Expected exactly one version.txt in the checksum-verified export templates archive."
fi
version_entry="${version_entries[0]}"
template_version="$(unzip -p "$templates_archive" "$version_entry" | tr -d '\r\n')"
expected_template_version="${GODOT_VERSION%-stable}.stable"
if [[ "$template_version" != "$expected_template_version" ]]; then
  fail "Template version '$template_version' does not match pinned Godot release '$expected_template_version'."
fi
if [[ "$editor_version" != "${expected_template_version}.official."* ]]; then
  fail "Editor version '$editor_version' is not the official build matching '$expected_template_version'."
fi

template_root="${version_entry%version.txt}"
source_template_entry="${template_root}android_source.zip"
if ! unzip -Z1 "$templates_archive" | awk -v expected="$source_template_entry" '$0 == expected { found = 1 } END { exit !found }'; then
  fail "The official template archive does not contain the Gradle Android source template."
fi

if [[ "$godot_host_platform" == "macos" ]]; then
  export_templates_dir="$HOME/Library/Application Support/Godot/export_templates/$template_version"
else
  export_templates_dir="${XDG_DATA_HOME:-$HOME/.local/share}/godot/export_templates/$template_version"
fi
mkdir -p "$export_templates_dir"
unzip -p "$templates_archive" "$version_entry" > "$export_templates_dir/version.txt"
unzip -p "$templates_archive" "$source_template_entry" > "$export_templates_dir/android_source.zip"
test -s "$export_templates_dir/version.txt"
test -s "$export_templates_dir/android_source.zip"
printf 'Installed only the verified Android Gradle source template for %s at %s\n' \
  "$template_version" "$export_templates_dir"
printf 'GODOT_BIN=%s\n' "$GODOT_BIN" >> "$GITHUB_ENV"
