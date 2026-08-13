# Steam identity and three-account player/spectator certification

- Priority: P0
- Status: Player/spectator implementation complete locally; three-account certification externally blocked
- Suggested owner: Networking/security

## Goal

Bind player and spectator reconnect behavior to authenticated Steam identity and certify the production GodotSteam path with three real accounts.

## Scope

- Install GodotSteam and Steam MultiplayerPeer builds matching Godot 4.7.1 and the exact 4.7.1 export templates.
- Verify private lobby host, overlay invitation, invite acceptance, direct lobby launch, both colors, player and spectator reconnect, side-by-side filtered perspectives, spectator action rejection, host disconnect, rematch, and explicit leave.
- Reject reconnect attempts whose Steam identity does not match the disconnected player slot.
- Confirm every player snapshot remains individually filtered, each spectator subtree equals the corresponding player snapshot, and every action remains host-authoritative.

## Acceptance criteria

- A recorded three-account matrix passes every scenario above on development exports.
- Identity mismatch cannot reclaim another player's slot or receive their filtered view.
- A spectator cannot enter ready/match sequencing or change any authoritative state, and cannot exceed the bounded eight-spectator capacity.
- Late lobby callbacks after leaving do not recreate a session.
- Logs and screenshots identify account roles without storing private tokens.
- `./scripts/test.sh`, `./scripts/test_session_teardown.sh`, and `./scripts/test_network.sh` still pass.

## Handoff evidence

Document the Godot 4.7.1 build, GodotSteam versions, export-template version, OS/account setup, scenario results, failures fixed, and remaining Steam release risks in `docs/PLAYTEST_REPORT.md`.

## Implemented evidence — August 11, 2026

Steam slots now bind to the transport-authenticated Steam ID; local ENet uses a separate development token. Lobby metadata is published/validated, late callbacks are request-scoped, packet shape/size is bounded, and failures return to a recoverable menu. `./scripts/test_steam_lifecycle.sh` passes 58 seam assertions and the canonical ENet harness proves same-token reconnect plus filtered snapshots. Real extension callback ordering and account mismatch remain Gate A in `docs/RELEASE_READINESS.md`.

## Spectator implementation evidence — August 12, 2026

Protocol v3 adds a bounded authenticated Steam spectator role without extending local ENet. Spectators receive only the two ordinary per-player filtered projections, rendered side by side, and cannot dispatch match actions. The private lobby is bounded to one host, one guest player, and eight spectators. Local authority, lifecycle, disclosure, and responsive UI tests are required by `./scripts/validate.sh`; real invite routing, three-account roles, and packaged GodotSteam behavior remain Gate A in `docs/RELEASE_READINESS.md`.

The completed local gate passed 2,853 integrated assertions, 94 Steam lifecycle assertions, 81 teardown assertions, 36 focused spectator-UI assertions, the three-process ENet exchange, a 24-game deterministic soak, and the 19-case renderer comparison. This evidence does not replace the real three-account Gate A run.
