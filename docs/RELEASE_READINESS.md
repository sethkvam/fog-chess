# Fog Chess release-readiness runbook

This runbook covers release work that cannot be certified by the repository's headless tests. A green automated suite is necessary, but it is not Steam, hardware, accessibility, packaging, or performance certification.

## Local automated gate

Run from the repository root with Godot 4.7.1. The shared launcher rejects a different version.

```bash
./scripts/validate.sh
./scripts/capture_visual_baselines.sh --check
./scripts/test_performance_soak.sh
```

The canonical entry point includes the individual deterministic suites, main-scene headless smoke, shell syntax, and `git diff --check`. The visual comparison is deliberately a separate macOS/OpenGL gate; it covers nineteen reviewed states at compact, target, wide, 150%, and 200% scale, including the side-by-side spectator surface. The deterministic soak is not a substitute for the 60-minute rendered/networked Gate F run.

These commands locally cover pure rules/fog security, dual-projection spectator disclosure, exact clocks, hot-seat handoff contracts, keyboard/gamepad mappings, responsive player and spectator UI, settings serialization, teardown, fake-adapter Steam lifecycle and identity binding, a filtered loopback ENet exchange, reviewed renderer baselines, and bounded state/memory regression. They do not prove real SteamWorks callbacks, physical input delivery, VoiceOver output, the full OS scale matrix, packaged exports, network impairment, or a sustained rendered performance result.

1. Record candidate commit, `git status --short`, machine/OS, and Godot version.
2. Save the terminal output and relevant logs with the release evidence. Do not retain Steam credentials, private lobby IDs, full snapshots, hidden positions, or guest-visible hidden-state data.
3. Stop on any test, parse, compile, runtime, or disclosure failure. Fix it, rerun the narrow suite, then rerun this complete gate. Do not waive a failure using an earlier green run.
4. Continue only when the whole gate passes. The known headless macOS certificate lookup warning may be noted only when it caused no failure and no gameplay warning accompanies it.

## Release evidence record

For each candidate, record the operator/date; commit; hardware/OS; Godot, export-template, GodotSteam, and SteamMultiplayerPeer versions; automated command results; scenario results; evidence links; artifact SHA-256; signing/notarization status; and a final `GO`, `NO GO`, or `GO WITH NAMED LIMITATIONS` decision.

Use short redacted screenshots/video and log excerpts. Keep raw profiler traces and large logs out of the repository unless they are necessary to reproduce a defect.

## Gate A: three-account Steam player and spectator certification

### Prerequisites

- Three distinct Steam accounts permitted to test the selected App ID: host A, opponent B, and spectator C. Spacewar (`480`) is development-only; use the private production App ID for a production candidate.
- Three machines or independently usable Steam client sessions.
- GodotSteam, SteamMultiplayerPeer, and export templates explicitly matched to Godot 4.7.1; record their versions and source hashes.
- A Steam-enabled packaged development build and working Steam clients.

Steam mode derives peer identity from SteamMultiplayerPeer. Do not try to certify identity separation with the local ENet reconnect token: Steam ignores the client-claimed token.

| Scenario | Action | Pass condition |
| --- | --- | --- |
| Host and invite | A creates a private lobby and invites B through the overlay. | B reaches the lobby with correct color, connected status, and ready state. |
| Direct lobby launch | Accept an invitation/join request that starts B with `+connect_lobby`. | B joins a compatible lobby, or remains in the menu with a recoverable error; it never opens an unusable game screen. |
| Metadata rejection | Join a lobby missing `game=fog_chess` or protocol `version=3`. | Join is rejected; no peer or match is active. |
| Both colors and fog | Play one game with A White and one with A Black; include legal and rejected fog-blocked attempts. | Each account receives only its filtered view, rejection is generic, and orientation/clocks are correct. |
| Invite spectator mid-game | After A and B are bound and active, invite C through the Steam overlay or have C join the friend lobby. | C is assigned spectator automatically, never takes B's slot, and sees White and Black perspectives simultaneously. |
| Explicit spectator before game | From C, use the advanced lobby-ID **Spectate** action before B joins; then invite B normally. | C remains a spectator, B receives the player slot, and both can reconnect only to their own durable roles. |
| Dual-view disclosure | Create a position with an enemy visible to White but hidden from Black, then reverse that relation; repeat with a dungeon piece. | Each side-by-side board exactly matches that player's display. Neither half gains the other half's hidden pieces, and no complete surface/dungeon state, FEN, internal history, or hidden origin appears in C's logs. |
| Spectator authorization | From C, attempt crafted ready, move, draw, resign, deathmatch, and rematch actions. | Every request receives generic rejection before match dispatch; board, clocks, ready state, sequence state, and outcome remain unchanged. |
| Spectator reconnect/cap | Disconnect and reconnect C, then join additional distinct spectator accounts until the eight-spectator cap and try one more. | C reclaims only C's spectator identity; up to eight spectators receive current dual views; the extra identity is rejected cleanly without disturbing players. |
| Reconnect identity | Disconnect B during a match, reconnect B, then try to reclaim B's slot from account C. | B can return during grace; C cannot receive B's view or act as B. |
| Host loss and leave | Stop the host, then leave from both sides with callbacks pending. | Guest receives host-disconnect end state; leave is idempotent; callbacks do not resurrect session/lobby. |
| Rematch | Finish and accept rematch on both clients. | A new match is coherent and never shows prior hidden state. |

Capture paired player screenshots plus C's side-by-side spectator screen, or a short video per success, and a redacted log excerpt for each recovery path. Confirm player logs contain only their own filtered projection and C's log contains only the two explicitly filtered subtrees—no FEN, authoritative board, complete history, or server-only field.

**NO GO:** identity or role takeover, spectator action acceptance, authoritative complete-state disclosure, a perspective subtree containing information unavailable to its player, callback resurrection, no usable recovery path, or a dependency/template not proven compatible with Godot 4.7.1.

On failure, leave from both clients, quit app and Steam, preserve redacted logs, reproduce with a fresh private lobby, and fix before retesting. Do not ship a workaround based on local-dev tokens.

## Gate B: physical input and VoiceOver privacy audit

### Prerequisites

Use a common macOS-compatible controller; record model, connection type, firmware, and macOS device name. Use a physical keyboard and current macOS VoiceOver; record macOS/VoiceOver version. Test a local hot-seat match and an ENet pair; add Steam after Gate A passes.

### Controller and keyboard matrix

After launch, use only the controller through menu focus, How to play, local/Steam entry, Ready, board navigation, White/Black orientation, D-pad, A select/move, B cancel, promotion, settings, draw, handoff, leave confirmation, rematch, and Main menu. At each modal boundary alternate pointer, keyboard, and controller.

Pass only when focus stays visible; D-pad is player-relative; A produces one action; B closes only the top eligible state; and no flow requires mouse/keyboard. Record device-specific quirks as limitations, not passes.

### VoiceOver matrix

With VoiceOver running, exercise menu, lobby state, clocks, observed history, board cursor, selection, candidate destinations, promotion, handoff, draw offer, notices, result, settings, and leave confirmation. Rapidly navigate the board while clocks update.

Pass only when controls have clear names and deterministic focus order; dialogs announce purpose and restore focus; clock updates do not drown out actions; and all spoken board/status/history text comes from the local filtered view. During hot-seat handoff, incoming color, check, pieces, history, and status must remain unavailable until **Reveal**.

**NO GO:** focus trap, inaccessible control, excessive live-region chatter, or any fog disclosure. Record the exact spoken phrase and focus sequence, return to Main menu, restart the scenario, and rerun it after the fix.

## Gate C: supported UI scale matrix

Automated responsive and renderer gates cover viewport layout plus deterministic 150%/200% content-scale simulations; they do not certify macOS display/text scaling. Test 100%, 125%, 150%, and 200% effective UI scale at compact (960x600), target (1280x800), and wide (1600x900) windows where the OS permits. If a combination cannot be created, record the closest real configuration instead of guessing equivalence.

Inspect menu, How to play, active/ended/disconnected HUD, lobby details, history scroll, actions, promotion, handoff, settings, leave confirmation, and the spectator's two simultaneous boards with independent dungeon toggles. Pass only if every square, critical label, action, and 44 px target remains reachable; horizontal scrolling is acceptable at compact spectator sizes only when both perspective headings remain discoverable and neither board is merged or omitted. Capture one screenshot per state/scale. Name any unsupported combinations in release notes.

## Gate D: packaged, signed, and notarized macOS export

Source/editor validation is not packaged-export validation.

1. Install export templates exactly matching Godot 4.7.1.
2. Configure reviewed reproducible local and Steam-enabled development presets. Keep App ID handling and GDExtension binaries under review; never commit credentials.
3. On the signing Mac, confirm Developer ID, hardened-runtime entitlements, notary credentials, and stapler access. Keep credentials in Keychain or CI secret storage.
4. Export from the clean candidate; record preset/command, output, SHA-256, bundle ID, signing identity, and extension/template versions.
5. On a clean user account or test Mac, launch each export; play hot-seat; persist settings; leave/relaunch; and complete packaged local ENet. The Steam variant must first show useful setup guidance if dependencies are absent, then pass Gate A when present.
6. Verify signing, submit to notarization, wait for acceptance, staple, and verify the stapled app on the clean account.

**NO GO:** Gatekeeper rejection, missing-resource/extension error, source/artifact mismatch, or failed local/Steam smoke. Preserve failing artifact/report, diagnose from the last known-good development artifact, and rebuild to a new clean output directory; do not overwrite prior evidence.

## Gate E: network impairment and recovery

The loopback ENet test proves a normal path, not hostile networks. Use a reversible operator-controlled impairment tool on an isolated test interface; record the tool/version/profile and never impair unrelated or production traffic.

| Profile | Required observation |
| --- | --- |
| 100 ms plus variable latency/jitter | UI, sequencing, and clocks remain coherent. |
| Repeatable moderate loss/duplication | No accepted action applies twice/out of-order; rejections remain generic. |
| Temporary partition then restore | Reconnect/notices follow policy and state/view remains filtered. |
| Host failure | Guest gets the host-disconnect end state and cannot continue authoritatively. |

Run the two-process local pair for each profile, then repeat reconnect and host-loss cases through Steam after Gate A. Record expected/actual result and redacted host/guest logs. **NO GO:** divergence, duplicate action, clock corruption, hidden-state leak, or ambiguous recovery UI. Restore normal networking and restart fresh processes/lobbies before every rerun.

## Gate F: long-session performance soak

Choose a minimum supported Mac and record model, power/display state, renderer, graphics preference, Godot version, and profiler/debug effect. Before testing, establish a practical baseline from a healthy 10-minute run and define its acceptable sustained regression; do not invent unverified universal thresholds.

Run a short shakedown, then at least 60 minutes each of:

- hot-seat turns, handoffs, draw responses, promotion, settings changes, rematches, and repeated Main-menu returns; and
- a two-process ENet match with recurring moves, fog animation, reconnect attempts where supported, rematches, and host-loss recovery.

At fixed intervals capture frame-time percentile summary, resident memory, node/resource counts, clock parity, connection state, and warnings. Do not store full state in guest evidence.

Pass only when the predeclared frame budget holds, memory/node/resource counts show no unbounded growth, clocks stay correct, no divergence occurs, and fog remains stable. Stop on crash, growing trend, recurring hitch, clock drift, leaked view, or unhandled warning. Archive the concise redacted summary and rerun from clean processes to reproduce.

## Final acceptance

- [ ] Complete local automated gate passed on the candidate.
- [ ] Gate A passed for the packaged Steam artifact.
- [ ] Gate B passed without privacy disclosure or focus failure.
- [ ] Gate C has evidence and named supported limits.
- [ ] Gate D exported, signed, notarized, and passed clean-account smoke.
- [ ] Gate E impairment profiles passed with redacted evidence.
- [ ] Gate F soak thresholds and results passed on the minimum supported Mac.
- [ ] All evidence records only performed work; no P0 identity, security, or accessibility issue is waived.

A deferred gate is acceptable only for an explicitly labelled private development build. It must remain visibly uncertified; it is not a public-release `GO`.
