# Persistent draw offer and handoff cues

- Priority: P1
- Status: Implemented; manual audio/compact acceptance remains
- Suggested owner: UI/gameplay

## Goal

Keep pass-device and draw-response intent obvious even when the player is looking away from the action buttons.

## Scope

- Add a persistent, non-leaking draw-offer banner while a response is pending.
- Evaluate an optional handoff countdown and restrained audio cue.
- Respect reduced motion and provide independent audio control if a new cue is added.
- Preserve the opaque hot-seat privacy boundary.

## Acceptance criteria

- The responder can always tell who offered the draw and which actions are available.
- Handoff messaging never reveals the incoming filtered board before explicit reveal.
- Cues do not repeat excessively, block keyboard/gamepad focus, or overlap compact layouts.
- Draw decline/accept, rematch, and leave paths have integration coverage.

## Handoff evidence

Add active draw, compact, and handoff screenshots plus the relevant automated test commands.

## Implemented evidence — August 11, 2026

The responder gets a persistent named draw banner and both response actions after privacy reveal. Handoffs have an independent persisted cue preference and emit one generic tone per concealment transition; clock refreshes cannot repeat it. Playtest/responsive assertions pass, and reviewed `draw_offer.png` and `handoff.png` baselines cover the target layout. Real audio output and compact draw-response comfort remain a manual check.
