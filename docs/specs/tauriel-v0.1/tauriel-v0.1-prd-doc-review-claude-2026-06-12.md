# Doc Review: Tauriel v0.1 PRD (reboot)

- **Scope**: `docs/specs/tauriel-v0.1/prd.md` (new PRD, 2026-06-12, replacing `prd-2025-superseded.md`)
- **Review mode used**: doc
- **Intent Context**: ADR-001..004 (`docs/adrs/`), `docs/research/07-mvp-reboot-research.md`, `docs/research/tauriel-v0.1-adrs/recommendation.md`, `docs/PRODUCT.md` (capability table pre-reboot, itself stale), user-confirmed reboot decisions (Trellis reuse, HTMX 4 pin, hot reload as MVP, open component-library pin, macOS-only/iOS-proofed, two spikes, Hotwire conventions)
- **Reconciliation Ledger**: none (doc-only review, no governing FIS)
- **Report location**: tier 2 spec-directory match
- **Execution**: rubric pass + Critic pass as parallel sub-agents (`review-critic`); findings merged and filtered by orchestrator

## Guardrails

Guardrails Coverage: 7 checked, 0 findings.
Checked (verifiable in artifact): en dashes not em dashes (grep: clean); no AI attribution; real dates (2026-06-12 from `date`); no time/effort estimates (spikes carry no durations); Never-rules alignment (no JS bridge – bridge components deferred; no CDN – vendored; pure Dart – Swift-host concession documented per ADR-002; server in background isolate; loopback bind + CSRF, strengthened to transport-independent); lean/proportional scope; PRD-template conformance (defects found are recorded as lens findings, not double-counted here).

## Executive Summary

The PRD is structurally sound, ADR-faithful, and bidirectionally traceable (verified clean by the rubric pass). The findings cluster into: (1) **priority-consistency defects** – launch criteria demand items labeled Should/Could (FR12, publishing, README, FR14 spike) and FR1's AC references a P2 feature; (2) **composition gaps across the restart story** – CSRF token lifecycle, refresh-on-reconnect ownership, restart actor, in-memory state loss; (3) **overstated or undefined mechanics** – Gatekeeper vs non-notarized distribution, template bundling vs the resolver chain, request-id de-dup, `data-permanent` ownership, dev-mode framework-asset resolution. All are bounded text edits; none change the document's shape.

Findings Filter: 35 raw findings from 2 passes → 28 merged → 26 accepted (24 Fix / 2 Note), 2 merged-away duplicates retained under their merged IDs. 0 CRITICAL · 3 HIGH · 15 MEDIUM · 10 LOW (merged set).

## Findings

### HIGH

**M4 – Restart actor unnamed; production crash behavior contradicts edge-case table**
- Severity: HIGH · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR9 AC (fallback), FR1, Edge Cases "Server isolate dies"
- Finding: The isolate-restart fallback names no actor that can perform it (the main isolate is blocked in `webview_run()`; the VM service has no isolate-spawn RPC). The edge-case row "respawned on the same port" silently extends restart-recovery to production, where no respawner exists – a production crash would leave a live window over a dead server.
- Fix (conservative, ADR-aligned): (a) scope the edge-case row to dev mode; add a production row: server-isolate exit/error terminates the app process (main isolate monitors the isolate's exit/error ports before blocking; no supervision in v0.1). (b) Add to FR1 AC: production server-isolate death → app process terminates. (c) Add the restart-actor mechanism (CLI-driven vs in-process supervisor isolate) to FR13's spike scope – it validates the dev loop anyway.
- Rationale: contradiction resolution implied by ADR-001 + conservative MVP convention; no new architecture invented (mechanism question delegated to the existing spike).

**M5 – Distribution flow incompatible with notarization being out of scope (Gatekeeper)**
- Severity: HIGH · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: FR10 AC, User Flow 2, Out of Scope
- Finding: "Recipient opens the .dmg, drags the app to Applications, runs it" fails on macOS 12+ for a non-notarized download (quarantine → Gatekeeper block). FR10's AC "the built .app launches on another Mac" fails exactly as written for the normal transfer path.
- Fix: state the v0.1 contract explicitly in FR10 + Flow 2 + an edge-case row: build re-signs ad-hoc by default (optional `--identity`); distribution to other machines requires the recipient right-click-Open (or `xattr -d com.apple.quarantine`) until notarization lands (out of scope, manual). Also resolves M-sub: which identity `tauriel build` uses (rubric F5: ad-hoc default, flag optional).

**M6 – CSRF token lifecycle undefined across the server-isolate restart FR9 makes routine**
- Severity: HIGH · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: FR7, FR9, Data Requirements, Edge Cases "CSRF token mismatch"
- Finding: "Token material generated per app launch" + "the webview is unaffected by restart" cannot both hold: if the HMAC key regenerates on respawn, every open page holds a stale token and all POSTs 403 after every Dart-code restart – destroying the hot-reload DX this reboot exists to deliver.
- Fix: add AC to FR9 (and note in FR7/Data Requirements): CSRF key material survives server-isolate restart (passed through the respawn bootstrap) so open pages keep working; "generated per app launch" means per process launch, not per isolate spawn. Record as a documented assumption in the Decisions Log if needed.

### MEDIUM

**M1 – Launch criteria require FR14 conclusion; FR14 says it does not gate launch**
- Severity: MEDIUM · Confidence: 95 · Class: code-defect · Routing: Fix
- Location: Executive Summary Success Metrics vs FR14
- Fix: canonical FR wins – reword the launch-criteria bullet to "FR13 spike concluded with recorded outcome; FR14 concluded **or explicitly deferred with a recorded roadmap decision**".

**M2 – Launch-required items labeled Should; FR8 (Must) depends on FR12 (Should)**
- Severity: MEDIUM · Confidence: 90 · Class: code-defect · Routing: Fix
- Location: Success Metrics vs MoSCoW; FR8 AC; FR12 Priority
- Finding: Todo demo (FR12), pub.dev publishing, and README quick-start are launch criteria but sit at Should/P1; FR8's Must AC hard-depends on the todo template (Must→Should inversion).
- Fix: promote FR12 to Must/P0 (update its `**Priority**:` line, the glance tag, US-table if affected, and MoSCoW lists); add "publish packages to pub.dev" and "README quick-start" to the Must list. Update the Capabilities-at-a-Glance tag to match.

**M3 – FR1 (Must) AC requires `app.use()`, which is US14 Could/P2**
- Severity: MEDIUM · Confidence: 95 · Class: code-defect · Routing: Fix
- Location: FR1 AC bullet 2 vs US14 / MoSCoW Could
- Fix: remove `app.use()` from FR1's AC (keep `app.command()`, `app.page()`, `app.emit()`); US14 remains the sole home for middleware.

**M7 – Template bundling claims the FR5 resolver chain; ADR-003 routes templates via Trellis loaders**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR10 AC vs FR5 / ADR-003
- Fix: FR10 states templates are bundled by copying the `templates/` directory into `Contents/Resources/` (named exception); the resolver-chain enumeration claim applies to `web/` + framework assets only. Adjust the "FR5 enumeration prevents drift" edge-case recovery cell accordingly.

**M8 – Routing precedence between registered pages and static `web/` paths unspecified**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR5 URL namespace vs FR4 `app.page()`
- Fix: one sentence in FR5: registered routes (commands, pages, `/events`) take precedence; static resolution is the fallback. Note in FR12 that `/` in the default template is a rendered page, and align FR5's "`GET /` serves the app's index" wording.

**M9 – Reconnect recovery has no owner: nothing requires a refresh on SSE (re)connect**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR3 AC, Flow 4 step 3, Edge Cases "Server isolate dies"
- Finding: A stub that merely re-opens the stream passes FR3 while the UI stays stale after every restart.
- Fix: add FR3 AC: on SSE reconnect, the client re-fetches and morphs the current page (`tauriel.js` reconnect handler) – the recovery path cited in the edge-case table becomes a requirement.

**M10 – "Request-id de-duplication" named but never defined**
- Severity: MEDIUM · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: FR3 AC (`app.refresh()`)
- Fix: define Turbo 8 semantics in one clause: `tauriel.js` attaches a generated request id to each mutating request; refresh events carry the id of the originating request; the initiating client suppresses its own refresh (it already swapped the response).

**M11 – pub.dev launch criterion has an unstated upstream precondition (Trellis SDK packages)**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: Success Metrics, Dependencies table, Assumptions
- Finding: pub.dev rejects path/git dependencies; `trellis_shelf`/`trellis_dev` are pre-release and may not be published.
- Fix: add to the Dependencies table row(s) and as a precondition note on the publish criterion: `trellis_shelf` + `trellis_dev` must be published to pub.dev before `tauriel_core` can publish (same author – coordinated release).

**M12 – Component-library pin has no closure mechanism or fallback**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR11, Decisions Log, Key Constraints
- Fix: extend the Decisions Log row: decision point is "before FR11 vendoring work starts"; fallback ordering if Web Awesome 3.x verification fails: Shoelace 2.x accepted-as-frozen → plain Trellis + base CSS only. Mirror one line in FR11.

**M13 – FR7 rests on unverified `trellis_shelf` header-only capability with no sequencing**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR7 AC, Assumptions
- Fix: make the verification explicit and early: add to FR7 AC "WKWebView cookie behavior and `trellis_shelf` header-only support verified before FR7 implementation begins; contingency: patch `trellis_shelf` upstream (same author)".

**M14 – FR1 AC mandates detection Dart cannot perform ("non-top-level `setup` fails fast")**
- Severity: MEDIUM · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: FR1 AC bullet 5 vs ADR-001 context (sendable closures cross isolates since Dart 2.15)
- Fix: reword to the implementable contract: "an unsendable `setup` function fails fast with an actionable error explaining the top-level/static requirement".

**M15 – Dev-mode framework-asset resolution mechanism left unresolved for the only real consumer**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR5 AC (scope-trim bullet)
- Finding: For a scaffolded app depending on hosted `tauriel_components`, the only dev filesystem location is the pub cache, which needs package-config resolution – the trim's "if" resolves to "needed" for every real consumer.
- Fix: name the mechanism: dev mode locates `tauriel_components` assets via the project's `package_config.json` (no `Isolate.resolvePackageUri`, AOT-irrelevant since dev-only); keep the trim language for anything beyond that.

**M16 – `data-permanent` preservation asserted but unowned (not a native htmx 4 capability)**
- Severity: MEDIUM · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: US04, FR3 AC, FR11 `tauriel.js` AC
- Fix: add to FR11's `tauriel.js` AC: implements `data-permanent` element preservation through morphs (via the htmx 4 morph hook); verify the hook exists alongside FR13-adjacent work. Keeps US04/FR3 honest.

**M17 – "Timeboxed" spikes carry no expiry outcomes**
- Severity: MEDIUM · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: FR13, FR14
- Fix (no durations – project rule forbids time estimates): state the default on inconclusive expiry: FR13 → FR9 formally downgrades to restart-only; FR14 → iOS deferred from the roadmap until the spike is re-run. The box itself is set at planning time.

**M18 – VM-service fast path has three different normative strengths in one document**
- Severity: MEDIUM · Confidence: 95 · Class: code-defect · Routing: Fix
- Location: FR9 AC bullet 3 vs FR9 Priority note vs Success Metrics bullet 4
- Fix: annotate the AC checkbox explicitly: "[Should/P1 – gated on FR13; restart fallback is the Must path]". The launch metric's "reload **or** automatic restart" wording is then consistent.

### LOW

**M19 – "~5MB app" lives only in the summary; NFR ceiling is 15MB (3x)**
- Severity: LOW · Confidence: 85 · Class: code-defect · Routing: Fix
- Fix: qualify the Vision line ("~5MB-class apps; v0.1 NFR ceiling 15 MB") and add the aspiration as a note under the NFR table.

**M20 – Concurrency NFR promises what a single isolate cannot give**
- Severity: LOW · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: NFR Reliability "no serialization of requests"
- Fix: reword: "async interleaving on the server isolate's event loop; CPU-bound synchronous handler work blocks all requests and SSE delivery – the app's responsibility".

**M21 – CSRF invariant anchored to POST; htmx 4 issues PUT/DELETE/PATCH**
- Severity: LOW · Confidence: 85 · Class: code-defect · Routing: Fix
- Location: US11, FR7, NFR Security
- Fix: restate as "all non-GET/HEAD/OPTIONS (mutating) requests" everywhere the POST-only phrasing appears (verify `trellis_shelf` already does this).

**M22 – Scaffolded projects cannot resolve `tauriel_*` deps before first publish**
- Severity: LOW · Confidence: 80 · Class: code-defect · Routing: Fix
- Location: FR8 AC, Flow 1
- Fix: one line in FR8: in pre-publish/CI contexts, `tauriel create` (flag or auto-detect) emits `pubspec_overrides.yaml` pointing at local package paths.

**M23 – In-memory state loss on restart fallback unstated**
- Severity: LOW · Confidence: 85 · Class: code-defect · Routing: Fix
- Fix: add an edge-case row: "Dart restart fallback during dev → in-memory app state resets (by design); template/CSS reload preserves state".

**M26 – Capabilities-at-a-Glance not in priority order (FR12 Should before FR13 Must)**
- Severity: LOW · Confidence: 90 · Class: code-defect · Routing: Fix
- Fix: resolved by M2's promotion of FR12 to Must; after applying M2, verify the glance order is Must (FR1–FR13) then Should (FR14) and matches all updated tags.

**M27 – US09 (Should) is delivered entirely by Must FRs**
- Severity: LOW · Confidence: 75 · Class: code-defect · Routing: Fix
- Fix: reword US09 to the actual P1 remainder: the full validated `AppConfig` surface and its documentation (basic title/size/port wiring is already Must via FR1/FR6).

**M28 – FR14 builds for arm64-ios but accepts on "device/simulator"**
- Severity: LOW · Confidence: 75 · Class: code-defect · Routing: Fix
- Fix: pin the AC to device (arm64-ios); simulator optional and requires its own runtime build target.

**M24 – `docs/PRODUCT-BACKLOG.md` REQ-001 stale vs the new PRD**
- Severity: LOW · Confidence: 90 · Class: code-defect · Routing: Note
- Rationale: scope relation pre-existing/secondary (separate artifact, not the reviewed document). Known follow-up: REQ-001 still says "HTMX, Shoelace" and "US01–US12"; should read HTMX 4/Trellis and US01–US16. `docs/PRODUCT.md` capability table has the same staleness.

**M25 – Same-port rebind race on restart fallback**
- Severity: LOW · Confidence: 35 · Class: code-defect · Routing: Note
- Rationale: below Fix confidence bar; plausible but speculative. If real, the fix is retry-with-backoff on rebind in FR9. Leave to implementation.

## Critic Coverage

Critic ran as a dedicated sub-agent (`review-critic`) with full calibration. Attacked: priority-label cross-references (FR1↔US14, FR8↔FR12, FR9 fast path, FR14↔launch metrics); restart/reload unhappy paths (restart actor, CSRF lifecycle, reconnect ownership, port rebind, state loss); PRD↔ADR contradictions (template bundling vs ADR-003, closure rejection vs ADR-001); unverified upstream capabilities stated as fact (trellis_shelf header-only, htmx 4 `data-permanent`, Trellis publish status); Gatekeeper vs out-of-scope notarization; undefined terms in testable positions (request-id de-dup, "timeboxed", "plain filesystem path"); namespace precedence; NFR claims vs single-isolate reality. Settled reboot decisions were attacked only at their expression, not relitigated.

## Verified Clean

IDs/names/priority tags in the glance match canonical headings exactly (FR1–FR14); technical claims consistent with ADR-001..004 and the reboot research; settled decisions correctly reflected; component-library pin correctly kept open; all cited paths exist; problem↔solution traceability holds in both directions; proportionality appropriate for a pre-MVP solo framework.

## Readiness Assessment

**Needs Minor Updates** – 0 CRITICAL, 3 HIGH, 15 MEDIUM, 10 LOW (merged). Every finding is a bounded text edit (a sentence to a short block); none change the document's structure, scope decisions, or the settled reboot decisions.

## Recommended Next Action

Run `andthen:remediate-findings` on this report against `docs/specs/tauriel-v0.1/prd.md` (defect cluster – mechanical doc edits; `--fix` flow). The two Note findings (M24 stale PRODUCT.md/PRODUCT-BACKLOG.md cross-references; M25 port-rebind race) are surfaced for the user.

## Remediation Status

- **M4 restart actor / production crash** – RESOLVED – FR1 AC (production isolate death terminates process), edge rows split dev/prod, FR13 AC validates the restart actor + FR9 contract
- **M5 Gatekeeper vs notarization** – RESOLVED – FR10 ad-hoc-signing default + right-click-Open contract; Flow 2 and edge row updated
- **M6 CSRF token lifecycle across restart** – RESOLVED – FR9 AC: key stable per run session, passed through restart bootstrap (actor-neutral after quick-review F4); Data Requirements updated
- **M1 launch criteria vs FR14** – RESOLVED – launch bullet now "FR13 concluded; FR14 concluded or explicitly deferred with recorded roadmap decision"
- **M2 launch-required items at Should** – RESOLVED – FR12 promoted to Must/P0 (priority line, glance, MoSCoW); publish + README quick-start added to Must
- **M3 FR1 AC app.use()** – RESOLVED – removed from FR1 AC; US14 sole home
- **M7 template bundling vs resolver chain** – RESOLVED – FR10 wholesale `templates/` copy as named exception; FR5 claim scoped to assets (quick-review F2)
- **M8 routing precedence** – RESOLVED – FR5: registered routes win, static fallback; `/` is a page in default template
- **M9 reconnect recovery owner** – RESOLVED – FR3 AC: client re-fetch+morph on reconnect via tauriel.js
- **M10 request-id de-dup undefined** – RESOLVED – FR3 AC defines Turbo 8 initiator-suppression semantics; tauriel.js wiring in FR11
- **M11 Trellis publish precondition** – RESOLVED – Success Metrics precondition + Dependencies rows + MoSCoW Must note
- **M12 component-pin closure** – RESOLVED – decision point + fallback ordering in FR11 and Decisions Log; Must ACs made fallback-conditional (quick-review F3)
- **M13 trellis_shelf header-only verification** – RESOLVED – FR7 AC: verify before implementation; contingency = patch upstream
- **M14 unsendable-setup AC** – RESOLVED – FR1 AC reworded to enforceable unsendability contract
- **M15 dev framework-asset mechanism** – RESOLVED – FR5 AC names package_config.json lookup; ADR-003 scope trim annotated consumer-confirmed (quick-review F6)
- **M16 data-permanent ownership** – RESOLVED – FR11 tauriel.js AC owns it + failure default added (quick-review F7)
- **M17 spike expiry outcomes** – RESOLVED – FR13 expiry → restart-only; FR14 expiry → iOS deferred (no durations, per project rule)
- **M18 fast-path normative strength** – RESOLVED – FR9 AC checkbox annotated [Should/P1 – gated on FR13]
- **M19 5MB vs 15MB** – RESOLVED – Vision qualified; binary-size note under NFR table
- **M20 concurrency NFR** – RESOLVED – reworded to async-interleaving + blocking-handler responsibility
- **M21 CSRF POST-only anchor** – RESOLVED – mutating (non-GET/HEAD/OPTIONS) wording in US11/FR7/NFR/glance/In-Scope; ADR-004 rule 1 amended to match (quick-review F1/F5)
- **M22 pre-publish dependency resolution** – RESOLVED – FR8 AC: pubspec_overrides.yaml in pre-publish/CI mode
- **M23 state loss on restart** – RESOLVED – edge row added (reset by design; template/CSS reload preserves state)
- **M26 glance priority order** – RESOLVED – dissolved by FR12 promotion; glance verified Must (FR1–FR13) then Should (FR14)
- **M27 US09 priority** – RESOLVED – reworded to the P1 remainder (full validated AppConfig surface)
- **M28 FR14 device vs simulator** – RESOLVED – AC pinned to device; simulator optional with own runtime target
- **M24 stale PRODUCT.md / PRODUCT-BACKLOG.md** – SURFACED – Routing: Note (pre-existing, secondary artifacts); follow-up for the user: REQ-001 wording/story range + PRODUCT.md capability table
- **M25 port rebind race** – SURFACED – Routing: Note (confidence 35, speculative); revisit during FR9 implementation

Post-remediation quick-review (fresh-context Critic): 8 findings (4 MEDIUM consistency regressions from one-sided edits, 4 LOW alignment items) – all applied in the same pass: In-Scope CSRF wording (F1), FR5 named exception (F2), component-pin fallback conditionality in Must ACs (F3), actor-neutral CSRF-key AC + FR13 contract line (F4), ADR-004 rule 1 amendment (F5), ADR-003 scope-trim annotation (F6), data-permanent failure default (F7), npm-tooling carve-out annotation (F8). Verification: 0 em dashes, 0 POST-anchored CSRF remnants, glance↔canonical priority tags consistent (13 Must + 1 Should).
