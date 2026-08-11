# Fog Chess playtest evidence

Fresh captures from the August 10, 2026 comprehensive playtest. The main flow is 1280×800; the final two images exercise the compact and wide breakpoints:

- `01-menu.png`: default launch and game-mode entry points.
- `02-selected-move.png`: selected white pawn with filtered candidate destinations.
- `03-hotseat-handoff.png`: opaque pass-device screen before revealing the next fog view.
- `04-promotion.png`: blocking, keyboard-focused promotion choice.
- `05-black-view.png`: automatically flipped Black view after the concealed handoff.
- `06-keyboard-focus.png`: visible cyan board cursor on a valid keyboard/gamepad destination.
- `07-leave-confirmation.png`: confirmed Main menu / Leave Match decision.
- `08-compact-960x600.png`: compact active-game HUD with every file and action unobscured.
- `09-wide-1600x900.png`: wide active-game HUD with the board framed beside the status rail.

The captures are generated from the real Godot scenes, not mockups. Functional coverage is in `tests/test_runner.gd`, `tests/drag_harness.gd`, `tests/playtest_harness.gd`, `tests/keyboard_navigation_harness.gd`, `tests/responsive_hud_harness.gd`, `tests/session_teardown_runner.gd`, and `tests/network_harness.gd`.
