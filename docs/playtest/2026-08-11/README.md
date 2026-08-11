# Procedural fog visual evidence

Fresh captures from the August 11, 2026 fog-presentation pass:

- `01-procedural-fog-white.png`: animated White view with the hidden half covered by layered, irregular fog.
- `02-reduced-motion-fog.png`: the same procedural materials with all shader drift and tile bobbing frozen.
- `03-procedural-fog-black.png`: automatically oriented Black view with the fog boundary derived from Black's filtered squares.
- `04-compact-fog-960x600.png`: compact layout showing that the softened fog remains clear of the HUD and keeps every file visible.

The fog is rendered from the real Godot scene. Each hidden square combines a dense procedural veil, two overlapping low-opacity billows, and a feathered drifting-mist layer. Noise is sampled in world space so neighboring hidden squares read as one fog bank instead of unrelated flat tiles.

This work changes presentation only. Hidden enemy pieces are still excluded from `FilteredView` before rendering, and fog visibility still comes exclusively from the filtered `visible_squares` list.
