# Higher UI-scale validation

- Priority: P1
- Status: Open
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
