# Fog Chess audit and improvement board

This is the ready-to-import source outline for the Figma board requested after the August 10, 2026 playtest and August 11 fog pass. Use the verified captures from `docs/playtest/2026-08-10/` and `docs/playtest/2026-08-11/` at their native sizes. Do not redraw or approximate the game UI.

## Page 1 — Verified player flow

Frame order, left to right:

1. `01-menu.png` — Entry and mode selection.
2. `02-selected-move.png` — Pointer selection and valid destinations.
3. `03-hotseat-handoff.png` — Shared-device privacy boundary.
4. `05-black-view.png` — Black orientation and filtered opponent history.
5. `04-promotion.png` — Blocking promotion decision and visible focus.

Use a dark navy canvas matching the game background. Place a short numbered caption below each frame and connect the frames with a single restrained flow line. Mark the handoff as the privacy boundary.

## Page 2 — Implemented improvements

Create five compact callout cards using the verified source beside each outcome:

- Input parity: `06-keyboard-focus.png` — mouse drag/click plus keyboard and gamepad square navigation.
- Safe exit: `07-leave-confirmation.png` — confirmed Main Menu action and idempotent network/Steam teardown.
- Responsive HUD: `08-compact-960x600.png`, `02-selected-move.png`, and `09-wide-1600x900.png` — verified compact, target, and wide layouts.
- Accessibility: `06-keyboard-focus.png` and `04-promotion.png` — visible board cursor, deterministic focus, named controls, and a polite live square/status description.
- Fog presentation: `2026-08-11/01-procedural-fog-white.png` and `2026-08-11/03-procedural-fog-black.png` — coherent procedural mist without changing the filtered-state security boundary.

Each card should include one screenshot crop after final verification and one plain-language outcome. Avoid speculative metrics.

## Page 3 — Verification matrix

Columns: Area, Automated evidence, Manual evidence, Remaining gap.

Rows:

- Chess rules and special moves.
- Fog filtering and hidden-state leakage.
- Drag/click and keyboard/gamepad input.
- Hot-seat handoff and promotion.
- Leave/rejoin lifecycle.
- Responsive layout.
- Local ENet pair.
- Steam lobby/invite/reconnect.

The Steam row must remain visibly marked `Requires three-account player/spectator certification`; do not imply it passed.

Use these final evidence labels where space allows: `2,667 core assertions`, `24 integrated UI assertions`, `53 responsive assertions`, `42 teardown assertions`, `keyboard navigation pass`, and `two-process ENet pass`.

## Page 4 — Next release gate

Show a short decision sequence:

1. Install matching GodotSteam and Steam MultiplayerPeer extensions.
2. Run three-account host/opponent/spectator invite, join, role, and reconnect scenarios.
3. Verify identity-bound player/spectator reconnect, dual-view disclosure, action rejection, and host-disconnect results.
4. Package exports and repeat the smoke suite.

Use a neutral `Not yet certified` label rather than warning-red unless an actual failure is recorded.
