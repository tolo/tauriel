# Technology Stack

> Auto-detected from workspace pubspecs (2026-06-12). Keep in sync as dependencies change.

## Languages
| Language | Version | Notes |
|----------|---------|-------|
| Dart | SDK `^3.11.0` | AOT-compiled to a native binary; FFI for native interop |

## Frameworks & Libraries
| Name | Version | Purpose |
|------|---------|---------|
| `shelf` | `^1.4.2` | HTTP server — the IPC layer (`tauriel_core`) |
| `shelf_router` | `^1.1.4` | Request routing for commands/pages |
| `shelf_static` | `^1.1.3` | Static asset serving (`web/`, vendored assets) |
| `ffi` | `^2.1.4` | C interop — webview C lib bindings (`tauriel_ffi`) |
| `args` | `^2.6.0` | CLI argument parsing (`tauriel_cli`) |
| `logging` | `^1.3.0` | Structured logging across packages |
| `path` | `^1.9.1` | Cross-platform path manipulation |
| HTMX | `4.0.0-beta4` htmax bundle (vendored) | Frontend interactivity — `hx-post`, SSE |
| Web Awesome Core | 3.10.0 (vendored, MIT) | Web component library (`tauriel_components`) |

## Infrastructure
| Service | Purpose | Notes |
|---------|---------|-------|
| webview C lib | Native window + system webview, loaded by the `tauriel_shell` helper process (ADR-006) | macOS first (v0.1); Windows/Linux via same lib (v0.2+) |
| OS webview (WKWebView) | Renders HTMX frontend | Provided by macOS |

## External Services
| Service | Purpose | Docs |
|---------|---------|------|
| pub.dev | Package publishing target (`tauriel_core`, `_ffi`, `_components`, `_cli`) | https://pub.dev |

## Dev Tools
| Tool | Purpose | Config |
|------|---------|--------|
| `test` | `^1.29.0` | Unit/integration tests |
| `lints` | `^6.0.0` | Lint rule set | `analysis_options.yaml` |
| `ffigen` | `^20.1.0` | Generate FFI bindings from C headers (`tauriel_ffi`) |
| `dart format` / `dart analyze` | Formatting + static analysis | `analysis_options.yaml` |

> Commands: `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md`.
