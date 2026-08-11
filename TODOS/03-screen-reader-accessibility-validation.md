# Screen-reader accessibility validation

- Priority: P0
- Status: Open
- Suggested owner: Accessibility QA

## Goal

Verify that Fog Chess is understandable and operable with VoiceOver on macOS without exposing hidden information.

## Scope

- Test menu controls, match status, clocks, observed history, board cursor, valid destinations, promotion, handoff, leave confirmation, notices, and results.
- Confirm announcements use only the local filtered view.
- Check polite live-region timing during rapid board navigation and clock updates.

## Acceptance criteria

- Every interactive control has an understandable name, role, state, and deterministic focus order.
- Board announcements identify square, visible piece/empty/fogged state, selection, and valid destination without naming hidden pieces.
- Blocking dialogs announce their purpose and restore focus correctly on cancel/confirm.
- Repeated clock updates do not drown out board or action announcements.
- Findings and any OS/Godot accessibility limitations are recorded honestly.

## Handoff evidence

Attach the VoiceOver version, exact test script, results, and follow-up defects to `docs/PLAYTEST_REPORT.md`.
