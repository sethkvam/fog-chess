# Long-session performance soak

- Priority: P1
- Status: Deterministic state soak passed; rendered/networked soak external
- Suggested owner: Performance/QA

## Goal

Demonstrate stable frame time, memory, node/resource counts, clocks, and networking over extended sessions.

## Scope

- Define realistic hot-seat and two-process soak durations and automated move cadence.
- Include rematches, view changes, fog animation, settings changes, disconnect/reconnect where supported, and repeated menu returns.
- Track memory growth, frame-time percentiles, object/resource leaks, and state divergence.

## Acceptance criteria

- Pass/fail thresholds and measurement tooling are documented before the run.
- No unbounded memory/node/resource growth appears across repeated matches.
- Clock/state parity remains correct for the full run.
- Fog animation stays within the agreed frame budget on the minimum supported hardware.
- Any warning treated as benign is explained with evidence.

## Handoff evidence

Store a concise results summary and reproducible commands; do not commit large raw traces unless specifically needed.

## Implemented evidence — August 11, 2026

`./scripts/test_performance_soak.sh` completed 24 deterministic games and 2,872 moves in 14.594 seconds (196.8 moves/s) with 0.00 MiB retained memory growth and object growth 0. This is a bounded rules/filter/clock regression, not a rendered frame-time or network soak. Gate F in `docs/RELEASE_READINESS.md` defines the required 60-minute hot-seat and two-process hardware runs.
