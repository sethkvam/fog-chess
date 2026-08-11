# Fog Chess gameplay and architecture

## Concise gameplay specification

Fog Chess is standard chess on an authoritative complete board. Each player sees every friendly piece and the union of the squares those pieces currently see. Enemy pieces exist in a player's snapshot only while standing on a visible square; there are no last-known markers. Hidden enemy geometry may still make an attempted king move illegal, in which case the player receives only `Move rejected`.

Vision is geometric rather than legal-move based. Pawns see the square ahead, the second square from their home rank only when the first is clear, and both capture diagonals. Knights and kings see their attack geometry. Sliding pieces see each ray through the first occupied square. Pins and check do not reduce vision.

The authoritative rules are orthodox chess: check/checkmate/stalemate, castling through unattacked squares, en passant, chosen promotion, repetition, fifty-move and insufficient-material draws. Repetition identity retains an en-passant target only when a fully legal capture exists, including king-safety checks for pinned pawns. Match actions also cover draw offers, resignation, exact fractional clock accumulation, reconnect grace, first-terminal clock/disconnect adjudication, timeout draws when the opponent lacks practical mating material, and rematches.

## Project structure

```text
src/core/          ChessEngine, FogVisibility, FilteredView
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
- `MatchController`: `configure`, `handle_action`, `tick(delta_ms: float)`, and `view_for`. It owns complete state, sequencing, fractional authoritative clocks with integer snapshots, lifecycle, and reconnect state.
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
  id, phase, players, board_state, clocks, draw_offer,
  result, disconnect_deadlines, last_sequence
}

PlayerView = {
  match_id, phase, color, turn, visible_squares,
  pieces, clocks, status, history, result
}
```

## GodotSteam integration

GodotSteam initializes Steamworks and creates a private lobby with two slots. The host publishes `game=fog_chess` and protocol `version=1` before making the lobby joinable. The host is the lobby owner and creates `SteamMultiplayerPeer.create_host(0, [])`. An invitee validates that metadata, joins through the Steam overlay, the `game_lobby_join_requested` callback, or the launch command line, then connects with `create_client(Steam.getLobbyOwner(lobby_id), 0, [])`. Guest slots bind to the authenticated Steam identity derived by `SteamMultiplayerPeer`; action packets cannot claim a Steam identity. Local ENet deliberately uses a separate development-only reconnect token. Request IDs and cancellation tracking prevent late create/join callbacks from reviving an abandoned session. `SteamMultiplayerPeer` is loaded dynamically so the same project opens and runs without the extension. The production App ID and compatible GodotSteam 4.x/Steam MultiplayerPeer binaries are supplied at packaging time.

## Message design

All client actions use reliable ordered RPC packets:

```json
{"v":1,"match_id":"...","sequence":4,"action_id":"...","type":"move","payload":{"from":12,"to":28,"promotion":"Q"}}
```

Only the host accepts actions. Packets are limited to 4 KiB and validated against exact top-level and action-specific payload shapes before dispatch. The host binds Steam peers to transport-authenticated identity (or a clearly development-only ENet token), rejects mismatched match IDs, duplicate/delayed sequences, wrong turns, and invalid phase transitions, then emits a separately filtered `PlayerView` to each peer. Remote failures remain generic. No complete-state replication or generic scene synchronization is used.

## Hidden-information controls

- The disclosure seam constructs a new snapshot from the authoritative state; it never redacts a serialized full state.
- Hidden enemies are absent from the snapshot and thus have no render node, shadow, reflection, collision, animation, sound emitter, or metadata on that client.
- Candidate highlights are derived from the filtered snapshot and geometry, not authoritative legal moves. A hidden attack or blocker can therefore produce a generic server rejection without explaining why.
- Opponent history is detailed only when both origin and destination were observable. Otherwise it is `Opponent moved`.
- Network tests recursively scan snapshots for hidden square indices, hidden piece codes, FEN, internal history, and server-only fields.
- Hot-seat presentation holds the incoming filtered snapshot outside the rendered and accessible UI tree until explicit reveal; board orientation, live status, focus, history, and move audio derive only from the last revealed view.

## Milestones

1. Pure chess state and move legality with headless tests.
2. Vision and filtered snapshots with leak tests.
3. Match lifecycle, clocks, replay protection and reconnection.
4. Functional 3D board, input, fog, camera and accessible HUD.
5. Shared ENet local-pair flow, then the GodotSteam peer adapter.
6. Packaging, two-account Steam certification and presentation polish.

## Testing plan

`scripts/validate.sh` is the canonical local/CI entry point. It covers rules and fog disclosure, exact clocks, presentation privacy, settings, input, responsive layout, teardown, bounded protocol/Steam lifecycle seams, main-scene smoke, and a readiness-driven three-process ENet reconnect/security exchange on a dynamic port. The macOS renderer-pinned golden suite is `scripts/capture_visual_baselines.sh --check`; deterministic state/performance soak is opt-in through `FOG_VALIDATE_EXTENDED=1`. Steam lobby/invite behavior still requires compatible packaged extensions, two Steam accounts, and a configured App ID. Those external gates are in `docs/RELEASE_READINESS.md`.
