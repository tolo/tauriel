# ADR-004: Transport Seam — the Shelf Handler Is the Abstraction

**Status**: Proposed (2026-06-12)
**New decision** (no prior brief) — introduced by the 2026-06 reboot's macOS+iOS scope.

## Context

macOS serves the webview over loopback HTTP; iOS (v0.2) cannot rely on sockets (backgrounding kills listeners; ATS exceptions) and uses a `WKURLSchemeHandler` custom scheme like Tauri v2/Capacitor. `tauriel_core` must stay identical across both. htmx 4's SSE extension is fetch/ReadableStream-based (not `EventSource`), so streamed responses can ride a custom scheme — validated on a physical device by the iOS deep spike, 2026-07-11 (`docs/research/ios-deep-spike-stage-b-2026-07-11.md`); the loopback leg remains the proven fallback.

## Decision

**Option B — the Shelf `Handler` is the seam. No additional abstraction layer.**

- `tauriel_core` produces exactly **one Shelf `Handler`** (`FutureOr<Response> Function(Request)` — transport-agnostic by type).
- v0.1 macOS: `shelf_io.serve(handler, '127.0.0.1', port)` — loopback HTTP is just the first adapter.
- iOS later: the Swift host bridges `WKURLSchemeTask` → in-process Shelf `Request` → same handler → streams the `Response` back via `didReceive` chunks. No socket.
- **SSE is modeled as a streamed `Response` body** (`Content-Type: text/event-stream`), so the event bus rides either transport unchanged.
- Per findings filter: **no named `TaurielTransport` interface until the iOS spike passes** — a one-implementation interface adds a layer with no second consumer. The seam is documented, not reified. The spike passed 2026-07-11 without needing one (the probe consumed `TaurielApp.buildHandler` directly); whether the v0.2 iOS adapter story reifies the seam is that story's decision.

### Discipline rules (enforced in core, transport-blind)

1. CSRF token validated on every mutating (non-GET/HEAD/OPTIONS) request **regardless of transport** — never trust loopback binding alone. (Strengthened from "POST" 2026-06-12 with the v0.1 PRD reboot: htmx 4 issues PUT/DELETE/PATCH, so the invariant is method-class-anchored.)
2. Core code must not assume socket semantics (no reliance on remote address, connection counts, or port identity for logic or security).
3. Server→client push is only ever a streamed response body — no transport-specific push channel.
4. **The webview's document origin is always the local seam** (`http://127.0.0.1:PORT` on macOS, `tauriel://localhost` on iOS) — the webview is never pointed at a remote origin (added 2026-07-08). Remote-rendered UI and remote/CDN assets enter only through the Dart side of the seam (a Shelf handler that fetches upstream — a special case of the mounted-external-handler slot, S01/REQ-002), so from the webview's view everything is same-origin and the CSRF/CSP/cookie model has exactly one origin to reason about. Pointing the webview cross-origin reintroduces nav-policy, allowed-origins, TLS, cookie-persistence, and dual-origin session/CSRF concerns that this seam exists to avoid. Loading a remote asset cross-origin (widening CSP to trust an external origin) is the one sanctioned exception and is an explicit, per-app, allowlisted decision — never a blanket loosening (see ADR-005).

## Consequences

**Positive**: zero v0.1 cost; full `trellis_shelf` middleware reuse (CSRF, security headers, engine injection); iOS becomes "write one adapter", not "rewrite core"; the discipline rules prevent the classic loopback-trust regression.
**Negative**: Shelf becomes a hard, load-bearing dependency of the public API (acceptable — it already is, and it's the Dart-team-maintained standard); iOS streaming-SSE viability is validated for GET/SSE on device (2026-07-11); HTTP-equivalent request/response marshalling through the scheme is a v0.2 adapter requirement, not yet demonstrated (`docs/specs/0.2/ios-deep-spike.md` → carry-forward criteria).

## Alternatives Considered

| Option | Score | Rejection |
|---|---|---|
| C — defer entirely (loopback only, refactor later) | 3.75 | Invites accidental socket-coupling that surfaces as a core rewrite when iOS lands |
| A — full custom transport interface (own request/response types) | 3.50 | Destroys `trellis_shelf` middleware reuse and Shelf ecosystem leverage for zero v0.1 benefit |

## Validation Gates

- iOS spike must demonstrate: `WKURLSchemeTask` incremental `didReceive` delivery feeding an htmx 4 fetch-based SSE stream (connect, event dispatch, reconnect behavior). **Met 2026-07-11**: Stage A A3 (simulator) and Stage B B2 (physical iPhone 13 mini) observed pre-finish chunks, named-event dispatch, `stop`, and reconnect through the real cached Tauriel `Handler`.

## Project Compliance

Preserves HTTP-as-IPC (the IPC is the Handler contract, not the socket); upholds CSRF + loopback rules and strengthens them to be transport-independent.

## References

- Trade-off artifacts: `docs/research/tauriel-v0.1-adrs/`
- `docs/research/07-mvp-reboot-research.md` §5 (iOS transport analysis, Tauri v2/Capacitor prior art)
- https://four.htmx.org/extensions/hx-sse/ · https://v2.tauri.app/concept/architecture/ · https://pub.dev/packages/shelf
