# Physical gamepad validation

- Priority: P0
- Status: Open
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
