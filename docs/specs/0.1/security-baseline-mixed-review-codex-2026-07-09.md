# S06 Security Baseline – Code + Gap Review

Review mode used: mixed

Resolved chain: code,gap,quick-review

Intent Context: `docs/specs/0.1/s06-security-baseline.md` – OC01–OC04, S01–S05, TI01–TI06, Structural Criteria, ADR-004, and ADR-005.

Report location: tier 2 spec-directory match.

## Executive Summary

Tauriel now composes `trellis_shelf` CSRF and security headers around its single transport-blind Shelf handler. Cookie-mode delivery is verified in macOS WKWebView, every unsafe method is validated before owned handlers run, and baseline/guest mounts preserve exact slot precedence without double-applying security concerns.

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
| Token mode/delivery | decision note, durable Swift/Dart probe, registered-page render test | missing/reused cookie, DOM meta drift, WKWebView cookie loss | covered |
| Unsafe method class | canonical method adapter and Handler tests | uppercase/lowercase POST/PUT/PATCH/DELETE plus CONNECT | covered |
| Missing/invalid token | authoritative header adapter and error-mode tests | absent header, invalid token, malformed form body, secret leakage | covered |
| Mount composition | per-slot baseline/guest cascades and ownership matchers | catch-all guest collisions, guest fall-through, missing matcher, handler exceptions | covered |
| Security headers/errors | `trellisSecurityHeaders` plus error boundary | guest bypass, baseline shaping, production detail leakage, Shelf hijack | covered |
| Transport seam | direct Handler tests, host validation, source scan | remote/socket identity assumptions, wildcard bind, tokenized assets/events | covered |
| Browser compatibility | `tauriel.js` selector/header tests and Chrome runtime | stale camel-case meta selector, deprecated header | covered |

Guardrails Coverage: 15 checked, 0 findings.

## Findings

No accepted findings remain after bounded remediation and fresh re-review.

Remediated findings covered lowercase-method bypass, guest catch-all interception of owned slots, malformed missing-header bodies escaping as 500, stale ADR-005 status, non-failing probe failure paths, and ambiguous custom-slot ownership under guest mounts.

## Verification Evidence

- Exact TI01–TI06 commands: passed.
- Deprecated-header and transport-assumption scans: passed.
- `dart analyze`: clean.
- Core/components/FFI VM suites: 61/61 passed.
- Component Chrome runtime: 1/1 passed.
- macOS WKWebView probe: `COOKIE_OK` with a zero exit; failures exit nonzero.
- Fresh quick re-review after ownership remediation: CLEAR / PASS.

## Remediation Plan

None.
