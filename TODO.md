# Fog Chess delegation backlog

This file indexes the remaining work identified by the August 2026 implementation and comprehensive playtest. Each linked ticket is intentionally bounded so it can be delegated independently.

## Delegation rules

- Preserve the authoritative-host and per-player filtered-state security boundary.
- Never claim Steam, hardware, accessibility, export, or performance certification without recording the real environment and evidence.
- Keep new validation deterministic where possible and add the exact reproduction/verification commands to the ticket before closing it.
- Update both this index and the delegated ticket when work is completed or materially rescoped.

## Open tickets

| Priority | Ticket | Outcome |
| --- | --- | --- |
| P0 | [Steam identity and two-account certification](TODOS/01-steam-identity-and-two-account-certification.md) | Production Steam lobby, invite, reconnect, and disconnect behavior is certified without weakening filtered-state security. |
| P0 | [Physical gamepad validation](TODOS/02-physical-gamepad-validation.md) | Board and HUD flows are verified on real controller hardware. |
| P0 | [Screen-reader accessibility validation](TODOS/03-screen-reader-accessibility-validation.md) | Spoken board, status, dialog, and focus behavior is verified with a macOS screen reader. |
| P1 | [Persistent draw offer and handoff cues](TODOS/04-draw-offer-and-handoff-cues.md) | Shared-device and draw-response intent remains obvious throughout the turn. |
| P1 | [Golden-image visual regression](TODOS/05-golden-image-visual-regression.md) | Orientation, fog, modal, and breakpoint regressions are caught automatically. |
| P1 | [Higher UI-scale validation](TODOS/06-higher-ui-scale-validation.md) | Controls and critical information remain usable above the default UI scale. |
| P1 | [Packaged export certification](TODOS/07-packaged-export-certification.md) | Signed development exports reproduce editor/headless behavior. |
| P1 | [Network impairment testing](TODOS/08-network-impairment-testing.md) | Loss, delay, jitter, reconnect, and host-disconnect behavior is characterized and safe. |
| P1 | [Long-session performance soak](TODOS/09-long-session-performance-soak.md) | Resource, frame-time, and state stability is demonstrated over extended play. |
| P2 | [Publish the Figma audit board](TODOS/10-publish-figma-audit-board.md) | The prepared verified screenshots and audit structure are published to an actual Figma file. |

## Completed foundation

The rules/fog suite, filtered snapshots, drag and keyboard/gamepad mappings, responsive HUD, teardown lifecycle, local ENet pair, and manual multi-viewport visual pass are already implemented. See [`docs/PLAYTEST_REPORT.md`](docs/PLAYTEST_REPORT.md) before delegating overlapping work.
