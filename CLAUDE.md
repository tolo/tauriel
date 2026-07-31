# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

**Tauriel** — A lightweight, opinionated toolkit for building cross-platform desktop apps in pure Dart: a Dart backend + HTMX frontend, rendered in a native OS webview. Inspired by Tauri, but a fresh Dart-native design, not a port. No Flutter, no Node.js, no npm.

Architecture: Dart Shelf HTTP server (commands, SSE events, static assets) + native webview via C FFI. The webview loads `localhost:PORT` — HTMX + SSE over HTTP IS the IPC (no custom JS↔native bridge needed).

## Design Philosophy

- **Pure Dart** — No Flutter runtime, no Node.js/npm. AOT-compiled native binary + OS webview
- **HTMX-native IPC** — Shelf serves HTML fragments via HTTP; SSE handles server→client push. No custom JS bridge
- **Opinionated stack** — Dart Shelf + HTMX 4 + Trellis templating (`trellis` + `trellis_shelf`) + Web Awesome Core, pinned exactly at 3.10.0
- **Minimal** — Small API surface, few dependencies, auditable codebase
- **macOS-first, iOS-proofed** — v0.1 ships macOS via a native `tauriel_shell` helper process over the webview C lib (ADR-006); the Shelf Handler is the transport seam (ADR-004) so an iOS scheme-handler shell (v0.2) needs no core changes. Windows/Linux follow via the same C lib

## Package Structure (Dart pub workspace)

```
packages/
  tauriel_core/        # Core framework: Shelf backend, command registry, SSE event bus,
                       # response types, static asset serving. No native deps.
  tauriel_ffi/         # Native shell layer: resolves and supervises the signed tauriel_shell
                       # helper process (ADR-006). macOS v0.1 (window only),
                       # menu bar + cross-platform v0.2+
  tauriel_components/  # Vendored frontend assets: HTMX 4 (htmax bundle),
                       # Web Awesome Core 3.10.0, base CSS, tauriel.js
apps/
  tauriel_cli/         # CLI tool: `tauriel create`, `tauriel run`, `tauriel build`
templates/
  default/             # Starter app template for `tauriel create`
```

## Key Architecture Patterns

- **Shell process composition (ADR-006)**: standalone Dart never runs on macOS OS thread 0, so it cannot host the Cocoa event loop. The Dart process is the parent; it spawns a signed native `tauriel_shell` child that owns thread 0 and shows the window. Shelf server runs in a background isolate; the main isolate spawns the shell and awaits its exit. WebView loads `localhost:PORT`
- **Command system**: Named Dart functions auto-routed as `POST /command/<name>`, invoked from HTMX via `hx-post`
- **SSE push**: morph-based `app.refresh()` is the default primitive; capped stream-action vocabulary + raw `app.emit('event', data)` via the `GET /events` streamed response. Consumed by htmx 4's fetch-based SSE extension
- **Trellis rendering**: `app.page()` and command handlers render Trellis templates as full pages or HTMX fragments via `trellis_shelf`
- **Vendored assets**: HTMX 4 + component library bundled locally, no CDN dependency
- **CSRF security**: `trellis_shelf` middleware (reused, not in-house), validated on all mutating (non-GET/HEAD/OPTIONS) requests, transport-independent
- **Dev hot reload (MVP requirement)**: template/CSS instant via Trellis devMode + `trellis_dev`; Dart via VM-service reload with server-isolate-restart fallback (ADR-001)
- **ObjC menu bar shim**: Deferred to v0.2. Small (~80 line) Objective-C dylib for macOS menu bar (NSStatusBar)

## Key Documentation

- **v0.1 PRD**: `docs/specs/0.1/prd.md` — MVP product requirements (rebooted 2026-06-12: macOS, Trellis + HTMX 4, hot reload, iOS-proofed; supersedes `prd-2025-superseded.md`)
- **Research**: `docs/research/` — Tauriel design research, FFI deep-dive, Dart native interop reference
- **Original idea**: `docs/specs/idea-original.md`
- **Guidelines**: `docs/guidelines/` — development, web dev, key commands


---


## Project Document Index

<!-- AndThen workflow skills (clarify, spec, plan, architecture, etc.) read this table to
     locate where this project keeps its documents. Paths are relative to repository root. -->

| Document Type        | Location                                       | Notes                                                      |
|----------------------|------------------------------------------------|------------------------------------------------------------|
| Product              | `docs/PRODUCT.md`                              | Product vision and high-level requirements                 |
| Product Backlog      | `docs/PRODUCT-BACKLOG.md`                      | Requirements registry (REQ-IDs)                            |
| Roadmap              | `docs/ROADMAP.md`                              | Phases with success criteria                               |
| Specs & Plans        | `docs/specs/<version-or-feature>/`             | PRDs, plans, FIS (e.g. `docs/specs/0.1/`)         |
| Decisions            | `docs/DECISIONS.md`                            | ADR index + Still Current / Pending                        |
| ADRs                 | `docs/adrs/`                                   | Architecture Decision Records (incl. ADR briefs)           |
| Research             | `docs/research/`                               | Design research, FFI deep-dive, native interop             |
| Architecture         | `docs/ARCHITECTURE.md`                         | Components + data flow                                      |
| Stack                | `docs/STACK.md`                                | Technology stack with versions                             |
| Ubiquitous Language  | `docs/UBIQUITOUS_LANGUAGE.md`                  | Domain glossary                                            |
| Guidelines           | `docs/guidelines/`                             | Development guidelines                                     |
| State                | `docs/STATE.md`                                | Shared, committed cross-session state                      |
| State (local)        | `docs/STATE.local.md`                          | Per-developer, **gitignored** session-local state          |
| Learnings            | `docs/LEARNINGS.md`                            | Traps, domain insights, error patterns                     |
| Tech Debt            | `docs/TECH-DEBT-BACKLOG.md`                    | Known tech debt (created on first write)                   |
| Key Dev Commands     | `docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md`  | Dev, test, build commands                                  |
| Original Idea        | `docs/specs/idea-original.md`                  | Original project idea                                      |
| Agent Temp           | `.agent_temp/`                                 | Temporary agent workspace (reviews, research, QA)          |


---


## Conventions

- Lean dependencies — only what's needed per package
- HTTP as IPC: all webview↔backend communication via localhost Shelf (no custom JS channels)
- SSE for server→client push, HTTP POST for client→server actions
- Vendored third-party assets in `packages/tauriel_components/assets/` — see `VENDORS.md`
- CLI via `package:args`, HTTP via `package:shelf`


---


## Workflow Rules, Guardrails and Guidelines

### Foundational Development Guidelines and Standards
Always fully read relevant guidelines below as needed, based on the type of work being done:
- _`docs/guidelines/DEVELOPMENT-ARCHITECTURE-GUIDELINES.md`_ when doing development work
- _`docs/guidelines/WEB-DEV-GUIDELINES.md`_ when doing web development work
- _`docs/guidelines/UX-UI-GUIDELINES.md`_ when doing UX/UI work (HTMX views, web components, the default template)


### Do Not / Never

<!-- Project-specific prohibitions. Universal rules live in the global CRITICAL-RULES-AND-GUARDRAILS.md. -->

- Never add a custom JS↔native bridge – HTMX + SSE over localhost HTTP **is** the IPC; a bridge breaks the core architecture.
- Never load HTMX, the component library, or any frontend asset from a CDN – assets are vendored in `tauriel_components` for offline, auditable, internet-free runtime.
- Never introduce Flutter, Node.js, or npm dependencies – pure Dart (AOT binary + OS webview) is the defining product constraint.
- Never call the webview C API from Dart, and never expect Dart to own the macOS main thread – standalone Dart never runs on OS thread 0, so AppKit/WKWebView calls SIGTRAP. The native `tauriel_shell` child process owns thread 0 and the window (ADR-006); Dart supervises it. The Shelf server stays in a background isolate.
- Never bind the Shelf server to a non-loopback interface – bind `127.0.0.1` and validate the CSRF token on all mutating requests (never trust loopback alone – ADR-004); a wider bind exposes the app to local cross-app attacks.


### Visual Validation Workflow

The default app renders HTMX + web components in the OS webview. To validate UI, run the app and load `localhost:PORT`, then use the `chrome-devtools` MCP (or `agent-browser`) to screenshot and compare against expectations. See `docs/guidelines/WEB-DEV-GUIDELINES.md` and `docs/guidelines/UX-UI-GUIDELINES.md`.


---


## Vital Documentation Resources
- **Dart** — https://dart.dev/guides — Language reference, core libraries, effective Dart
- **Dart FFI** — https://dart.dev/interop/c-interop — C interop reference
- **Dart Objective-C interop** — https://dart.dev/interop/objective-c-interop — macOS native bindings
- **HTMX 4** — https://four.htmx.org/ — Web UI attribute reference (v0.1 pins 4.0.0-beta4)
- **Trellis** — https://pub.dev/packages/trellis — Template engine (local repos: `~/Repos/Libs/trellis/`)
- **Web Awesome** — https://webawesome.com/ — Component library, pinned exactly at Core 3.10.0 (Shoelace 2.x superseded)
- **webview C lib** — https://github.com/webview/webview — Native webview C API
- **shelf** — https://pub.dev/packages/shelf — Dart HTTP server

**IMPORTANT**: When lookup of documentation (such as API documentation, user guides, language references, etc.) is needed, or when user asks to lookup documentation directly, _always_ execute the documentation lookup in a separate background sub task (use the _`cc-workflows:documentation-lookup`_ agent). This is **CRITICAL** to reduce the load on the main context window and ensure that the main agent can continue working without interruptions.


---


## Useful Tools and MCP Servers

### Command line file search and code exploration tools
- **ripgrep (rg)**: Fast recursive search. Example: `rg "CommandRegistry"`. _Use instead of grep_ for better search performance.
- **ast-grep**: Search by AST node types. Example: `ast-grep 'import { $X } from "supabase"' routes/`
- **tree**: Directory structure visualization. Example: `tree -L 2 packages/`

### Context7 MCP - Library and Framework Documentation Lookup (https://github.com/upstash/context7)
Context7 MCP pulls up-to-date, version-specific documentation and code examples straight from the source.
**Only** use Context7 MCP via the _`cc-workflows:documentation-lookup`_ sub-agent for documentation retrieval tasks.

### Fetch (https://github.com/modelcontextprotocol/servers/tree/main/src/fetch)
Retrieves and processes content from web pages, converting HTML to markdown for easier consumption.
**Only** use Fetch MCP via the _`cc-workflows:documentation-lookup`_ sub-agent for documentation retrieval tasks.

### Dart and Flutter MCP Server (https://github.com/dart-lang/ai/tree/main/pkgs/dart_mcp_server)
The Dart Tooling MCP Server exposes Dart and Flutter development tool actions to compatible AI-assistant clients.
Contains tools such as `pub`, `run_tests`, `dart_format`, `dart_fix` etc.

### Dart LSP Plugin (`.claude/plugins/dart-lsp/`)

Project-scoped LSP plugin that spawns `dart language-server` (Dart analysis server). Provides real-time code intelligence **complementing** the Dart MCP server (`mcp__dart__*` tools). Instant diagnostics after edits, hover/type info, goToDefinition, findReferences, call hierarchy — resolves symbols across pub workspace package boundaries.

**Analyzer hygiene**: When the LSP reports diagnostics (errors, warnings, lints) on files you're editing, fix them immediately — don't leave analyzer issues behind. Run `dart analyze` on affected packages to verify clean output before declaring work done.

### MCP Servers for visual validation and UI testing/exploration
Use the `chrome-devtools` for visual validation and UI testing/exploration.


---


## Key Development Commands

See `<repository_root>/docs/guidelines/KEY_DEVELOPMENT_COMMANDS.md` for key commands related to development, running, testing, formatting, linting, and building.

**Always** read this file before or after modifying code, to make sure you use the correct commands.


---
