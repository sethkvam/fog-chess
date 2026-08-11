# Packaged export certification

- Priority: P1
- Status: Preset and preflight implemented; blocked on templates/signing
- Suggested owner: Release engineering

## Goal

Verify that packaged macOS development exports behave like the tested editor/headless project.

## Scope

- Pin the editor and export templates to Godot 4.7.1 and create reproducible export presets.
- Build local-only and Steam-enabled development variants as applicable.
- Test launch, hot-seat, local ENet pair, settings persistence, leave/relaunch, required extension loading, and logs.
- Record signing/notarization work separately from gameplay certification.

## Acceptance criteria

- A clean machine can launch the documented development export without missing-resource or extension errors.
- Local play and a two-instance ENet match complete successfully from packaged apps.
- Steam-enabled exports clearly fail with setup guidance when dependencies are absent.
- Export commands, artifact hashes, and smoke results are documented.
- The editor, export templates, and every GDExtension report 4.7.1-compatible versions.

## Handoff evidence

Add the export preset names, exact commands, tested artifact hashes, and platform limitations to the release notes/runbook.

## Implemented evidence — August 11, 2026

`export_presets.cfg` and `./scripts/export_local.sh` provide an unsigned macOS development-export path with exact Godot/version/template checks and honest signing/notarization boundaries. Preflight stopped because matching 4.7.1 templates are not installed; no app, hash, package smoke, signing, or notarization result exists yet. Continue with Gate D in `docs/RELEASE_READINESS.md`.
