# Fog Chess comprehensive playtest

Date: August 10, 2026
Environment: Godot 4.6.2 on macOS, 1280×800 GL Compatibility renderer

## Outcome

The tested local game, drag interaction, authoritative rules, fog filtering, match lifecycle, and two-process ENet path pass. Eight defects found during the pass were fixed:

1. White's board was horizontally mirrored. White now reads A–H, Black reads H–A, and both views use the correct near-side labels.
2. Black clients and hot-seat turns did not automatically receive the correct camera orientation.
3. Hot-seat draw offers never handed response control to the opponent.
4. A hot-seat rematch returned to a lobby where the second local player could not ready up.
5. Hot-seat view switching exposed the next player's fog state before the device was passed. An opaque, keyboard-focused handoff screen now conceals it.
6. Promotion left the board interactive. It is now a blocking modal with named choices, initial keyboard focus, a cancel action, and `Escape` recovery.
7. Non-hello actions with an empty match ID were accepted. Both protocol validation and the authoritative controller now reject them.
8. Test launchers could return success after a script compile failure. Each launcher now requires its explicit pass marker and rejects parse/compile errors.

The local Invite Friend action was also removed from modes where no Steam host lobby exists. The follow-up implementation completed the three highest-priority UX recommendations from this audit:

9. The board now has dedicated keyboard/gamepad navigation, a visible focus cursor, player-relative directions, and fog-safe spoken square/piece/destination descriptions.
10. A confirmed Main menu action now performs idempotent ENet/Steam/lobby teardown and clears every pending interaction before restoring the menu preview.
11. Fixed HUD geometry was replaced with bounded compact, target, and wide layouts, including accessible names and polite status announcements.

## August 11 fog-presentation follow-up

The previous opaque blue square blocks were replaced with layered procedural fog. Hidden squares now combine a dense veil, randomized overlapping billows, feathered upper mist, coherent world-space noise, and slow drift. Reduced motion freezes both shader time and layer bobbing. The change remains downstream of `FilteredView`: the renderer still receives no hidden enemy pieces, and it shows fog only where the filtered `visible_squares` list says a square is hidden.

Fresh White, Black, reduced-motion, and 960×600 captures are stored in [`docs/playtest/2026-08-11`](playtest/2026-08-11/README.md). The focused presentation harness also asserts shader layering, filtered-square visibility, and normal/reduced-motion behavior.

## August 11 Godot 4.7.1 migration follow-up

The repository is now pinned to official Godot 4.7.1 stable .NET build `a13da4feb`. The project feature declaration, every run/test launcher, Steam dependency guidance, and export follow-up tickets now share that version contract. A 4.7.1 editor import completed the project scan and generated stable UID sidecars for newly imported scripts.

The official 4.6-to-4.7 migration guide was reviewed against input device IDs, audio Area masks, typed overrides, stretch defaults, and font rendering. No gameplay API rewrite was required. The existing disabled stretch mode remains deliberate because the responsive board and HUD calculate their layouts from the real viewport. Full migration results and the remaining GodotSteam ABI boundary are recorded in [`docs/GODOT_4_7_1_MIGRATION.md`](GODOT_4_7_1_MIGRATION.md).

All existing checks passed under 4.7.1: 2,667 core assertions; drag/drop; 24 UI-flow assertions; keyboard/gamepad navigation; 53 responsive-HUD assertions; 42 teardown assertions; headless main-scene smoke; and the two-process ENet exchange with hidden-pawn omission. A fresh 1280×800 GL Compatibility render on an Apple M3 Pro showed no fog, font, label, control, or layout regression. No 4.7 deprecation, parse, compile, or runtime warning was found; the pre-existing macOS certificate lookup message remains limited to headless runs.

## August 11 prioritized implementation follow-up

The improvement plan is implemented through every locally achievable gate.

- Hot-seat now uses an explicit queued/revealed presentation state for initial entry, Host White/Black/random assignment, turns, draw response, rematch, timeout, dialogs, and menu return. While concealed, the incoming view is neither rendered nor copied into status/history/focus/audio derivations, and the underlying menu/game accessibility trees are hidden.
- Clock authority retains fractional milliseconds while snapshots remain integers. Cadence, irregular frames, increments, first-terminal disconnect races, timeout material, rematch reset, and legal en-passant repetition identity have deterministic regressions. A terminal state now broadcasts immediately rather than waiting for the next 250 ms snapshot interval.
- Steam slots bind to authenticated transport identity; local ENet uses a separate development token. Lobby metadata, request cancellation/late callbacks, recoverable failure UI, direct invitation handling, 4 KiB packet bounds, exact action shapes, and generic rejection behavior have seam tests.
- First-match/How-to-play guidance, detailed lobby state, advanced raw lobby-ID entry, persistent draw response, a single optional handoff cue, and ConfigFile-backed reduced-motion/audio/graphics/handoff preferences are integrated.
- One canonical local/CI entry point, verified Godot 4.7.1 GitHub Actions setup, dynamic-port readiness-driven reconnect/security harness, twelve reviewed macOS visual baselines, 150%/200% semantic layout gates, deterministic state soak, macOS export preset/preflight, and the external certification runbook are checked in.

The 150% visual case found a real right-rail/action overlap during this pass. The 200% extension then found action wrapping pressure and the need to bound the first-match explanation. Rails/explanations now scroll, extreme-scale actions stay in one horizontally reachable strip, and noncritical branding yields to the complete turn/clocks. Semantic non-overlap/bounds assertions and reviewed 150%/200% baselines pass. A reviewed draw-offer baseline was also added so the persistent banner and response controls remain covered.

Current automated results after the Duck Break integration are 2,796 integrated assertions, 122 focused dungeon-rules assertions, 78 focused deathmatch-rules assertions, and 37 focused Duck Break rules assertions; drag/click; keyboard/gamepad mapping; 73 gameplay/privacy assertions; 82 responsive-HUD assertions; 70 Duck Break UI assertions; 60 teardown assertions; 16 settings assertions; 58 Steam lifecycle/protocol assertions; a three-process disconnect/reconnect ENet exchange with four security pass claims; main-scene smoke; shell syntax; and whitespace checks. The renderer-pinned macOS visual suite covers nineteen states, including target, compact, and 200% Duck Break views, at a 0.03 mean-channel threshold with semantic modal/orientation/draw/scale checks. The final deterministic soak completed 24 games and 2,872 moves in 20.457 seconds (140.4 moves/s) with 0.00 MiB retained growth and object growth 0.

The unsigned macOS export preflight correctly stopped because Godot 4.7.1 export templates are not installed. No packaged app, Steam extension run, signing, notarization, physical-controller, VoiceOver, 100/125/200% OS-scale, impaired-network, or 60-minute rendered soak certification is claimed. Those exact gates, evidence requirements, stop/go rules, and recovery steps are in [`docs/RELEASE_READINESS.md`](RELEASE_READINESS.md).

## August 12 Steam spectator follow-up

Steam protocol v3 now supports an authenticated read-only spectator role. A private lobby allows one host, one opponent, and up to eight spectators. The first automatic friend join owns the guest player slot; later automatic joins spectate, while the advanced lobby-ID flow can request spectator mode explicitly. Spectator identities are durable across reconnects and cannot switch into a player role.

The host constructs the spectator snapshot as two independent `view_for(...)` results. The spectator UI renders White's and Black's fog-filtered projections side by side with opposing orientations and independent surface/dungeon toggles. It contains no player controls, and spectator peers are excluded from ready state, clocks, sequences, disconnect adjudication, and authoritative action dispatch.

Local coverage now includes exact dual-projection disclosure equality, hidden surface/dungeon/history isolation, role negotiation, reconnect and eight-spectator bounds, side-by-side responsive UI, main-scene lifecycle, teardown, and a reviewed renderer baseline. Real Steam invitation routing, authenticated identities, multi-account reconnect, and the packaged GodotSteam extension path still require the three-account Gate A matrix in [`docs/RELEASE_READINESS.md`](RELEASE_READINESS.md).

The final local gate passed 2,853 integrated assertions, 94 Steam lifecycle/protocol assertions, 81 teardown assertions, 36 focused spectator-UI assertions, the three-process ENet reconnect/security exchange, and all other canonical suites. The 19-case macOS renderer comparison passed, including the spectator surface. The deterministic soak completed 24 games and 2,872 moves in 21.072 seconds (136.3 moves/s) with 0.00 MiB retained growth and object growth 0.

## Functional coverage

- Integrated assertions cover orthodox move legality, five canonical perft positions, check/checkmate/stalemate, castling, en passant, all promotions, repetition identity, fifty-move and variant timeout adjudication, dungeon turn economy and filtering, occupied-ascent deathmatch integration, fog geometry, hidden-state filtering, replay/order checks, exact clocks, disconnect grace/races, draw/resign/rematch actions, FEN round trips, and eight deterministic game walks; focused dungeon and deathmatch suites exercise their pure seams separately.
- Drag harness: press-to-highlight, click selection, legal drag/drop, pending-authority state, and invalid/cancelled spring-back.
- UI flow harness: 73 assertions covering Host White/Black/random initial concealment, idempotent refresh/reveal, accessibility-tree concealment, draw response, rematch including same-color assignment, exact terminal clock publication, selection persistence, promotion input blocking/cancellation, pointer pass-through, board focus descriptions, Duck Break explicit entry, voluntary exit/re-entry, turn/deathmatch/end/session lifecycle, board-camera blocking, live clock behavior, and authoritative-state isolation, Steam recovery UI, and repeated return-to-menu teardown.
- Keyboard/gamepad harness: dedicated input mappings, White/Black-relative movement, activation/cancellation, UI-focus guarding, cursor visibility, and mouse coexistence.
- Responsive HUD harness: 82 assertions at 960×600, 1280×800, and 1600×900, including active/ended/disconnected actions, first-match guidance, lobby state, persistent draw intent, Duck Break explicit entry and voluntary exit, leave confirmation, overlay cleanup, menu focus, and accessibility metadata.
- Session teardown harness: 60 assertions across idle/local/Steam teardown, late callbacks, repeated calls, identity/recovery state reset, and the single-leave-lobby guarantee.
- Settings and Steam lifecycle seams: 16 ConfigFile coercion/round-trip assertions and 58 bounded-protocol, metadata, authenticated-identity, callback, failure-recovery, and local-token assertions.
- Three Godot processes over ENet: initial identity, disconnect, same-token reconnect, legal White/Black reply, generic rejection of malformed/oversized/invalid-shape/duplicate packets, and verification that Black's filtered snapshot omits the hidden White pawn.
- Duck Break rules/UI harnesses: 37 deterministic scoring/spawn/ammunition/reload/traversal assertions and 70 lifecycle, mouse/keyboard/gamepad, focus, input-blocking, reduced-motion, responsive, and accessibility assertions.
- Main-scene headless smoke, shell syntax/diff checks, nineteen real-render golden cases, and a bounded deterministic state/performance soak.

Canonical perft fixtures were cross-checked against the published engine test vectors in [Stellar's perft configuration](https://www.git.dimitrijedobrota.com/stellar/eval/file/src/perft/CMakeLists.txt.html).

## Combined UX and accessibility audit

Scope: menu entry, local hot-seat, piece selection and drag/drop, fog handoff, Black orientation, promotion, clocks, action controls, and match lifecycle at the project's 1280×800 target.

Strengths:

- The core turn task is discoverable in the HUD and now supports both click and direct drag.
- Valid destinations appear immediately on press, with a stronger hover target during drag.
- The opaque handoff prevents accidental fog disclosure on a shared screen.
- Buttons meet the project's 44 px target; promotion and handoff place visible keyboard focus on their primary choice.
- Reduced motion removes camera, move, and spring animation where implemented.
- Status text distinguishes color, turn, check, connection state, and observed move history.

Remaining risks and recommended improvements, in priority order:

1. Run the packaged Steam path with three real accounts and compatible 4.7.1 extensions/templates. The player/spectator identity and lifecycle implementation is locally seam-tested, but real callback ordering, overlay invitations, metadata propagation, role persistence, and account mismatch remain uncertified.
2. Exercise the mappings with physical keyboard/gamepad hardware and verify the filtered live regions/focus order with macOS VoiceOver. Automated contracts cannot certify those device integrations.
3. Install official 4.7.1 export templates, build the unsigned artifact, then complete signing, notarization, clean-account smoke, and Steam dependency validation.
4. Execute the real 100/125/150/200% OS scale matrix, isolated impairment profiles, and 60-minute rendered hot-seat/two-process performance runs.
5. Keep the prepared Figma audit board deferred until these gameplay integrity, accessibility, networking, and export gates pass.

## Evidence and limits

Fresh captures are stored in [`docs/playtest/2026-08-10`](playtest/2026-08-10/README.md). They are rendered from the real Godot scenes at 960×600, 1280×800, and 1600×900. The final visual pass caught and fixed the status rail obscuring the H-file at compact sizes; the camera now reserves rail space while keeping every square visible.

The accessibility implementation follows Godot's stable [`Control` accessibility properties](https://docs.godotengine.org/en/stable/classes/class_control.html) and uses dedicated gameplay actions, consistent with Godot's [keyboard/controller navigation guidance](https://docs.godotengine.org/en/latest/tutorials/ui/gui_navigation.html).

Not verified in this environment: GodotSteam binaries, Steam overlay/invites, real three-account player/spectator identity behavior, packaged exports/signing/notarization, screen-reader output, a physical gamepad, the full OS-scale matrix, sustained network impairment, or long-session rendered/network performance. The recurring macOS headless certificate warning did not occur in GUI captures and did not affect any pass result.
