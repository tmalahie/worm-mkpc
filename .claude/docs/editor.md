# Editor (`scripts/editor.js`)

The editor is built around a global `editorTools` object keyed by tool name (`items`, `decor`, `holes`, `jumps`, `aipoints`, `roads`, …). Each tool implements a lifecycle:

- `init(self)` — first-time setup of `self.data`
- `resume(self)` — re-render when re-entering the tool
- `click(self, point, extra)` / `move(self, point, extra)` — pointer handling
- `save(self, payload)` / `restore(self, payload)` — JSON in/out
- `prerestore` / `postrestore` — hooks around restore (e.g. populating selectors)
- `rescale` / `rotate` / `flip` — geometric transforms when the map size changes

Bus routes live on the `decor` tool: `editorTools.decor.data.extra.truck.route`. They're shared map-level state — anything that needs a polyline path should read from there rather than building its own route system. (See the movable-item-box implementation in the items tool for an example.)

Right-click context menus on placed objects use `showContextOnElt(e, elt, options)`. Always call `storeHistoryData(self.data)` before any mutation that should be undoable.

## Lap overrides data model

A track has a list of laps in the global `lapOverrides` array; `lapOverrides[0]` is the default lap, the rest are overrides. `selectedLapOverride` is the lap currently being edited. Each entry holds `modesData[toolKey] = { data, isSet }` — the per-lap saved `data` for each tool, plus whether the override actually sets that mode.

- **`editorTool.data` is per-lap.** `storeCurrentLapOverride()` copies `editorTool.data` into the current lap's `modesData[key].data`; `restoreLapOverride(n)` swaps `editorTool.data` to point at lap `n`'s. These only swap the `data` reference — they don't call `save`/`restore`.
- **`restore` must mutate `self.data` in place — never reassign it (`self.data = []`).** `initEditorTool` registers the reference up front (`modesData[lapKey][key].data = editorTool.data`), so the array `restore` fills *must be that same array*. Clear with `self.data.length = 0` and `push`/index into it; if you do `self.data = []` you fill a throwaway array while `modesData` keeps pointing at the empty original, and the lap's data silently saves as empty. The default lap masks this bug because `restoreData` calls `storeCurrentLapOverride()` right after the main restore (re-syncing lap 0's reference), but override laps never get that re-sync — so a reassigning `restore` looks fine until you edit an override, save, and reload. (This is why `walls`/`jumps`/etc. push into the existing `self.data` rather than replacing it.)
- **`self.data` is per-lap, so map-level state must NOT live there** (it'd be swapped/deep-copied per lap). Map-level *palettes* of custom things (the kind that feed a single global selector) are kept in module-level globals — see `customDecors` (custom decorations) and `customOffroadProfiles` (custom off-road profiles). Don't hang this kind of state on `self` either; only `self.data` and `self.state` belong on the tool.
- **`init(self)` runs per lap**, including once per override during load (`initLapOverride` → `initEditorTool`), and *before* `restore` at startup. So `init` only sets up `self.data` — never map-level state, or loading overrides would wipe what the default lap set up.
- **`restore(self, payload)` is called once for the default lap and once per override** (`restoreData`). The default-lap payload is the full track payload; an override payload carries a `meta` field (`!!payload.meta` distinguishes them). Reset map-level state only on the default-lap restore; for overrides, merge into the existing state rather than rebuilding it, and keep shared-index alignment stable (e.g. merge profiles by `id`, pad `self.data` so a slot exists for every known profile — `save` skips empty slots, so padding is safe).
