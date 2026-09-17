# iOS Deep Spike – Retained Evidence Bundle

Minimal reviewable bundle behind the three spike reports:

- `docs/research/ios-deep-spike-2026-07-10.md` (Stage A, simulator)
- `docs/research/ios-deep-spike-stage-b-2026-07-11.md` (Stage B, physical device)
- `docs/research/ios-deep-spike-entropy-api-2026-07-11.md` (entropy API hardening)

Retained 2026-09-02 from the ignored scratch directory `.agent_temp/ios-deep-spike/`
(F3 of `docs/specs/0.2/ios-deep-spike-mixed-review-codex-2026-08-06.md`; review reports are
date-stamped process output and gitignored, so that path resolves only on the reviewing machine).
Split 2026-09-17 into committed, local-only, and external tiers:

- **Committed** (this directory, about 0.5 MB): sources, patch, project definitions, seal
  manifests, every device-run log under 20 KB, the concise B1–B3 evidence extracts, the device
  screenshot, and the device JSON records.
- **Local-only** (`local/`, gitignored, 1.9 MB): the two raw device consoles and the Stage B Xcode
  device build console, kept for its signing output. Their digests are sealed in `manifests/` and
  listed under "Local-only files" below; the extracts in `logs/` carry their verdict lines.
- **External** (`.agent_temp/ios-deep-spike/`, about 2.5 GB): generated runtime products
  (XCFrameworks, `.app` bundles, snapshots) and every other build console, Stage A and entropy
  alike. Digests in `manifests/`.
- **Not retained anywhere**: `stage-b-environment.log`, `stage-b-device-details.log`,
  `device-details.json`. They carry the device serial and ECID, its tunnel address, and the
  developer's signing-identity hashes; their digests remain in the manifests. The `devicectl`
  device UUID, already recorded in the spike spec, remains in `device-apps-probe.json` and
  `stage_b/device/*.json`.

## Layout

| Path | Content |
|---|---|
| `src/` | Stage A and Stage B probe sources: Swift hosts, C++ bridges, Dart probes, Info.plists |
| `stage_b/StageBProbe.xcodeproj/` | Stage B Xcode project definition |
| `entropy_api/` | Public-entropy consumer bridge and its Xcode project definition |
| `build_runtime.sh` | Pin-guarded `dart_engine` AOT runtime build for both iOS slices → XCFramework |
| `dart-engine-entropy-api.patch` | Additive public `DartEngine_InitWithEntropySource` patch against the pinned SDK |
| `manifests/*.sha256` | Stage A artifact/log/input seals, Stage B input/evidence seals, entropy input/evidence/original seals |
| `logs/` | Stage B and entropy device-run logs under 20 KB: install and cold-start runs, the concise B1–B3 evidence extracts, B4 summaries, signing/symbol/size scans, XCFramework signature checks, Stage B `tauriel_core` test and static-check logs. Zero-byte logs from the seals are not copied. |
| `local/logs/` | Gitignored: the two raw device consoles and the Stage B Xcode device build console |
| `stage_b/device/` | Stage B device screenshot (`stage-b-device.png`), install and installed-app JSON records |
| `device-apps-probe.json` | Installed-app probe output from the device |
| `bundle-manifest.sha256` | SHA-256 of every committed file in this bundle |

## Local-only files

Gitignored under `local/`; verify with `shasum -a 256`.

| File | SHA-256 |
|---|---|
| `local/logs/b1-b2-device-scheme-runtime.log` | `1196ae1b085e02aa7283a367358b47a83eb07aa41c8d51856889af8bdd6393c3` |
| `local/logs/b3-device-localhost-runtime.log` | `b62f6af0fe23f36686988e778320a151791a4484bebe3c93462daaff4c6c2ea0` |
| `local/logs/b1-stage-b-xcode-device-build.log` | `4b1056b166cf07063ed65fd081f8ee75abad7649cbe5c6815632d0a1f3d5285d` |

## Provenance

- Dart SDK pin: `3.13.0-282.0.dev`, commit `bfacaf1d6fd91fb6f395e0ddc8a8ee60dc9f3fb1`.
- Stage A toolchain: Xcode 26.5 / iOS 26.5 simulator. Stage B: Xcode 27 Beta 3 / iOS 27 Beta 3 device (skew recorded in the Stage B report).
- Manifest entries are repo-root-relative `.agent_temp/ios-deep-spike/...` paths: they verify with `shasum -a 256 -c` only while that scratch directory exists. The SHA-256 digests of seven manifests are quoted in the reports (`artifact-manifest`, `log-manifest`, `a2-tauriel-inputs`, `stage-b-inputs`, `stage-b-evidence`, `entropy-api-inputs`, `entropy-api-evidence`), so a copy of this bundle proves those are the manifests the reports anchor. `entropy-api-originals.sha256` is named by the entropy report but its own digest is not quoted there.

## Reproducing

1. Check out dart-lang/sdk at the pin with depot_tools (`gclient sync -D`).
2. Run `build_runtime.sh` with `DART_SDK_ROOT`, `DEPOT_TOOLS`, `SPIKE_ROOT` set; it refuses any other `HEAD`. Note it checks only the commit, not a clean tree (review finding F6).
3. For the entropy slice: `git apply dart-engine-entropy-api.patch` in the SDK, rebuild, then build `entropy_api/StageBEntropyProbe.xcodeproj` against the patched XCFramework.
4. Stage B: build `stage_b/StageBProbe.xcodeproj` with a development team set; launch as in the Stage B report (`localhost` launch argument selects the fallback leg).

Stage A (A1–A6) was driven by shell commands recorded in the Stage A report, not Xcode projects; its sources are in `src/` and its artifacts are anchored by `artifact-manifest.sha256`, but no scripted rebuild of the Stage A probe apps exists.

Device-only evidence (B1–B4, C4–C5) remains signed historical evidence; it is not re-derivable from a clean clone without hardware.
