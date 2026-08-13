# Fog Chess

A playable Godot 4 prototype of authoritative, per-player fog-of-war chess with a second dungeon floor. The pure GDScript rules, visibility and match modules run without Steam or rendering; the game can be played in one process, across two local ENet instances, or through a GodotSteam `SteamMultiplayerPeer` build where additional friends may watch both filtered perspectives side by side.

## Run

Use Godot 4.7.1. The launch and test scripts enforce this exact migration contract so an older editor cannot silently rewrite or validate the project. They automatically use the standard macOS app or the .NET app; set `GODOT_BIN` to the full path of a different 4.7.1 executable when needed.

```bash
./go.sh
./scripts/validate.sh
./scripts/run_local_pair.sh
```

`./go.sh` can be run from any directory and forwards extra arguments to Godot, for example `./go.sh --editor` or `./go.sh --headless --quit-after 5`.

`./scripts/validate.sh` is the canonical local and CI gate. It runs rules/fog security, drag/click, keyboard/gamepad mappings, gameplay/privacy, responsive HUD, teardown, settings, Steam lifecycle seams, a three-process ENet reconnect/security exchange, main-scene smoke, shell syntax, and whitespace checks. On macOS, run `./scripts/capture_visual_baselines.sh --check` as the renderer-pinned visual gate. `FOG_VALIDATE_EXTENDED=1 ./scripts/validate.sh` also runs the deterministic state/performance soak.

Default launch is local hot-seat. Every initial view, turn change, draw response, and rematch is held behind an explicit pass-device screen; the incoming board, status, history, focus targets, and accessibility live regions are not presented until the receiving player chooses **Reveal**. In a local pair, one window is white/host and the other is black/client; both use the same reliable action packets and per-player snapshots as Steam.

Controls: click a piece to show its destinations, then click a highlighted square—or drag and drop the piece directly. For keyboard or gamepad play, use the arrow keys / WASD / D-pad to move the cyan board cursor, `Enter` / `Space` / gamepad A to select or move, and `Escape` / gamepad B to clear the cursor. Right-drag to orbit, scroll to zoom, and press `F` to flip. Promotion presents a piece choice. **How to play** explains fog-safe highlights and generic rejections. Settings persist reduced motion, audio level/mute, graphics preference, and the independent handoff cue preference in `user://settings.cfg`.

Dungeon controls: select a surface piece and choose **Descend into the dungeon**. Equal underground counts make descent spend the turn; a player trailing by one may catch up for free. Toggle floors from the action strip. Lower-floor pieces keep normal chess movement and may **Ascend here** only on the opponent's half. Occupied ascent opens an alternating timing duel: each player has three strikes and a 15-second time bank; use `Space`, `Enter`, or the on-screen button. Piece modifiers affect the result, queen always defeats pawn, and better timing can overcome other mismatches.

Remote waiting players can choose **Play Duck Break** while the opponent thinks. Click ducks to shoot, or move the crosshair with arrows/WASD/D-pad and fire with Enter, Space, or gamepad A. The local-only game closes automatically when your chess turn begins and never affects the board, clocks, network state, or match score. It is not shown in hot-seat mode because the waiting player does not control the shared device.

Steam friends who join after both player slots are claimed become read-only spectators automatically. The advanced lobby-ID flow also has an explicit **Spectate** action. A spectator sees White's fog projection and Black's fog projection simultaneously, with independent floor toggles, clocks, orientation, and check state; the host never sends an authoritative observer board, and spectator peers cannot ready, move, resign, offer a draw, or rematch.

Local hot-seat automatically conceals and flips the board between turns; pass the device, then reveal the next player's filtered view. A persistent banner keeps draw-response intent visible after reveal, and the generic handoff tone can be disabled independently. Promotion blocks other board input, supports keyboard focus, and can be cancelled with `Escape`. The HUD reflows at compact, target, wide, 150%, and 200% UI-scale test cases; oversized rail/explanation content scrolls, and extreme-scale actions use a reachable horizontal strip. Returning to the menu explicitly closes the active ENet/Steam peer and lobby before restoring the preview board.

Hidden squares use layered procedural fog: a dense veil, irregular translucent billows, and feathered mist share world-space noise so the result reads as one slowly moving fog bank. Reduced motion freezes both shader drift and vertical movement. This is presentation only—hidden pieces remain absent from the player's filtered snapshot.

## Steam setup

1. Install GodotSteam and Steam MultiplayerPeer GDExtensions built for Godot 4.7.1 and matching 4.7.1 export templates.
2. Replace App ID `480` only after the private Steam application is available. Keep `480` for Spacewar-only development.
3. Run through Steam with the Steam client active. Use **Host Steam Game**, then **Invite Friend**. Once both player slots are claimed, later invitees spectate automatically. Raw lobby-ID **Join** and **Spectate** actions are intentionally under **Advanced / development connection**.
4. Test lobby creation/join, both colors, spectator invitation and reconnection, spectator action rejection, dual-view filtering, move rejection, clocks, player identity mismatch, host disconnect, rematch, and invitation launch via `+connect_lobby` before release.

Steam lobbies publish and validate `game=fog_chess` and protocol `version=3`. Reconnectable player and spectator roles derive identity from `SteamMultiplayerPeer`, not from action payloads; local ENet retains a separate development-only player reconnect token and does not enable spectators. Pending create/join failures and stale callbacks return to a recoverable menu state. The plugin is optional for local/headless work. If either Steam singleton or `SteamMultiplayerPeer` is absent, Steam buttons report setup guidance without breaking the project.

## Security model

The lobby owner is authoritative in this first peer-to-peer version. Players receive only their own filtered state. Spectators intentionally receive both player-filtered projections, never a complete observer state; each half of the side-by-side display is built through the same `FilteredView` boundary used for that player. Inbound action packets are bounded to 4 KiB, validated against action-specific shapes, sequenced, and answered with generic rejection text, while spectator action packets are rejected before match dispatch. The host process necessarily owns the complete board and could be modified by a malicious host; competitive anti-cheat requires replacing the peer adapter with a dedicated authority, which does not require changes to `ChessEngine`, `FogVisibility`, or `FilteredView`.

See [docs/GAMEPLAY_SPEC.md](docs/GAMEPLAY_SPEC.md) for architecture, models, message design, milestones, and the leak-prevention method.

See [docs/DUNGEON_DESIGN.md](docs/DUNGEON_DESIGN.md) for the dungeon turn economy, lower-floor movement and visibility contract, occupied-ascent deathmatch, and authoritative resolution rules.

See [docs/DUCK_BREAK_DESIGN.md](docs/DUCK_BREAK_DESIGN.md) for the waiting-only shooting game, controls, client-only state seam, and lifecycle guarantees.

See [docs/GODOT_4_7_1_MIGRATION.md](docs/GODOT_4_7_1_MIGRATION.md) for the engine migration decisions, compatibility review, and verification evidence.

See [docs/RELEASE_READINESS.md](docs/RELEASE_READINESS.md) for the exact three-account Steam player/spectator, controller, VoiceOver, UI-scale, packaged export/signing, impairment, and long-soak certification gates. A local unsigned macOS packaging check is available through `./scripts/export_local.sh` when matching 4.7.1 export templates are installed.
