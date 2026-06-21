# Cups & multicups

How a cup / multicup is built, stored, and played. Read this when a task touches
cup or multicup creation, the cup-selection screen, or the
[tests/multicup.spec.ts](../../tests/multicup.spec.ts) suite. Grand Prix options
live in `cup.js` and the `cupOpts.gp` runtime path described below.

## The creation hierarchy

```
circuit / arena   (a single track)        →  mkcircuits / circuits / arenes
   ▼ 4 per cup
cup               (exactly 4 tracks)       →  mkcups (circuit0..circuit3)
   ▼ 2..40 per multicup
multicup          (2..40 cups)             →  mkmcups + mkmcups_tracks (mcup,ordering,cup)
```

A **cup** always references exactly 4 tracks via columns `circuit0..circuit3`
(the same track id may appear in several slots). A **multicup** references its
cups through the `mkmcups_tracks` join table (`mcup`, `ordering`, `cup`).

### Modes and types

Everything is parameterised by a single `mode` integer (column on cups/multicups,
`type` bit on `mkcircuits`):

| mode | editor          | track table | play page     |
|------|-----------------|-------------|---------------|
| 0    | simple circuit  | `mkcircuits` (type=0) | `circuit.php` |
| 1    | complete circuit| `circuits`  | `map.php`     |
| 2    | simple arena    | `mkcircuits` (type=1) | `arena.php`   |
| 3    | complete arena  | `arenes`    | `battle.php`  |

`mode = isBattle*2 + isComplete`. A multicup's cups must share the multicup's
mode (enforced in `saveMCup.php` when mode is 0).

### Ownership: `identifiants`, not login

Creations are owned by a 4-part `identifiant` derived in
[php/includes/getId.php](../../php/includes/getId.php) from the `mktoken` cookie,
or from the client IP if absent. Logging in rewrites `mktoken` to the profile's
identifiant (see [setId.php](../../php/includes/setId.php)). The save APIs check
ownership of every referenced track/cup against the *current* identifiant (unless
a collab grant applies), and stamp new rows with it. Practical upshot for tests:
as long as every `saveX.php` call comes from the **same browser/cookie context**,
ownership lines up automatically — login is optional.

## Save APIs

All are `POST`, return the new id as plain text (or `-1` on failure):

- [saveCreation.php](../../php/api/saveCreation.php) — simple circuit/arena.
  `nom`, `auteur`, `map` (0-19), `nl` (laps 1-9), `p0..p35` (numeric piece grid);
  arenas add `battle`, `r0..r7`, `s0..s7`. Publishes immediately
  (`publication_date = NOW()`).
- [saveMap.php](../../php/api/saveMap.php) / `saveBattle.php` — complete
  circuit/arena; takes a gz-compressed JSON `payload`. Heavier; avoid in tests.
- [saveCup.php](../../php/api/saveCup.php) — `nom`, `auteur`, `mode`,
  `cid0..cid3` (track ids), optional `opt` (JSON), `id` (update), `cl`, `collab`.
- [saveMCup.php](../../php/api/saveMCup.php) — `nom`, `auteur`, `mode`,
  `cid0..cidN` (cup ids, 2..40), optional `opt`, `id`, `cl`, `collab`.

### ⚠️ Track-creation cooldown

[isTrackCooldowned](../../php/includes/utils-cooldown.php) blocks track creation
at **2 new tracks / 60s** and **5 / 5min per identifiant** — with **no admin
exemption**. Cups and multicups have **no** such limit. So to build large test
fixtures, create *one* circuit and reuse it across all cup slots and cups, rather
than creating many tracks.

## The `options` JSON (`opt`)

Stored verbatim in `mkcups.options` / `mkmcups.options`, exposed at play time as
the `cupOpts` global. Built client-side in [scripts/cup.js](../../scripts/cup.js)
and written to the hidden `#cup-options` input. Keys:

- **Multicup-level appearance** (only meaningful on a multicup):
  - `icons` — per-cup icon, one entry per cup. A **number** is a built-in cup
    icon index; a **string** is a custom image URL.
  - `lines` — cups per row, one entry per row; `sum(lines)` must equal the cup
    count.
  - `pages` — cumulative row-index boundaries for pagination (◄ ► buttons).
  - `persos` — character roster (numeric ids or sprite-name strings).
  - `customchars` — `0` disables the in-game custom-character editor.
- **Grand Prix options** (`gp`): `difficulty`, `cc`, `mirror`, `cpus[]`,
  `items`, `points[]`. On a multicup these live **per sub-cup** (in each
  `cupPayloads[i].options.gp`), not on the multicup itself.

## Play flow (runtime, `mk.js`)

Play pages emit two globals (see e.g. [map.php](../../php/pages/map.php)):
`cupOpts` (the cup/multicup's own options) and, for multicups, `cupPayloads`
(one entry per sub-cup: `{id, name, mode, prefix?, options?}`).
`isMCups = isCup && NBCIRCUITS > 4`, and `NBCIRCUITS / 4` = number of cups.

Menu screens (all in `mk.js`):

1. mode screen — Grand Prix / VS / Time Trial / Online.
2. player-count, then `selectPlayerScreen` (character grid; cells have stable ids
   `#perso-selector-<name>`, e.g. `#perso-selector-mario`).
3. `selectMapScreen` — **"Choose cup"**. Renders one clickable icon per cup using
   `cupOpts.icons` / `lines` / `pages`. A *single* cup (`!isMCups`) skips straight
   to step 4.
4. `selectRaceScreen` — **"Choose track"**. Shows the 4 tracks of the chosen cup.
   The "Random" button only appears for single cups (`!isMCups`); a multicup
   sub-cup has none.

### `cupOpts` vs per-cup options — the b87fa2e5 regression

When a cup is picked inside a multicup, `selectMapScreen`'s `onclick` calls
`applyMulticupCupOpts(cupIdx)`. The multicup-level `cupOpts` holds the appearance
config (`icons`/`lines`/`pages`); the per-cup GP options live in
`cupPayloads[cupIdx].options.gp`. `applyMulticupCupOpts` must therefore **overlay
only `cupOpts.gp`**, not replace `cupOpts` wholesale — the original bug
(`cupOpts = cupPayloads[cupIdx].options`) wiped the appearance config, so pressing
**Back** from "Choose track" re-rendered every cup on one page with default icons.
Fixed in commit `b45c9541`.

## Tests

[tests/multicup.spec.ts](../../tests/multicup.spec.ts) builds a real multicup from
scratch and plays it; helpers live in
[tests/helpers/mkpc.ts](../../tests/helpers/mkpc.ts) (`createCircuit(s)`,
`createCup`, `createMulticup`, menu-navigation + cup-screen readers). Notes:

- The suite is `mode: 'serial'` so the fixture is built **once** — under
  `fullyParallel`, `beforeAll` runs per worker and the extra circuit creations
  trip the cooldown.
- Because of the same cooldown, re-running locally within ~60s can fail in
  `createCircuit` with a clear message; wait a minute or run against a fresh DB
  (CI uses a clean DB, so it never hits this).
- Run with `BASE_URL=http://127.0.0.1:8081 npx playwright test multicup` (this
  checkout's port; see [CLAUDE.local.md](../../CLAUDE.local.md)).

### Future coverage (per the broader test-plan idea)

The matrix worth filling out: 3 creation kinds (circuit / cup / multicup) × 2
families (circuit / arena) × 2 editors (simple / complete), each with
create/edit/delete, the game modes (VS, Time Trial, GP…), collaboration,
challenges, and online play. `mkpc.ts` is the seam to grow these helpers
(arena/`battle` creation, the `saveMap.php` complete path, edit via `id=`/`nid=`,
delete via the `suppr*.php` endpoints).
