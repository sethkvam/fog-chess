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

## Functional coverage

- 2,667 assertions across orthodox move legality, five canonical perft positions, check/checkmate/stalemate, castling, en passant, all promotions, repetition, fifty-move and material draws, fog geometry, hidden-state filtering, replay/order checks, clocks, disconnect grace, draw/resign/rematch actions, FEN round trips, and eight deterministic game walks.
- Drag harness: press-to-highlight, click selection, legal drag/drop, pending-authority state, and invalid/cancelled spring-back.
- UI flow harness: 24 assertions covering standard orientation, Black auto-flip, concealed hot-seat handoff, draw response, rematch restart, clock-only refresh, selection persistence, promotion input blocking/cancellation, board focus descriptions, and repeated return-to-menu teardown.
- Keyboard/gamepad harness: dedicated input mappings, White/Black-relative movement, activation/cancellation, UI-focus guarding, cursor visibility, and mouse coexistence.
- Responsive HUD harness: 53 assertions at 960×600, 1280×800, and 1600×900, including active/ended/disconnected actions, leave confirmation, overlay cleanup, menu focus, and accessibility metadata.
- Session teardown harness: 42 assertions across idle/local/Steam teardown, late callbacks, repeated calls, state reset, and the single-leave-lobby guarantee.
- Two Godot processes over ENet: legal White/Black reply exchange plus verification that Black's filtered snapshot omits the hidden White pawn.
- Main-scene headless smoke test and shell syntax checks.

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

1. Bind Steam reconnection to the authenticated Steam identity and certify lobby/invite/reconnect behavior with two real accounts. The local transport validates sequencing and match IDs, but the production extensions were unavailable here.
2. Exercise the mappings with physical keyboard/gamepad hardware and verify the polite live region with a macOS screen reader. Automated input/accessibility-contract coverage cannot certify those device integrations.
3. Add an explicit persistent draw-offer banner and optional handoff countdown/audio cue so pass-device intent remains obvious away from the response buttons.
4. Add pixel-diff screenshot automation at White, Black, promotion, handoff, reduced-motion, compact, and wide states. This pass captures and manually inspects the real scenes but does not set a golden-image threshold.
5. Verify higher UI scale, packaged exports, sustained impairment, and long-session performance before a public release.

## Evidence and limits

Fresh captures are stored in [`docs/playtest/2026-08-10`](playtest/2026-08-10/README.md). They are rendered from the real Godot scenes at 960×600, 1280×800, and 1600×900. The final visual pass caught and fixed the status rail obscuring the H-file at compact sizes; the camera now reserves rail space while keeping every square visible.

The accessibility implementation follows Godot's stable [`Control` accessibility properties](https://docs.godotengine.org/en/stable/classes/class_control.html) and uses dedicated gameplay actions, consistent with Godot's [keyboard/controller navigation guidance](https://docs.godotengine.org/en/latest/tutorials/ui/gui_navigation.html).

Not verified in this environment: GodotSteam binaries, Steam overlay/invites, two-account identity behavior, packaged exports, screen-reader output, a physical gamepad, higher UI scale, sustained network impairment, or long-session performance. The recurring macOS headless certificate warning did not occur in GUI captures and did not affect any pass result.
