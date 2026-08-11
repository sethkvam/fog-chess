# Fog Chess

A playable Godot 4 prototype of authoritative, per-player fog-of-war chess. The pure GDScript rules, visibility and match modules run without Steam or rendering; the game can be played in one process, across two local ENet instances, or through a GodotSteam `SteamMultiplayerPeer` build.

## Run

Use Godot 4.7.1. The launch and test scripts enforce this exact migration contract so an older editor cannot silently rewrite or validate the project. They automatically use the standard macOS app or the .NET app; set `GODOT_BIN` to the full path of a different 4.7.1 executable when needed.

```bash
./go.sh
./scripts/test.sh
./scripts/test_drag.sh
./scripts/test_playtest.sh
./scripts/test_keyboard_navigation.sh
./scripts/test_responsive_hud.sh
./scripts/test_session_teardown.sh
./scripts/test_network.sh
./scripts/run_local_pair.sh
```

`./go.sh` can be run from any directory and forwards extra arguments to Godot, for example `./go.sh --editor` or `./go.sh --headless --quit-after 5`.

Default launch is local hot-seat with the board filtered for the side to move. In a local pair, one window is white/host and the other is black/client; both use the same reliable action packets and per-player snapshots as Steam.

Controls: click a piece to show its destinations, then click a highlighted square—or drag and drop the piece directly. For keyboard or gamepad play, use the arrow keys / WASD / D-pad to move the cyan board cursor, `Enter` / `Space` / gamepad A to select or move, and `Escape` / gamepad B to clear the cursor. Right-drag to orbit, scroll to zoom, and press `F` to flip. Promotion presents a piece choice. The HUD contains draw, resign, rematch, reduced-motion, and a confirmed Main menu action.

Local hot-seat automatically conceals and flips the board between turns; pass the device, then reveal the next player's filtered view. Promotion blocks other board input, supports keyboard focus, and can be cancelled with `Escape`. The HUD reflows at compact, target, and wide window sizes, and returning to the menu explicitly closes the active ENet/Steam peer and lobby before restoring the preview board.

Hidden squares use layered procedural fog: a dense veil, irregular translucent billows, and feathered mist share world-space noise so the result reads as one slowly moving fog bank. Reduced motion freezes both shader drift and vertical movement. This is presentation only—hidden pieces remain absent from the player's filtered snapshot.

## Steam setup

1. Install GodotSteam and Steam MultiplayerPeer GDExtensions built for Godot 4.7.1 and matching 4.7.1 export templates.
2. Replace App ID `480` only after the private Steam application is available. Keep `480` for Spacewar-only development.
3. Run through Steam with the Steam client active. Use **Host Steam Game**, then **Invite Friend**. The second account accepts the overlay invitation.
4. Test lobby creation/join, both colors, move rejection, clocks, a temporary reconnect, host disconnect, rematch, and invitation launch via `+connect_lobby` before release.

The plugin is optional for local/headless work. If either Steam singleton or `SteamMultiplayerPeer` is absent, Steam buttons report setup guidance without breaking the project.

## Security model

The lobby owner is authoritative in this first peer-to-peer version. Guests never receive hidden state. The host process necessarily owns the complete board and could be modified by a malicious host; competitive anti-cheat requires replacing the peer adapter with a dedicated authority, which does not require changes to `ChessEngine`, `FogVisibility`, or `FilteredView`.

See [docs/GAMEPLAY_SPEC.md](docs/GAMEPLAY_SPEC.md) for architecture, models, message design, milestones, and the leak-prevention method.

See [docs/GODOT_4_7_1_MIGRATION.md](docs/GODOT_4_7_1_MIGRATION.md) for the engine migration decisions, compatibility review, and verification evidence.
