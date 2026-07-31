# ADR-006 Trade-off Matrix — Shell Process Composition

Date: 2026-07-10. Weights user-confirmed (iOS reduced from ADR-001's 25% after the
2026-07-10 iOS spike defer; a parallel iOS spike re-run keeps it at 15%).

Scale 1–5. Weighted total = Σ(weight × score).

| Criterion (weight) | O1: Dart parent + shell child | O2: launcher parent + Dart child | O3: single-process embedder now | O4: defer for Dart 3.13 |
|---|---|---|---|---|
| DX (25%) | **5** | 3.5 | 3 | 2 |
| Reliability/lifecycle (25%) | **4** | 5 | 2 | 1 |
| Time-to-MVP (20%) | **4** | 4 | 1 | 0 |
| Maintainability (15%) | **4** | 4 | 2 | 3 |
| iOS/future convergence (15%) | **4** | 4 | 5 | 3 |
| **Weighted** | **4.25** | **4.13** | 2.50 | 1.65 |

## Score justifications

**O1 — Dart parent spawns prebuilt signed native shell helper (recommended)**
- DX 5: `dart run bin/main.dart` opens the window; IDE F5 debugging natural;
  `dart compile exe` output remains the app binary; `Tauriel.run()` API, ADR-001 isolate
  design, and all hot-reload paths intact (FFI call → `Process.start` is the only change).
- Reliability 4: full empirical validation on macOS 26.5 (bundle identity, focus with
  explicit activate, quit cascade, kill matrix — experiments 4–7 in research.md), parent
  avoids the window server so DTS-93643's warning trigger doesn't apply; docked one point
  for the undocumented identity contract, **zero shipping precedent** for the shape, and
  SDK blast radius on macOS-version drift. Mitigations: CI smoke on macOS betas;
  dual-capable shell binary makes the O2 flip a build-layout change.
- MVP 4: shell is a small C/ObjC program in the existing dylib CI/signing pipeline;
  high S07 salvage (resolver, config, termination design, smoke tooling).
- Maint 4: one more signed artifact; tiny native codebase; v0.1 control surface = argv/env.
- Future 4: shell is the natural precursor of the single-process embedder host (O3) and
  makes v0.2 native menu bar natural.

**O2 — prebuilt native launcher is CFBundleExecutable, spawns Dart AOT server**
- DX 3.5: plain `dart run` yields a headless server (windowed dev requires `tauriel run`);
  IDE debugging becomes attach-based; the user's compiled binary is no longer the launched
  process. Dev/prod topology parity is clean (the shape every surveyed framework ships).
- Reliability 5: conventional macOS shape; identity by construction; `LAUNCHER_POC_OK`.
- MVP 4: comparable native work; larger ADR-001/FR1 rewrite (entrypoint inversion) + CLI
  orchestration work.
- Maint 4 / Future 4: as O1.

**O3 — single-process custom embedder now** (`dart_engine`/`dart_dll`)
- Refuted for v0.1: dart_engine is WIP source-build-only; dart_dll POC-grade (no arm64 CI,
  no AOT lib); JIT hot reload at risk; weeks of embedder work. Future 5: Dart 3.13's
  thread-ownership + `onEvent`/`handleEvent` APIs are exactly this machinery (and the
  iOS-shell path). Revisit when packaged.

**O4 — defer awaiting Dart 3.13** — empirically refuted (beta probes: standalone topology
unchanged; main-isolate pin aborts VM; APIs scoped to custom embedders; #38315 untouched).
Also fails v0.1 outright (no shell ships).

**Hybrid (O1 dev / O2 prod)** — rejected: no framework precedent; dev/prod topology
divergence. Retained as insurance only: shell binary ships dual-capable
(`--url` attach + `--serve-cmd` spawn, ~30 lines).

## Findings-filter outcomes

Round 1 (F1–F6): 6/6 VALIDATED — dependency recorded: O1's reliability-4 and the
validation gate are mutually dependent; gate must be blocking.
Round 2 delta (D1–D5): 5/5 VALIDATED — gate executed on macOS 26.5 (largest unknown
converted to verified behavior); prior-art basis corrected; TCC-equivalence stays
labeled as inference.
