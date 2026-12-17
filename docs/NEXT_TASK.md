# M7 Automation & Fishing — Completion Report and Remaining Gates

## M7 decision

**M7 is not complete as an end-to-end parity/release milestone.** The bounded SolarWorld automation/fishing prototype is implemented, and the official workflow covers full M1–M7 regression plus Android release-package validation. Exact-head staged run [50069656348](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069656348) exposes the ARM64 boot blocker: Android Emulator's QEMU2 backend does not support an ARM64 system image on the x86_64 host, even with `-accel off`. The first documented ARM64 `macos-26` dispatch [50072783137](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50072783137) never acquired a hosted runner after 15 minutes because of reported capacity constraints, so no host steps ran. The alternate documented ARM64 `macos-15` host ran preflight on [50076576048](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50076576048), but `boot_guest` failed when the emulator exited before guest readiness; no app stage ran, and artifact/log downloads returned EOF. The updated reporter now preserves up to 80 lines of the boot-stage output (locally tested); dispatch the exact head to determine the emulator's initiating error. If runner acquisition again blocks, retry when capacity is available or after the repository owner confirms an entitled larger ARM64 runner. The earlier ARM64 Linux-host attempt [50009707293](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50009707293) failed before boot because SDK Manager did not offer the emulator package on `aarch64`; the prior combined x86 guest/app run [50010533415](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50010533415) is also opaque and is not acceptance evidence. A separate full x86_64 Android run [50069621522](https://github.com/rsak0730-cmyk/Solar-punk/actions/runs/50069621522) passed all eleven Godot suites and package checks but failed TalkBack camera activation; no ARM64 guest or app test passed. Broader Phase 8 acceptance also remains open because current-source catalogues/rules are incomplete, physical-device and actual assistive-technology acceptance is pending, offline/suspend/long-session requirements remain open, and production signing has not been configured. Do not start M8/Phase 9 until these gates are closed or explicitly descoped and M7 is accepted.

The staged reporter now includes bounded original-log excerpts in failure annotations and the workflow summary so root causes remain visible if Actions artifact downloads fail. Use the [official M7 validation workflow](https://github.com/rsak0730-cmyk/Solar-punk/actions/workflows/m5-validation.yml) with `run_arm64_emulator_probe=true` for the isolated native-host ARM64 probe; the subsequent exact-head run and evidence artifact determine whether boot and app stages passed. CI artifact names include the tested commit SHA.

## Implemented bounded prototype

- Finite location-specific fishing, manual catches, powered Fishing Drone delivery, source-stock persistence and deterministic test tables.
- Finite-source transport drones, filters/routes/intervals/priorities, bounded cargo, Resource Depots, power/range checks, atomic inventory movement and persisted task/flight state.
- An original powered sprinkler that spends finite cistern water on one nearest eligible plot; it is not claimed as source-specific farmbot parity.
- HUD/F8 Automation & Fishing panel, per-device draft retention, keyboard/gamepad focus, accessible names/descriptions and synthetic responsive/safe-area properties.
- M1–M6 snapshot compatibility when M7 payloads are absent, plus restore preflight that rejects malformed data before live-state mutation.

New item/location/loot/building IDs, schedules, values, ranges, capacities, visuals and sprinkler rules remain provisional SolarWorld prototype content—not Solarpunk 1.4 parity claims. The detailed source-to-implementation audit is in [`MILESTONE_7_AUTOMATION_AND_FISHING.md`](MILESTONE_7_AUTOMATION_AND_FISHING.md); the 51-row source register remains authoritative in [`FEATURE_PARITY_TRACKER.md`](FEATURE_PARITY_TRACKER.md).

## Validation evidence to retain

- The official Godot 4.8 workflow runs static project validation, Python tests, format/lint, import, 120-frame main-scene smoke, all eleven Godot suites (M1–M7 regression), and M5–M7 layout/capture assertions.
- Android export checks include the ARM64 debug APK, Compatibility APK, x86_64 emulator APKs, the ARM64 release AAB, and an x86_64 release-mode QA APK. AAB and APK verifiers check archive/signature/package/ABI; the release APK also checks the target SDK and no-Internet-permission contract.
- Android API 35 emulator QA runs the offline save/lifecycle/TalkBack assertions against the Mobile debug build, then installs/launches the Compatibility build offline and installs/launches the release-mode x86_64 QA APK offline, checking that its process and resumed activity remain healthy. The API 35 debug/Compatibility QA was already accepted on commit `ee92822f3917b37538f2b3fdb3a89cc3ae52a96a`; avoid a separate redundant rerun. The final exact-head workflow run is the authoritative check for this updated code; the completion handoff records its result and artifacts.
- Release AAB/APK signatures use an ephemeral CI QA key that is deleted after the workflow step; those artifacts are not production/store-signed. The x86_64 release APK is an emulator-test build; the Android production-ABI candidate is the ARM64 AAB.
- The tracked desktop/compact M7 screenshots remain the user-approved captures. Later CI-generated images are regression artifacts only unless separately reviewed.

## Remaining acceptance gates

1. **Physical Android:** real ARM64 installation/launch, touch and safe-area/cutout behavior, performance/memory, thermal/battery checks.
2. **Accessibility:** TalkBack/VoiceOver or equivalent on a real device, announcement quality and usable focus/touch behavior. Automated property/tree assertions do not establish assistive-technology acceptance or WCAG conformance.
3. **Source parity:** verify current 1.4 fishing locations/loot and drone/farm automation catalogues/rules from official current evidence or a declared reference build; keep AUT-01, AUT-02 and FSH-01 in progress until then.
4. **Lifecycle and phase scope:** decide offline advancement and suspend/resume behavior; retain longer-session and fault-injection coverage; close broader Phase 8 requirements.
5. **Release operations:** configure and protect the real production signing key/versioning and exercise the actual store/release process. CI QA signing is not production signing.

The release/package emulator workflow is useful CI evidence, not a physical-device sign-off. No parity row or roadmap phase is marked Complete from this bounded prototype. M8/Phase 9 remains out of scope until M7's completion decision changes.
