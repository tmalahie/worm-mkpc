# Runtime (`scripts/mk.js`)

One giant file (~33k lines). A few landmarks:

- **Decor behaviors** — `decorBehaviors[type]` defines `init`, `move`, `hitbox`, `movable`, `dodgable`, etc. for each animated decor. The truck (bus) behavior at ~line 10557 is the reference implementation for path-following.
- **Item boxes** — `lMap.arme[i]` is `[x, y, spriteStruct, …]`. The 3rd slot starts as the saved count (`nb`) and gets replaced by `{active, box}` in `initItemSprite`. Slots 3+ now hold optional `traject` / `speed` / runtime waypoint index.
- **Per-frame ticks** — `applyItems` (around line 21100) handles item-box state and movement; `moveDecor` handles decor movement and produces `decorPos` for collision checks.
- **Rendering** — `setPlanPos` updates the minimap; the main game render loop pulls positions directly from `lMap.arme[i][0..1]`, decor arrays, etc., so updating those positions per-frame is enough to make something move.

When adding a new movable thing, the three places to touch are usually: the per-frame mover, the minimap (`setObjPos` / equivalent), and rendering (often free if you mutate positions in place).
