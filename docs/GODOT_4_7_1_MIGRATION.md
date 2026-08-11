# Godot 4.7.1 migration

Date: August 11, 2026
Previous verified engine: Godot 4.6.2
Current engine: Godot 4.7.1 stable .NET, official build `a13da4feb`

## Repository changes

- Updated the project feature declaration from Godot 4.3 to Godot 4.7.
- Added `scripts/godot_env.sh` as the shared launcher contract. Every checked-in run/test script now requires a 4.7.1 executable and supports an explicit `GODOT_BIN` override.
- Opened the project with the 4.7.1 editor in headless mode to complete a clean import, script scan, and global-class registration.
- Retained the generated `.gd.uid` sidecars for newly imported scripts so their Godot resource identities remain stable.
- Updated Steam and export follow-up work to require Godot 4.7.1-matched GDExtensions and export templates.

## Compatibility review

The official [4.6-to-4.7 migration guide](https://docs.godotengine.org/en/4.7/tutorials/migrating/upgrading_to_godot_4.7.html) was reviewed against this project. Godot 4.7.1 is the recommended 4.7 maintenance release and contains 78 fixes over 4.7.0 according to the [official release announcement](https://godotengine.org/article/maintenance-release-godot-4-7-1/).

- Input handling checks event classes and actions, not legacy integer device IDs, so the 4.7 input-device-ID change does not require a code migration.
- The project does not route an `AudioStreamPlayer` through an Area audio-bus override, so the changed `area_mask` default does not alter audio behavior.
- All scripts parse and compile under 4.7.1, including typed overrides that are stricter in 4.7.
- The project explicitly retains `display/window/stretch/mode="disabled"`. The new-project default changed in 4.7, but changing this existing setting would break the viewport-aware board and HUD layout contract.
- Real-scene visual captures are inspected after migration because 4.7 changed font-rendering defaults for new font resources.

## Verification

The migration is accepted only when the following pass on Godot 4.7.1:

```bash
./scripts/test.sh
./scripts/test_drag.sh
./scripts/test_playtest.sh
./scripts/test_keyboard_navigation.sh
./scripts/test_responsive_hud.sh
./scripts/test_session_teardown.sh
./scripts/test_network.sh
```

Also required: a headless main-scene smoke test, shell syntax validation, a clean editor import, and manual inspection of a real rendered fog/gameplay capture. Results are recorded in `docs/PLAYTEST_REPORT.md`.

### Result

All required checks passed on the official 4.7.1 .NET build `a13da4feb`:

- 2,667 core rules, fog-security, protocol, clock, lifecycle, and deterministic-walk assertions.
- Drag/drop interaction and 24-assertion gameplay/UI-flow harness.
- Keyboard/gamepad navigation, 53-assertion responsive HUD, and 42-assertion session teardown harnesses.
- A real two-process localhost ENet exchange, including proof that the client snapshot omitted a hidden enemy pawn.
- Clean headless main-scene smoke, shell syntax, diff whitespace, and editor-import checks.
- GL Compatibility rendering at 1280×800 on an Apple M3 Pro. Manual inspection found no fog, font, board-label, control, or HUD-layout regression.

The known macOS `get_system_ca_certificates` message appears only in headless runs; the GUI render and network processes do not emit it, and it does not affect pass markers. No new deprecation, parse, compile, or runtime warning was found.

## Remaining external boundary

Local, headless, and ENet verification cannot certify GodotSteam. Before Steam or packaged-export testing, install GodotSteam, Steam MultiplayerPeer, and export templates built for the exact Godot 4.7.1 ABI. Keep those scenarios open until exercised with the real extensions and two Steam accounts.
