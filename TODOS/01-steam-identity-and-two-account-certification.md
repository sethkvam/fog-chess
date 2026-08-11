# Steam identity and two-account certification

- Priority: P0
- Status: Implementation complete; two-account certification externally blocked
- Suggested owner: Networking/security

## Goal

Bind reconnect behavior to authenticated Steam identity and certify the production GodotSteam path with two real accounts.

## Scope

- Install GodotSteam and Steam MultiplayerPeer builds matching Godot 4.7.1 and the exact 4.7.1 export templates.
- Verify private lobby host, overlay invitation, invite acceptance, direct lobby launch, both colors, reconnect, host disconnect, rematch, and explicit leave.
- Reject reconnect attempts whose Steam identity does not match the disconnected player slot.
- Confirm every guest snapshot remains filtered and every action remains host-authoritative.

## Acceptance criteria

- A recorded two-account matrix passes every scenario above on development exports.
- Identity mismatch cannot reclaim another player's slot or receive their filtered view.
- Late lobby callbacks after leaving do not recreate a session.
- Logs and screenshots identify account roles without storing private tokens.
- `./scripts/test.sh`, `./scripts/test_session_teardown.sh`, and `./scripts/test_network.sh` still pass.

## Handoff evidence

Document the Godot 4.7.1 build, GodotSteam versions, export-template version, OS/account setup, scenario results, failures fixed, and remaining Steam release risks in `docs/PLAYTEST_REPORT.md`.

## Implemented evidence — August 11, 2026

Steam slots now bind to the transport-authenticated Steam ID; local ENet uses a separate development token. Lobby metadata is published/validated, late callbacks are request-scoped, packet shape/size is bounded, and failures return to a recoverable menu. `./scripts/test_steam_lifecycle.sh` passes 58 seam assertions and the canonical ENet harness proves same-token reconnect plus filtered snapshots. Real extension callback ordering and account mismatch remain Gate A in `docs/RELEASE_READINESS.md`.
