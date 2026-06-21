# MKPC — Notes for Claude

This is the source for [mkpc.malahieude.net](https://mkpc.malahieude.net), a Mario-Kart-style browser game with a community track editor. PHP backend, vanilla-JS frontend, MariaDB. Setup is in [README.md](README.md).

## Running commands (sandbox & prompt-forcing constructs)

Two PreToolUse hooks enforce how commands run: filesystem-mutating ops and ad-hoc scripts are redirected into the `mkpc-sandbox` docker container, and prompt-forcing constructs (command substitution, shell loops/conditionals, inline interpreters) are denied in favour of allowlistable steps. Each hook's deny message gives the concrete fix; the full rationale, what's exempt, and the trailing ` #bypass-hook` escape hatch (overrides either hook) live in `~/.worm/shared/scripts/command-guidelines.md` — read it when a hook denies a command. The sandbox container is started automatically per slot by worm's `sandbox` recipe (on session start); its compose file lives at `.worm/recipes/sandbox/compose.yml`, and the redirect hook's deny message prints the exact `docker exec`/start command if it's ever down.

## Detailed docs (read on demand)

Keep this file lean. The deeper references below live in [.claude/docs/](.claude/docs/) — read the relevant one when a task touches that area, rather than loading everything up front:

- **[.claude/docs/track-data-model.md](.claude/docs/track-data-model.md)** — the track JSON payload (`map`, `arme`, `decor`, …) and per-lap data (`pMap`/`lMap`, `foreachLMap`). Read when working with track payloads or save/load.
- **[.claude/docs/editor.md](.claude/docs/editor.md)** — `scripts/editor.js`: the `editorTools` lifecycle, context menus/history, and the lap-overrides data model. Read when editing the track editor.
- **[.claude/docs/runtime.md](.claude/docs/runtime.md)** — `scripts/mk.js`: decor behaviors, item boxes, per-frame ticks, rendering. Read when editing game runtime behavior.
- **[.claude/docs/challenges.md](.claude/docs/challenges.md)** — the challenges system: DB schema (`mkchallenges`/`mkclrace`/…), the `data` goal+constraints JSON, status lifecycle, server-side PHP files, runtime `challengeRules`/verify categories in `mk.js`, challenge overrides, and how to add a new rule type. Read when a task touches challenges.
- **[.claude/docs/cups-and-multicups.md](.claude/docs/cups-and-multicups.md)** — the cup/multicup hierarchy (circuits→cups→multicups), DB tables, `mode`/ownership, the save APIs (and the track-creation cooldown), the `cupOpts`/`cupPayloads` runtime model and cup-selection screens, plus the `tests/multicup.spec.ts` e2e suite. Read when a task touches cup/multicup creation, the cup-selection screen, or those tests.
- **[.claude/docs/features-overview.md](.claude/docs/features-overview.md)** — the orthogonal feature dimensions (game modes VS/battle/time-trial/GP, local/online, official/custom tracks, cups/multicups, challenges, teams, mirror, double items, replay/ghost…) with the controlling globals to grep for. Read when reviewing or implementing any game-logic change, to check it holds in every mode.

## Releasing `mk.js`

`scripts/mk.js` is the editable source for the game runtime. `scripts/mk.vNNN.js` files are the minified releases — the active version is referenced in [php/includes/mk/main.php](php/includes/mk/main.php). **Don't generate the next `mk.vNNN.js` file** — the maintainer creates it manually at release time. Just edit `mk.js` and bump nothing.

The same applies to anything served with a version suffix.

## Code style and conventions

- **Tabs for indentation** in JS (no spaces).
- **Mixed English/French identifiers**: For legacy reasons, variable names are sometimes in French. Some examples you'll run into:
  - `arme` = item / weapon (item boxes)
  - `decor` = decoration / track object
  - `horspistes` = off-road
  - `tours` = laps, `demitours` = half-laps
  - `champi` = mushroom, `etoile` = star, `carapace` = shell
  - `traject(oire)` = route / path
  - `objet` = object (item box pickup), `tombe` = falling, `sauts` = jumps
When you're implementing new code, prefer using English names over French names.
- **strings are bilingual** via a `language` global: `language ? "English":"Français"`. Do this for every user-facing string.
- Some translation strings use **gettext** (`po/`) but it's not very practical - only use this function if you're modifying a file that already uses that - otherwise follow the `language ? "English":"Français"` pattern.
- No build step for JS — `mk.js` and `editor.js` are loaded as-is in dev. No bundler, no transpiler, ES5-style code throughout.
- **Prefer self-explanatory code over comments.** Do NOT add comments unless the logic is genuinely non-obvious. Never add comments explaining things related to our chat discussion.

## Tests

Playwright end-to-end tests live in `tests/`. Run with `npx playwright test` (see README). They exercise track editing flows against the dockerized site, so the docker stack needs to be up.

## Things to be careful with

- **Backwards compatibility of saved tracks** is important — existing tracks in the DB must continue to load. When extending an array-based payload format (like `arme`), append fields and keep older shorter forms valid.
- **Don't restructure shared route/polyline data** without considering all consumers. `decorparams.extra.truck.path` is read by buses, movable item boxes, etc.
- **Mirror mode** (`bSelectedMirror`) flips X coordinates at render time — anything you add should keep working when mirrored. Most existing helpers (`posImg`, etc.) already handle this.
- **Consider all feature dimensions when reviewing or changing game logic.** A change that's correct in the default case can silently break another mode (VS / battle / time-trial / GP, local / online, official / custom tracks, cups / multicups, challenges, teams, mirror, double items, replay…). Walk the axes and verify each affected kart field is set in *every* mode the code path runs in — e.g. `kart.tours` is `undefined` in battle. See [.claude/docs/features-overview.md](.claude/docs/features-overview.md).
