# Reconciliation Ledger

> Durable, greppable record of deliberate spec-vs-code drift. Entries are written by implementation and remediation skills and transitioned by review / remediation. See `reconciliation-ledger.md` for the schema, stable-ID derivation, status lifecycle, and match/recurrence/escalation rules.

## Entries

### docs/specs/0.1/s12-ios-feasibility-spike.md:spec-stale:checked-proof-surfaces-cannot-faithfully-represent-the-recorded-defer-outcome
- Status: RECONCILE REQUIRED
- Class: spec-stale
- Stale targets: docs/specs/0.1/s12-ios-feasibility-spike.md#acceptance-scenarios, docs/specs/0.1/s12-ios-feasibility-spike.md#implementation-plan
- Source run: andthen-quick-review S12 proof-model review
- Recurrence: 2
- Falsifier: –
- Override reason: –
- Created: 2026-07-09
- Updated: 2026-07-09
- Notes: S02/TI03 lack an explicit blocker-backed completion branch, while success-only S05 and the defer branch are mutually exclusive but both become checked by exec-spec.
