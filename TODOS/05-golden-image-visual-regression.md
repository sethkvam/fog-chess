# Golden-image visual regression

- Priority: P1
- Status: Open
- Suggested owner: Test infrastructure

## Goal

Automatically catch visible regressions in board orientation, fog presentation, focus, dialogs, and responsive layout.

## Scope

- Generate deterministic captures for menu, White, Black, keyboard focus, handoff, promotion, leave confirmation, reduced motion, 960×600, 1280×800, and 1600×900.
- Mask or freeze clocks, noise animation, and other nondeterministic pixels.
- Define a reviewed pixel/perceptual threshold and produce useful diff artifacts.

## Acceptance criteria

- A deliberate orientation, overlap, or missing-modal change fails the suite with an inspectable diff.
- Normal rendering variance stays below the chosen threshold on the supported CI runner.
- Updating goldens is explicit and reviewable, never automatic on failure.
- Existing captures in `docs/playtest/2026-08-10/` remain historical evidence rather than silently changing.

## Handoff evidence

Document the capture command, renderer/OS constraints, threshold rationale, and golden-update procedure.
