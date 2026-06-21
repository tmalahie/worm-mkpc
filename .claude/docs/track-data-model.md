# Track data model

A track is a JSON payload. Custom tracks are stored gzipped in the `circuits_data` table via [php/api/saveMap.php](php/api/saveMap.php); built-in tracks are emitted by [php/includes/mk/circuit.php](php/includes/mk/circuit.php) from rows in the `circuit` array.

Top-level fields you'll see most often on a track payload:

- `map` — the tile/road grid
- `arme` — item-box positions, array of `[x, y]` / `[x, y, nb]` / `[x, y, nb, traject, speed]`
- `coins` — coin positions (battle/coin modes)
- `decor` — animated decorations keyed by type (`truck`, `chomp`, `pendulum`, `movingthwomp`, …)
- `decorparams` — per-decor-instance params (e.g. direction)
- `decorparams.extra.<type>` — per-track config for a decor type, e.g. `decorparams.extra.truck.path` is the array of bus routes (polylines) used by both buses and now movable item boxes
- `aipoints`, `airoutesmeta` — CPU racing lines
- `holes`, `sauts`, `horspistes` — death zones, jumps, off-road areas

## Per-lap data

Each lap can override most of the above. At runtime there are two key variables in the iteration:

- `pMap` — the master / per-lap base map
- `lMap` — the resolved current-lap map (overrides applied)

Use `foreachLMap(callback, { subOverrides: false })` to iterate each unique `pMap` once when you want to mutate state without double-processing shared references.
