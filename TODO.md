# Fog Chess delegation backlog

This file indexes the remaining work identified by the August 2026 implementation and comprehensive playtest. Each linked ticket is intentionally bounded so it can be delegated independently.

## Delegation rules

- Preserve the authoritative-host and per-player filtered-state security boundary.
- Never claim Steam, hardware, accessibility, export, or performance certification without recording the real environment and evidence.
- Keep new validation deterministic where possible and add the exact reproduction/verification commands to the ticket before closing it.
- Update both this index and the delegated ticket when work is completed or materially rescoped.

## Readiness tickets

| Priority | Status | Ticket | Remaining outcome |
| --- | --- | --- | --- |
| P0 | Player/spectator implementation complete; external certification required | [Steam identity and three-account certification](TODOS/01-steam-identity-and-two-account-certification.md) | Certify packaged lobby, invite, authenticated player/spectator reconnect, role mismatch, and callback behavior with three real accounts. |
| P0 | External hardware gate | [Physical gamepad validation](TODOS/02-physical-gamepad-validation.md) | Verify the automated mappings and focus flow on a real controller. |
| P0 | External accessibility gate | [Screen-reader accessibility validation](TODOS/03-screen-reader-accessibility-validation.md) | Verify spoken filtered-state, dialog, and focus behavior with macOS VoiceOver. |
| P1 | Implemented; manual cue acceptance remains | [Persistent draw offer and handoff cues](TODOS/04-draw-offer-and-handoff-cues.md) | Confirm the generic cue on real audio hardware and compact draw-response comfort. |
| P1 | Implemented on pinned macOS renderer | [Golden-image visual regression](TODOS/05-golden-image-visual-regression.md) | Qualify variance on the selected macOS CI runner before making it a required remote check. |
| P1 | 150%/200% automated; external matrix remains | [Higher UI-scale validation](TODOS/06-higher-ui-scale-validation.md) | Certify real 100/125/150/200% OS configurations. |
| P1 | Tooling ready; blocked on templates/signing | [Packaged export certification](TODOS/07-packaged-export-certification.md) | Install matching templates, build, sign/notarize, and smoke-test the artifact. |
| P1 | Normal/reconnect path automated | [Network impairment testing](TODOS/08-network-impairment-testing.md) | Execute the isolated loss, delay, jitter, partition, and host-failure matrix. |
| P1 | Deterministic state soak passed | [Long-session performance soak](TODOS/09-long-session-performance-soak.md) | Execute 60-minute rendered hot-seat and two-process runs on minimum hardware. |
| P2 | Intentionally deferred | [Publish the Figma audit board](TODOS/10-publish-figma-audit-board.md) | Publish only after the external P0 and release gates above pass. |

## Completed foundation

The rules/fog suite, explicit hot-seat privacy boundary, exact clocks/edge rules, authenticated Steam identity seam, filtered snapshots, input mappings, first-match/lobby UX, persisted settings, responsive/150%/200% HUD, teardown lifecycle, dynamic-port ENet reconnect/security harness, canonical CI, reviewed visual baselines, and deterministic state soak are implemented. See [`docs/PLAYTEST_REPORT.md`](docs/PLAYTEST_REPORT.md) and [`docs/RELEASE_READINESS.md`](docs/RELEASE_READINESS.md) before delegating overlapping work.
