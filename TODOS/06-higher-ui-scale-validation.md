# Higher UI-scale validation

- Priority: P1
- Status: 150% and 200% deterministic cases passed; full OS matrix required
- Suggested owner: UI/accessibility

## Goal

Keep the complete game usable with larger interface/text scaling beyond the default viewport tests.

## Scope

- Define supported Godot/macOS scaling combinations.
- Test menu, active/ended/disconnected HUD, history scrolling, actions, promotion, handoff, settings, and leave confirmation.
- Prefer container reflow and scrolling over shrinking text or controls.

## Acceptance criteria

- No critical label, control, square, or action becomes clipped, obscured, or unreachable at supported scales.
- Touch/click targets remain at least the current 44 px design target after scaling.
- Compact and wide layouts preserve the board/status-rail separation.
- Responsive harness coverage includes the chosen scale cases or a deterministic equivalent.

## Handoff evidence

Record the supported scale matrix, screenshots, and any explicit unsupported combinations.

## Implemented evidence — August 11, 2026

The 150% renderer case exposed a real right-rail/action overlap. Extending the gate to 200% then exposed action wrapping and explanation reachability pressure. The rail and explanation now scroll within bounded heights, extreme-scale actions use a horizontal scroller, noncritical branding yields to full turn/clocks, and both repaired baselines pass semantic bounds/overlap checks. Real 100/125/150/200% macOS display/text configurations remain Gate C in `docs/RELEASE_READINESS.md`.
