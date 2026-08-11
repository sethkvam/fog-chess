# Physical gamepad validation

- Priority: P0
- Status: Automated mapping coverage complete; physical hardware required
- Suggested owner: Input/QA

## Goal

Verify the implemented D-pad, A, and B mappings on real controller hardware across the complete player flow.

## Scope

- Test at least one common macOS-compatible controller and record its model/connection mode.
- Exercise menu focus, board entry, player-relative navigation, selection, legal move, cancel, promotion, settings, handoff, leave confirmation, and return to menu.
- Check focus transfer when alternating between pointer, keyboard, and controller.

## Acceptance criteria

- No flow requires a mouse or keyboard after the game launches.
- D-pad movement matches the displayed White/Black orientation.
- A activates exactly once; B cancels the topmost eligible board/UI state.
- Focus is always visible and cannot become trapped behind a modal.
- `./scripts/test_keyboard_navigation.sh` and `./scripts/test_playtest.sh` remain green.

## Handoff evidence

Add a short device/scenario matrix and any controller-specific limitations to `docs/PLAYTEST_REPORT.md`.

## Implemented evidence — August 11, 2026

The canonical validation gate exercises the keyboard/gamepad action map, player-relative cursor movement, activation, cancellation, focus guard, and pointer coexistence. This does not certify macOS controller delivery, firmware mappings, or a mouse-free end-to-end run; use Gate B in `docs/RELEASE_READINESS.md`.
