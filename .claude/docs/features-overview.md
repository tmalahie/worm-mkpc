# MKPC — Feature dimensions (review checklist)

MKPC has many orthogonal modes. Most regressions are changes that are **correct in the default case but wrong in one mode** — e.g. a guard that works in a race but breaks in battle. When reviewing or implementing any change to game logic, walk these axes and ask: *"does this still hold in every applicable mode?"*

Each axis lists the **controlling global(s)/function(s)** to grep for. The global *names* are the stable part — line numbers drift, so search by name. To see how existing code handles an axis, grep the controlling global and read the surrounding branches.

> **Read the enclosing control flow, not just the grep hit.** Many kart fields are initialized inside mode-gated blocks (`if (course != "BB") { … }`), so a field can be `undefined` in another mode. A grep snippet shows the assignment but hides the guard above it. See the worked example at the bottom.

## The axes

1. **Game mode — `course`** (`"GP"` Grand Prix, `"CM"` time trial / contre-la-montre, `"VS"` versus, `"BB"` battle; `""` = menus). Also `isBattle` (battle vs race) and `timeTrialMode()` (true for `"CM"` and online time-trial). Battle has no laps, uses balloon/elimination instead — lap-based logic must special-case it. → `challenges.md`, `cups-and-multicups.md`

2. **Network — local vs online.** `isOnline` (`page == "OL"`). Spectator: `onlineSpectatorId` (truthy = watching, controls no kart). Online branches on input/sync, music, score saving, CPU presence.

3. **Track source — official vs user-custom.** `simplified` / `complete` flags (injected by PHP); custom tracks carry custom decor/offroad/override data, built-ins don't. → `track-data-model.md`, `editor.md`

4. **Organization — single track vs cup vs multicup.** `isCup`, `isMCups` (`isCup && NBCIRCUITS > 4`), `isSingle`. Gates menu flow, scoring scope, leaderboard/URL params. → `cups-and-multicups.md`

5. **Challenges.** `clSelected` (the chosen challenge: `{id, name, data:{goal, constraints}}`, from `fInfos.cl`); challenge-scoped track overrides keyed by `clSelected.id`. → `challenges.md`

6. **Players & karts.** Human vs CPU: `kartIsPlayer(kart)` / `kart.cpu`. Multiple local humans (splitscreen) → multiple viewports. Remote humans carry `kart.nick`. Teams: `iTeamPlay` / `selectedTeams`, team index `kart.team` (`-1` = FFA), friendly fire. Eliminated/finished karts: `kart.loose` (battle "out" is `!loose`, **not** a lap check).

7. **Race configuration.** Laps: `oMap.tours` (total) and `kart.tours` (current — **undefined in battle**). Mirror: `bSelectedMirror` (flips X at render; new visuals must survive it). Double items: `oDoubleItemsEnabled` (`arme` + `stash`). Speed class (CC), item distribution, points distribution — all configurable/overridable per GP or online options.

8. **Session type — live vs replay vs ghost.** `willReplay` (recorded playback, no live input); time-trial ghost data. Input/HUD/end-screen all branch on these.

## Worked example — why this checklist exists

A boomerang give-back guard was written as:

```js
if (key && owner.tours <= oMap.tours) {   // intent: don't give back to a kart that finished the race
```

Correct for races. But in **battle** (`course == "BB"`), `kart.tours` is never initialized — its assignment lives inside an `if (course != "BB")` block — so `owner.tours` is `undefined`, `undefined <= oMap.tours` is `false`, and the boomerang **never returned to its owner in battle**. A pure-race change silently broke battle mode.

The fix matched the established idiom (other item-grant checks special-case battle with `course == "BB"` or `isBattle ? !kart.loose : …`):

```js
if (key && (course == "BB" || owner.tours <= oMap.tours)) {
```

**Lesson:** before relying on a kart field in a guard, confirm it's set in *every* mode the code path runs in, and follow the existing `course == "BB"` / `isBattle` branching conventions rather than assuming the default case generalizes.
