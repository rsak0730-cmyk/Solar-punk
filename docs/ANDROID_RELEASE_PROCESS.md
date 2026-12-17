# Android signing, packaging, and distribution procedure

**Status: procedure only.** No production key, secret, Play Console account, or production release is configured in this repository. The QA artifacts produced by CI use a short-lived test key and must never be uploaded as a production release.

## Release identity and artifact types

- Keep the published application ID `com.solarworld.game` stable after the first store release. The current export preset starts at version code `1` and version name `0.1.0`; bump the version code monotonically and set the intended version name in `export_presets.cfg` for every release candidate.
- Use the pinned Godot 4.8-stable Mobile renderer and `arm64-v8a` as the production ABI. The configured store artifact is an Android App Bundle (`.aab`), exported to `build/android/solarworld-mobile-release.aab`.
- AAB is an upload artifact, not a directly installable package. Generate device-specific APKs from the bundle for local install testing, and separately test the store-delivered internal-track build.
- APKs are for QA/sideloaded distribution only unless a separately approved channel requires them. Do not substitute the x86_64 emulator APK for the ARM64 production build.

## Signing-key custody

1. Decide whether Google Play App Signing (or another named distribution provider) is the release target. For Play, follow the current Play Console enrollment and upload-key instructions; keep the app-signing key and upload key roles distinct.
2. Generate the production upload key using an approved, trusted `keytool` installation and the provider's current requirements. An interactive command pattern (the path and alias are examples, not configured project credentials) is `keytool -genkeypair -v -keystore /secure/path/solarworld-upload.jks -alias solarworld-upload -keyalg RSA -keysize 2048`; omit password flags so `keytool` prompts. Do not put password values in shell arguments, source control, tickets, chat, CI logs, or screenshots. Store the keystore outside the repository in an encrypted, access-controlled secret store and maintain separately protected backups with a documented recovery owner.
3. Grant release access only to authorized maintainers. If CI signing is later enabled, use a protected release environment with approval gates and environment-scoped secrets; do not expose credentials to pull-request, fork, or untrusted workflow code. Prefer an external signing service/HSM where the chosen distribution policy supports it.
4. Godot reads release credentials from these environment-variable **names**: `GODOT_ANDROID_KEYSTORE_RELEASE_PATH`, `GODOT_ANDROID_KEYSTORE_RELEASE_USER`, and `GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD`. Populate them only from a protected secret manager for a trusted release job. The path must point to the secured keystore outside the checkout. Never print the environment, enable shell tracing around secrets, or pass password values as command-line arguments.
5. Keep `*.keystore`, `*.jks`, `*.p12`, `*.pem`, `*.key`, `export_credentials.cfg`, and local secret files out of Git. Check `git status --ignored` and the staged file list before committing. The repository ignores common keystore/export-credential files, but ignore rules are not a substitute for secret handling or history review.

## Candidate build and verification

Run on a clean, trusted release runner with the pinned editor/templates, Android SDK/JDK/NDK, and the required signing variables injected by the secret manager. Do not create or copy a production keystore into the working tree.

```sh
source tools/versions.env
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PATH:?inject from the protected secret store}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_USER:?inject from the protected secret store}"
: "${GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD:?inject from the protected secret store}"

python3 tools/export_android.py \
  --renderer mobile \
  --configuration release \
  --format aab \
  --abi arm64-v8a \
  --godot "$GODOT_BIN"

BUNDLETOOL_JAR=/secure/tool-cache/bundletool-all-1.18.3.jar \
  bash tools/ci/verify_android_aab.sh build/android/solarworld-mobile-release.aab
sha256sum build/android/solarworld-mobile-release.aab
```

The bundletool binary must match the version and checksum pinned in `tools/versions.env`. Review the AAB manifest and package ID, version code/name, minimum/target SDK, ARM64 native libraries, signature, permissions (including the offline/no-Internet contract), and final SHA-256. The repository verifier checks bundle integrity, manifest package ID, ARM64 library presence, and signature; it is not a full store-policy or product review.

Before distribution, complete the trusted clean-checkout import/export and M1–M7 regression; install a bundle-generated ARM64 APK set on a real supported device; test cold launch, offline play, save/recovery, suspend/resume, touch/safe areas, and crash-free use; review privacy/data-safety disclosures, content rating, store listing/assets, release notes, and the current provider policy. Record the tested commit, tool versions, package/version metadata, device matrix, verifier output, and artifact checksum without recording secrets.

## Distribution and rollback

- Upload the verified ARM64 AAB to a restricted **internal testing** track first. Install through the provider's test flow so Play-delivered signing/splits are covered; do not treat a locally bundletool-generated APK as equivalent to a store-delivered installation.
- Promote only after the release owner reviews device results and the provider accepts the bundle. Use an approved staged rollout and monitor crash/ANR and support signals before expanding availability. Keep the prior published version and its compatible save behavior available for rollback; do not lower or reuse a version code.
- Use an access-controlled release artifact store for signed bundles and their manifests/checksums. CI artifacts with short retention are for QA evidence only. Do not publish production-signed bundles in public workflow logs/artifacts or commit generated APK/AAB files.
- If the product selects a distribution channel other than Google Play, document its accepted artifact, signing model, privacy requirements, review gate, and rollback path before release; this repository has not chosen or exercised that channel.

## CI boundary

The main validation workflow creates a random, seven-day QA key in the runner's temporary directory, exports QA-signed AAB/APK artifacts, and deletes the key at the end of the step. Those packages verify export and installation mechanics only. The workflow has no production signing secrets and must stay that way until a separately approved protected-release design exists. The manual ARM64 emulator probe is test-only and uses no production signing secrets. It now reports guest boot, guest-ready ABI/API checks, APK install/package checks, Mobile launch health, offline save/pause/cold-relaunch restoration, and Compatibility launch health as separate bounded stages, with an always-uploaded diagnostic bundle. A staged emulator pass can establish only that bounded CI guest route; it does not establish a real-device matrix, Play-delivered installation, physical touch/safe-area behavior, performance/thermal/battery acceptance, production signing, or release readiness.
