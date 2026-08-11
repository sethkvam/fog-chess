# Golden-image visual regression

- Priority: P1
- Status: Implemented locally; macOS CI-runner qualification pending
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

## Implemented evidence — August 11, 2026

`./scripts/capture_visual_baselines.sh --check` compares twelve explicit macOS/Godot 4.7.1/OpenGL baselines with a 0.03 downsampled mean-channel ceiling and semantic modal, orientation, draw, 150%/200% overlap, and 200% explanation-bounds assertions. `--update` is explicit and all current PNGs were visually reviewed. The gate remains separate from Ubuntu CI until variance is qualified on a chosen macOS runner.
