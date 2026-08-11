# Network impairment testing

- Priority: P1
- Status: Normal/reconnect security harness complete; impairment run external
- Suggested owner: Networking/QA

## Goal

Characterize and harden match behavior under latency, jitter, loss, duplication, temporary disconnect, and host failure.

## Scope

- Build a repeatable local impairment matrix around the two-process ENet harness.
- Exercise move sequencing, clocks, duplicate/stale actions, reconnect grace, notice text, leave, and host disconnect.
- Confirm impairment never causes hidden-state leakage or client authority.

## Acceptance criteria

- Expected outcomes are defined for each impairment profile before testing.
- No accepted move is applied twice or out of sequence.
- Disconnect/reconnect UI distinguishes transport failure from legal action rejection.
- Host failure ends or recovers the match according to the documented policy.
- Logs are sufficient to reproduce any divergence without containing hidden opponent state on the guest.

## Handoff evidence

Commit the impairment harness/configuration and add the scenario matrix and results to `docs/PLAYTEST_REPORT.md`.

## Implemented evidence — August 11, 2026

The readiness-driven three-process harness chooses a dynamic port, verifies disconnect/same-token reconnect, rejects malformed/oversized/invalid-shape/duplicate packets generically, and rechecks hidden-pawn omission and a legal reply. It does not inject loss, latency, jitter, duplication, or partitions. Execute the reversible isolated profiles in Gate E of `docs/RELEASE_READINESS.md`.
