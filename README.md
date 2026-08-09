# Fog Chess

A playable Godot 4 prototype of authoritative, per-player fog-of-war chess. The pure GDScript rules, visibility and match modules run without Steam or rendering; the game can be played in one process, across two local ENet instances, or through a GodotSteam `SteamMultiplayerPeer` build.

## Run

Use Godot 4.3 or newer (the project is verified with 4.6.2):

```bash
/Applications/Godot_mono.app/Contents/MacOS/Godot --path .
./scripts/test.sh
./scripts/test_drag.sh
./scripts/test_network.sh
./scripts/run_local_pair.sh
```

Default launch is local hot-seat with the board filtered for the side to move. In a local pair, one window is white/host and the other is black/client; both use the same reliable action packets and per-player snapshots as Steam.

Controls: click a piece to show its destinations, then click a highlighted square—or drag and drop the piece directly. Right-drag to orbit, scroll to zoom, and press `F` to flip. Promotion presents a piece choice. The HUD contains draw, resign, rematch and reduced-motion controls.

## Steam setup

1. Install a GodotSteam 4.x GDExtension and the matching Steam MultiplayerPeer GDExtension for the exact Godot minor version/export templates.
2. Replace App ID `480` only after the private Steam application is available. Keep `480` for Spacewar-only development.
3. Run through Steam with the Steam client active. Use **Host Steam Game**, then **Invite Friend**. The second account accepts the overlay invitation.
4. Test lobby creation/join, both colors, move rejection, clocks, a temporary reconnect, host disconnect, rematch, and invitation launch via `+connect_lobby` before release.

The plugin is optional for local/headless work. If either Steam singleton or `SteamMultiplayerPeer` is absent, Steam buttons report setup guidance without breaking the project.

## Security model

The lobby owner is authoritative in this first peer-to-peer version. Guests never receive hidden state. The host process necessarily owns the complete board and could be modified by a malicious host; competitive anti-cheat requires replacing the peer adapter with a dedicated authority, which does not require changes to `ChessEngine`, `FogVisibility`, or `FilteredView`.

See [docs/GAMEPLAY_SPEC.md](docs/GAMEPLAY_SPEC.md) for architecture, models, message design, milestones, and the leak-prevention method.
