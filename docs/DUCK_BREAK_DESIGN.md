# Duck Break waiting game

## Player experience

Remote ENet and Steam players may open **Play Duck Break** only while the opponent owns the chess turn. Eligibility displays the entry button but never opens the game automatically; entry always requires the player to activate that button. The optional full-screen shooting game leaves the live match running underneath it and closes immediately when the local turn begins, the match ends, a deathmatch starts, or the session leaves remote play. **Back to board**, `Escape`, and gamepad B let the player leave voluntarily without losing the option to re-enter while they are still waiting.


The playfield uses original procedural silhouettes rather than external or copied game assets. Ducks cross the field at varied heights and speeds. Mouse clicks shoot at the pointer; arrow keys, WASD, or the D-pad move an accessible crosshair, and Enter, Space, or gamepad A fires. Each magazine holds three shells and reloads automatically. Hits build score and combo; misses and escaped ducks break the combo. Reduced motion slows traversal and removes decorative flapping while preserving the game.

Local hot-seat does not offer Duck Break because the waiting player does not control the shared device.

## Client-only seam

`DuckBreakRules` is a pure local rules module. Its interface is:

- `new_state(seed)` creates deterministic local state.
- `tick(state, delta_ms, bounds)` advances spawning, traversal, escapes, and reload timing through copied state.
- `shoot(state, point)` consumes a shell and returns copied state plus a hit/miss result.
- `summary(state)` returns score, combo, shell, reload, and target counts for presentation.

`DuckBreak` is the UI adapter. Its interface is:

- `set_available(available)` controls waiting-only eligibility and closes when eligibility ends.
- `open()` and `close()` control the optional blocking play surface.
- `set_reduced_motion(enabled)` applies the accessibility preference.
- `reset_for_match()` clears local run and best-score state during session teardown.
- `snapshot()` exposes presentation-safe local state for focused tests.

`Main` alone derives eligibility from local session mode and the already-filtered player view:

```gdscript
remote_mode = session.mode in ["enet_host", "enet_client", "steam_host", "steam_client"]
available = remote_mode \
  and view.phase == "active" \
  and view.turn != view.color \
  and not view.deathmatch.active
```

No Duck Break field, action, score, timing value, seed, or target position enters `PlayerView`, `MatchController`, `NetworkSession`, `MessageProtocol`, Steam metadata, move history, repetition identity, clocks, or match outcomes. This feature cannot reveal hidden chess state because it receives only a Boolean availability decision.
