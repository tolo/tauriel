# S05 Asset Resolver and Frontend Bundle – Code + Gap Review

Review mode used: mixed

Resolved chain: code,gap

Intent Context: `docs/specs/0.1/s05-asset-resolver-and-frontend-bundle.md` – OC01–OC04, S01–S05, TI01–TI07, Structural Criteria, Work Areas, and S06/S08/S11 deferrals.

Report location: tier 2 spec-directory match.

## Executive Summary

The runtime and build surfaces now share a traversal-safe resolver chain, reserve framework namespaces, and select source or bundle resources through the normal server-isolate bootstrap. The frontend bundle is local, versioned, license-documented, and hardened against upstream network fallbacks. The browser runtime has executable Chrome coverage for request headers, refresh suppression, SSE updates, reconnect, `outerMorph`, preservation, timing, and offline Web Awesome icon behavior.

## Verdict

| Dimension | Score | Threshold | Status |
|-----------|-------|-----------|--------|
| Functionality | 10/10 | >= 7 | PASS |
| Completeness | 10/10 | >= 9 | PASS |
| Wiring | 10/10 | >= 8 | PASS |

**Overall: PASS**

Code readiness: Ready – 0 CRITICAL, 0 HIGH, 0 MEDIUM, 0 LOW.

Overall mixed readiness: Ready / PASS.

CONVERGED

Auto-Remediation: CLEAR

## Coverage Matrix

| Surface | Evidence | Falsifier attempted | Result |
|---|---|---|---|
| OC01 runtime resolution | `asset_resolver.dart`, `app.dart`, isolate bootstrap integration test | traversal, symlink escape, missing root, namespace collision, runtime without explicit injection | covered |
| OC03 build enumeration | resolver enumeration test | duplicate paths, templates inclusion, separate copy manifest, resolution/enumeration drift | covered |
| OC02 offline bundle | vendor manifest, host/import scans, Chrome Web Awesome icon test | CDN font theme, remote default icon resolver, malformed htmax concatenation | covered |
| OC04 browser runtime | `tauriel.js`, VM contract test, Chrome behavior test | fragment-only refresh, unsupported swap style, inert morph hook, stale snapshots, reconnect, self-refresh | covered |
| Route precedence | ordered Shelf cascade tests | app files shadowing `/assets`, registered routes shadowed by static files, missing asset behavior | covered |
| UI and accessibility baseline | `tauriel.css`, light/dark browser screenshots | Web Awesome/native form color overrides, focus visibility, reduced motion | covered |
| Public contracts | core/components barrels and exact TI07 verification | missing resolver/data/asset exports, stale HTMX/Shoelace defaults | covered |
| Scope boundaries | changed paths and forbidden-token scans | server-side CSRF, JS-native bridge, template loader replacement, S11 packaging logic | covered |

Guardrails Coverage: 15 checked, 0 findings.

## Findings

No accepted findings remain after bounded remediation and fresh re-review.

Remediated findings included runtime resolver wiring, `/assets` namespace ownership, full-shell reconnect refresh, the HTMX 4 `outerMorph` hook channel, upstream htmax concatenation failure, Web Awesome external font/icon fallbacks, durable browser proof, and dark-mode native control contrast.

## Verification Evidence

- `dart analyze packages/tauriel_core packages/tauriel_components`: clean.
- `dart test packages/tauriel_core packages/tauriel_components`: 48/48 passed.
- `dart test packages/tauriel_components/test/browser_runtime_test.dart -p chrome`: 1/1 passed.
- Exact TI01–TI07 commands: passed.
- Standalone fresh-cache browser validation: 11/11, 0.20 ms DOM update, clean console, preserved focus/selection/scroll, successful reconnect.
- Light and dark screenshots visually inspected; final body, label, and input contrast matched theme tokens.
- Fresh quick re-review: PASS, no actionable findings.

## Remediation Plan

None.
