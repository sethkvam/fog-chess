# Descend into the dungeon

## Player experience

The dungeon is a second 8-by-8 floor beneath the chessboard. It begins closed. A player may select one of their surface pieces and choose **Descend into the dungeon**. When both players have the same number of pieces below, the next descent consumes the actor's turn. That leaves the opponent trailing by one, so their matching descent is free and does not consume their turn. A player who already leads by one may not descend again. This paid/free cycle repeats without a per-game entry limit, and the two underground piece counts always remain within one.

While a player is viewing the dungeon, the surface board remains visible only as a faint, non-interactive outline above it. Underground pieces use their normal chess movement, including blockers, captures, pawn direction and special movement, promotion, and king safety on the floor containing the king. A piece tunnels straight up from its current square and may not ascend on its owner's half of the board. An empty eligible square permits a normal ascent. A friendly occupied square is illegal. An enemy occupied square hands control to the deathmatch seam described below.

## Authoritative state

`MatchController` owns this server-only state alongside `board_state`:

```gdscript
DungeonState = {
  open: bool,
  board: Array[String],
  en_passant: int,
  move_history: Array[Dictionary]
}
```

The empty-string/piece-code board representation and square indices match `ChessEngine`. Castling rights are always disabled below ground. The global authoritative turn remains in `board_state`; the dungeon does not run a second independent clock or turn counter.

The pure `DungeonRules` module exposes a small interface:

- `new_state()` creates dungeon state.
- `descend(dungeon, board, color, square)` validates and returns copied next state, copied next board, an event, and whether the action consumes the turn.
- `move_piece(dungeon, color, requested)` validates normal chess movement on the lower board and returns copied next state plus an event.
- `ascend(dungeon, board, color, to)` validates the opponent-half restriction and returns either copied next state/board, a generic rejection, or a `deathmatch_required` resolution without prematurely mutating authoritative state.
- `projection(dungeon, board, color)` returns only what the filtering seam needs to construct a player-safe snapshot.

Callers never mutate dungeon dictionaries returned by the module. Failed actions do not mutate either input state.

## Actions and turn ownership

The reliable ordered action protocol adds these exact payloads:

```json
{"type":"descend","payload":{"from":12}}
{"type":"dungeon_move","payload":{"from":12,"to":28,"promotion":"Q"}}
{"type":"ascend","payload":{"to":52}}
{"type":"deathmatch_strike","payload":{}}
```

Only the authoritative match accepts them. A descent consumes the turn when the two underground counts were equal and is free when the actor trailed by one. `dungeon_move` and `ascend` consume a turn. A successful action that consumes a turn advances the same authoritative clock/turn lifecycle used by an orthodox move. Any descent, capture, or ascent that would make the underground counts differ by more than one is illegal. Invalid and unresolved actions are generic to remote callers.

## Hidden-information contract

The complete dungeon state is never serialized to a player. `FilteredView` builds a new projection with:

```gdscript
DungeonView = {
  open: bool,
  can_descend: bool,
  descent_consumes_turn: bool,
  own_count: int,
  active_floor: "surface" | "dungeon",
  visible_squares: Array[int],
  pieces: Array[{square: int, code: String}],
  can_ascend_squares: Array[int],
  can_ascend: bool
}
```

A player always receives all of their own underground pieces. An enemy underground piece is present only while standing on a square visible through the union of the player's normal dungeon-piece vision. No opponent count, piece type, origin, location, candidate list, collision object, sound source, shadow, animation, metadata, or detailed history crosses the filtering seam unless currently visible. Hot-seat continues to hold the entire incoming projection behind the existing handoff screen.

The dungeon uses the same fog disclosure principle as the surface: highlights are calculated only from the filtered projection, while the authority may reject an apparently possible action generically.

## Orthodox chess interaction

Surface moves remain `ChessEngine` moves. Removing a surface piece immediately changes surface blockers, attacks, castling rights when applicable, material, and fog. The lower floor reuses orthodox piece geometry and king-safety rules over its own board, with castling disabled.

A king is allowed underground. The authoritative outcome calculation must therefore distinguish a deliberately sheltered off-board king from a captured/missing king, keep the game active while that king has dungeon actions, and include dungeon occupants in repetition adjudication. A checked king may descend or make an empty-square ascent only when the completed transition leaves it safe on the destination floor. An occupied ascent cannot answer check because a cancelled duel would leave the king on its checked lower square after the turn was spent. Pieces check rather than capture a king below. Exact check, checkmate, repetition, fifty-move, and variant timeout/dead-position effects are covered by focused tests rather than inferred by presentation code.

## Presentation contract

`BoardView` renders two aligned board roots. The lower board repeats the surface dimensions, border language, coordinate orientation, and fog treatment. In dungeon view, surface tiles and pieces become faint non-interactive outlines; only dungeon nodes accept selection and movement. Switching floors never changes what data exists on the client—it only changes which already-filtered projection is presented.

Reduced motion disables floor-transition animation. Keyboard/gamepad square navigation, focus descriptions, compact layouts, and private hot-seat handoff remain supported.

## Deathmatch seam

Ascending onto a visible or hidden enemy surface occupant returns `deathmatch_required` with server-only contender data. No piece is moved or revealed until the separate resolver returns an authoritative outcome. Its interface accepts the two contender codes plus match-controlled player input and returns the surviving piece and final square. Networking exposes only the prompts and result each player is permitted to know.

The chosen interaction is an alternating timing duel. The attacker strikes first, then the defender, until both players have made three attempts. Each participant has a 15-second total time bank, charged only while awaiting that participant's input. Keyboard `Space`/`Enter` and the on-screen mouse button submit a strike; the authority calculates accuracy from input-arrival time and never accepts a client score.

The marker completes a deterministic two-second ping-pong cycle. Each strike scores `round(clamp(100 - 2 × marker distance, 0, 100))`. The three raw scores are summed, then the following modifier is added once per attempt:

| Piece | Modifier per attempt |
| --- | ---: |
| Pawn | 0 |
| Knight | 2 |
| Bishop | 2 |
| Rook | 6 |
| Queen | 10 |
| King | 8 |

Queen-versus-pawn is a hard queen victory regardless of timing. Every other matchup remains skill-reversible; in particular, a sufficiently more accurate rook can defeat a queen. Exact modified-score ties, either player's time-bank expiry, or either player's disconnect cancel the clash with both pieces unchanged. The ascent attempt has already consumed the attacker's chess turn, so play resumes with the opponent.

On a decisive attacker victory, the surface defender is removed and the attacker surfaces on that square. On a decisive defender victory, the attacker is removed and the defender stays. Losing a king ends the match immediately.

The resolver and timing score are authoritative. Clients receive only the contender labels, current participant, their projected attempt scores/time banks, target, marker phase, and final permitted result. The matchup inputs and survivor mutation instructions remain server-only.
