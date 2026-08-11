# Long-session performance soak

- Priority: P1
- Status: Open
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
