# Fog Chess gameplay and architecture

## Concise gameplay specification

Fog Chess is standard chess on an authoritative complete board. Each player sees every friendly piece and the union of the squares those pieces currently see. Enemy pieces exist in a player's snapshot only while standing on a visible square; there are no last-known markers. Hidden enemy geometry may still make an attempted king move illegal, in which case the player receives only `Move rejected`.

Vision is geometric rather than legal-move based. Pawns see the square ahead, the second square from their home rank only when the first is clear, and both capture diagonals. Knights and kings see their attack geometry. Sliding pieces see each ray through the first occupied square. Pins and check do not reduce vision.

The authoritative rules are orthodox chess plus the aligned dungeon floor. When underground counts are equal, the next descent costs the turn; the trailing player's matching descent is free. Counts may never differ by more than one. Underground pieces retain orthodox movement, captures, promotion, en passant, blockers, and king safety. They ascend only on the opponent's half. Empty ascent succeeds, friendly occupancy rejects, and enemy occupancy starts the alternating three-attempt timing deathmatch described in [DUNGEON_DESIGN.md](DUNGEON_DESIGN.md).

Orthodox check/checkmate/stalemate, castling through unattacked squares, repetition, and the fifty-move rule remain authoritative. A king may use the dungeon; the combined match layer evaluates check and legal replies across both floors. Because even a lone king can descend and win a deathmatch, orthodox bare-king and minor-piece inventories are not dead positions in this variant and retain winning material for timeout adjudication. Match actions also cover draw offers, resignation, exact fractional clock accumulation, reconnect grace, first-terminal clock/disconnect adjudication, and rematches.

During remote ENet or Steam play, a player waiting on the opponent may optionally open the client-only Duck Break shooting game. Its targets, score, timing, input, and lifecycle are local presentation state: the game closes as soon as the local chess turn begins and cannot affect authoritative rules, clocks, protocol, history, or outcomes. Hot-seat omits it because only the active player owns the shared screen.

A Steam lobby also admits authenticated, read-only spectators after the two durable player slots. A spectator receives two separately constructed `PlayerView` snapshots and displays White's and Black's fog perspectives side by side. Combining those two deliberately disclosed perspectives is allowed; receiving the authoritative surface or dungeon board is not. Spectators never participate in ready state, clocks, disconnect adjudication, actions, draws, resignation, or rematches.

## Project structure

```text
src/core/          ChessEngine, DungeonRules, DeathmatchRules, FogVisibility, FilteredView
src/minigame/      Pure client-only DuckBreakRules
src/match/         Authoritative MatchController
src/network/       shared protocol, transport session, Steam lobby adapter
src/presentation/  3D board, pieces, fog and camera
src/ui/            lobby, HUD, settings and promotion controls
tests/             headless seam tests
scripts/           local two-instance and test launchers
```

The deep modules and their interfaces are:

- `ChessEngine`: `new_game`, `from_fen`, `legal_moves`, `apply_move`, and `outcome`. State and moves are dictionaries/arrays with no Node dependencies.
- `FogVisibility`: `visible_squares(state, color)`. It returns only a square set.
- `FilteredView`: `for_player(match, color)` and `presentation_candidates(view, square)`. It is the disclosure seam.
- `DungeonRules`: `new_state`, `descend`, `move_piece`, `ascend`, `legal_moves`, and `projection`. It owns lower-floor geometry, entry balance, ascent, and safe dungeon projection.
- `DeathmatchRules`: `begin`, `tick`, `strike`, `cancel`, and `projection`. It owns authoritative timing, attempts, modifiers, and immutable clash resolution.
- `DuckBreakRules`: `new_state`, `tick`, `shoot`, and `summary`. It owns deterministic local target, scoring, ammunition, and reload behavior without importing chess or networking modules.
- `MatchController`: `configure`, `handle_action`, `tick(delta_ms: float)`, `view_for`, and `spectator_view`. It owns complete state, sequencing, fractional authoritative clocks with integer snapshots, lifecycle, and reconnect state. `spectator_view` composes two ordinary filtered views; it does not expose an observer state.
- `NetworkSession`: swaps ENet and Steam peer adapters under one set of reliable RPC messages.

## Data models

Squares are integers `0..63` (`a1=0`, `h8=63`). Pieces are compact codes such as `wK` and `bN`; empty squares are empty strings.

```gdscript
BoardState = {
  board: Array[String], turn: "w" | "b",
  castling: {wK, wQ, bK, bQ}, en_passant: int,
  halfmove: int, fullmove: int,
  position_history: Array[String], move_history: Array[Dictionary]
}

Move = {from: int, to: int, promotion: "Q" | "R" | "B" | "N"}

MatchState = {
  id, phase, players, board_state, dungeon_state, deathmatch_state,
  clocks, draw_offer, result, disconnect_deadlines, last_sequence
}

PlayerView = {
  match_id, phase, color, turn, visible_squares,
  pieces, dungeon, deathmatch, clocks, status, history, result
}

SpectatorView = {
  role: "spectator", match_id, phase, turn, result,
  perspectives: {w: PlayerView, b: PlayerView}
}
```

## GodotSteam integration

GodotSteam initializes Steamworks and creates a private ten-member lobby: one host, one opponent, and up to eight spectators. The host publishes `game=fog_chess` and protocol `version=3` before making the lobby joinable. The host is the lobby owner and creates `SteamMultiplayerPeer.create_host(0, [])`. An invitee validates that metadata, joins through the Steam overlay, the `game_lobby_join_requested` callback, or the launch command line, then connects with `create_client(Steam.getLobbyOwner(lobby_id), 0, [])`. The bounded hello requests `auto`, `player`, or `spectator`; `auto` claims the guest slot when available and otherwise spectates. Every role binds to the authenticated Steam identity derived by `SteamMultiplayerPeer`; action packets cannot claim a Steam identity. Local ENet deliberately remains two-player and uses a separate development-only reconnect token. Request IDs and cancellation tracking prevent late create/join callbacks from reviving an abandoned session. `SteamMultiplayerPeer` is loaded dynamically so the same project opens and runs without the extension. The production App ID and compatible GodotSteam 4.x/Steam MultiplayerPeer binaries are supplied at packaging time.

## Message design

All client actions use reliable ordered RPC packets:

```json
{"v":3,"match_id":"...","sequence":4,"action_id":"...","type":"move","payload":{"from":12,"to":28,"promotion":"Q"}}
```

Only the host accepts actions. Version 3 adds bounded Steam role negotiation to the existing `descend`, `dungeon_move`, `ascend`, and empty-payload `deathmatch_strike` protocol. Packets are limited to 4 KiB and validated against exact top-level and action-specific payload shapes before dispatch. Deathmatch accuracy is calculated from authority time; clients cannot submit scores. The host binds Steam peers to transport-authenticated identity (or a clearly development-only ENet token), rejects spectator actions, mismatched match IDs, duplicate/delayed sequences, wrong turns, and invalid phase transitions, then emits a separately filtered `PlayerView` to each player and a dual filtered `SpectatorView` to each spectator. Remote failures remain generic. No complete-state replication or generic scene synchronization is used.

## Hidden-information controls

- The disclosure seam constructs a new snapshot from the authoritative state; it never redacts a serialized full state.
- Hidden enemies are absent from the snapshot and thus have no render node, shadow, reflection, collision, animation, sound emitter, or metadata on that client.
- Candidate highlights are derived from the filtered snapshot and geometry, not authoritative legal moves. A hidden attack or blocker can therefore produce a generic server rejection without explaining why.
- Opponent history is detailed only when both origin and destination were observable. Otherwise it is `Opponent moved`.
- Dungeon projections contain every friendly lower-floor piece and only currently visible enemies. Opponent counts, origins, hidden pieces, authoritative lower boards, and deathmatch survivor instructions are never serialized.
- Network tests recursively scan snapshots for hidden square indices, hidden piece codes, FEN, internal history, and server-only fields.
- Hot-seat presentation holds the incoming filtered snapshot outside the rendered and accessible UI tree until explicit reveal; board orientation, live status, focus, history, and move audio derive only from the last revealed view.
- Duck Break receives one local Boolean availability decision rather than a chess snapshot. No target, seed, score, or timing field enters `PlayerView`, protocol messages, authoritative state, replay history, or match results.
- `SpectatorView.perspectives.w` and `.b` are freshly built through `view_for` and tested for equality with the corresponding player snapshots. Spectator transport state contains identities and peer IDs only; it never receives `board_state`, authoritative dungeon state, FEN, position history, or unfiltered events.

## Milestones

1. Pure chess state and move legality with headless tests.
2. Vision and filtered snapshots with leak tests.
3. Match lifecycle, clocks, replay protection and reconnection.
4. Functional 3D board, input, fog, camera and accessible HUD.
5. Shared ENet local-pair flow, then the GodotSteam peer adapter.
6. Packaging, three-account Steam player/spectator certification and presentation polish.

## Testing plan

`scripts/validate.sh` is the canonical local/CI entry point. It covers rules and fog disclosure, dual-projection spectator privacy, exact clocks, Duck Break's pure rules and waiting-only UI lifecycle, spectator side-by-side presentation, settings, input, responsive layout, teardown, bounded protocol/Steam lifecycle seams, main-scene smoke, and a readiness-driven three-process ENet reconnect/security exchange on a dynamic port. The macOS renderer-pinned golden suite is `scripts/capture_visual_baselines.sh --check`; deterministic state/performance soak is opt-in through `FOG_VALIDATE_EXTENDED=1`. Steam lobby/invite behavior still requires compatible packaged extensions, three Steam accounts, and a configured App ID. Those external gates are in `docs/RELEASE_READINESS.md`.
