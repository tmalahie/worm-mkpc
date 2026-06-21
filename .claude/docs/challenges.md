# Challenges

A **challenge** is an optional objective attached to a track (or cup/multi-cup): "finish 1st", "complete in under 1:30", "destroy all crates", "reach the gold cup without drifting", etc. Players pick a challenge, the game enforces its rules, and completing it awards leaderboard points (`pts_challenge`) and can unlock character rewards. Think MKDS mission mode.

A challenge is **one `goal` + a list of `constraints`** (see [Data JSON](#the-data-json)). The goal triggers success; constraints must all hold throughout.

Two layers to keep straight:
- **Server-side** (PHP + MariaDB): authoring, moderation, persistence, leaderboards, rewards.
- **Game-side** (`scripts/mk.js`): evaluating rules live during a race and reporting success.

There is also a separate hardcoded **Advent calendar** challenge system in [php/includes/advent-challenges.php](../../php/includes/advent-challenges.php) — unrelated to the DB-backed system below; don't conflate them.

---

## Data model (MariaDB)

Schema lives in [docker/php/scripts/setup.sql](../../docker/php/scripts/setup.sql). Core tables:

| Table | Role |
|---|---|
| `mkchallenges` | The challenge itself: `id`, `clist`, `name`, `difficulty` (0–4), `data` (JSON goal+constraints), `status` (enum, see lifecycle), `validation` (JSON moderation feedback), `avgrating`/`nbratings`, `date`. |
| `mkclrace` | **The join point.** Groups all challenges of one track/cup and records ownership. `mkchallenges.clist → mkclrace.id`. Columns: `type` (`''`/`arenes`/`circuits`/`mkcircuits`/`mkcups`/`mkmcups`), `circuit` (id in that table; UNIQUE on `type,circuit`), `identifiant`..`identifiant4` (the creator's 4-part fingerprint = ownership). `type=''` means "not yet associated with a track". |
| `mkclwin` | Completions. `(challenge, player)` unique, plus `creator` (1 = the author's own "proof" completion — excluded from public winner lists, ratings, and reward eligibility), `date`, `rating` (1–5, 0=none). |
| `mkcltry` | Attempt log — one row per started-but-not-yet-won attempt. |
| `mkclrewards` | A character-unlock reward: `id`, `clist`, `charid`. |
| `mkclrewardchs` | Which challenges a reward requires — composite PK `(reward, challenge)`. Earn the reward by completing **all** of them. |
| `mkclrewarded` | Reward grants: `(player, reward)` unique. |
| `mkclvalidations` | Moderation audit log — one row per accept/reject decision. |
| `mkclorder` | Manual per-track display order. |
| `mkclbans` | Users banned from publishing challenges. |
| `mkjoueurs.pts_challenge` | Per-player challenge leaderboard score. |

`mkclrecheck` is an **orphan table** with no code references (likely an external cron) — ignore it.

**Relationship in one sentence:** a challenge (`mkchallenges`) belongs to a clist (`mkclrace`) which both ties it to a track (`type`+`circuit`) and identifies its owner (`identifiant*`); completions are `mkclwin` rows; character rewards are defined per-clist (`mkclrewards` + `mkclrewardchs`) and granted into `mkclrewarded`.

---

## The `data` JSON

Stored in `mkchallenges.data`, built in [challengeEdit.php](../../php/pages/challengeEdit.php) and parsed by `getChallengeDescription`/`mergeChallengeRules` in [utils-challenges.php](../../php/includes/utils-challenges.php):

```json
{
  "goal":        { "type": "finish_circuit_first" },
  "constraints": [ { "type": "no_drift" }, { "type": "cc", "value": 150 } ]
}
```

- **`goal`** — exactly one "main" rule. Its `verify` category (see runtime) decides *when* the whole challenge is evaluated.
- **`constraints`** — array of additional rules that must all hold. A default `cc:150` constraint is auto-appended at runtime if none is present.
- **Difficulty is NOT in `data`** — it's the separate `difficulty` column (0–4, indexing `getChallengeDifficulties()` and `getChallengeRewards()` = `[1,2,5,10,20]` points).

The rule catalog is `$clRulesByType` in [utils-challenges.php](../../php/includes/utils-challenges.php) (grouped `main`/`basic`/`extra`/`setup`), flattened into `$clRules`. Each rule entry carries `description`/`description_lambda` (localized text), `parser`/`formatter`, `scope`, `course` (valid game modes), `autoset` (preselect race settings), etc.

---

## Lifecycle (status state machine)

`mkchallenges.status` enum. Transitions live in [php/api/challengeUpdateStatus.php](../../php/api/challengeUpdateStatus.php), [challengeModerate.php](../../php/api/challengeModerate.php), [challengeRemoderate.php](../../php/api/challengeRemoderate.php), and helpers in [utils-challenges.php](../../php/includes/utils-challenges.php).

```
pending_completion ──(author beats own challenge)──▶ pending_publication
       ▲                                                    │
       │ (reject / revert)                  (author submits)│
       │                                                    ▼
       └──────────────── pending_moderation ◀───────────────┘
                              │   ▲
              (validator      │   │ (validator re-moderates,
               accepts)       ▼   │  subtracts awarded points)
                           active ┘

  any ──(delete)──▶ deleted   (soft if it has real winners, else hard DELETE)
```

- **`pending_completion`** — just created (default status). Author must beat it themselves to prove it's possible. Their win is recorded with `creator=1` and bumps status to `pending_publication`. Full goal/data edits are only allowed in this state (or by a moderator).
- **`pending_publication`** — proven, awaiting author's decision to submit. Only `name`/`difficulty` editable now.
- **`pending_moderation`** — submitted. Requires the clist to be associated with a track (else `pending_circuit` error) and the author not banned (`mkclbans`). **Shortcut:** a publisher with the `clvalidator` right skips moderation straight to `active`.
- **`active`** — published & playable; awards `pts_challenge` to all winners on activation.
- **`deleted`** — soft-delete (kept for history when it has non-creator winners), else hard-deleted.

**Permissions:** ownership = the 4 `identifiant*` matching on `mkclrace` (enforced in `getChallenge`/`getClRace`). Moderation requires the `clvalidator` right.

---

## Server-side key files

- **[php/includes/utils-challenges.php](../../php/includes/utils-challenges.php)** — the core. Rule catalog (`$clRulesByType`/`$clRules`), `listChallenges`, `getChallengeDetails`, `getChallenge`/`getClRace`, `getRuleDescription`/`getChallengeDescription`, `activateChallenge`, `updateChallengeDifficulty`, `resetChallengeCompletion`, `challengeAutoSet`, `getRewardedPlayers`, time/position helpers.
- **[php/includes/challenge-consts.php](../../php/includes/challenge-consts.php)** — difficulty labels, colors, and `getChallengeRewards()` = `[1,2,5,10,20]`.
- **[php/includes/creation-challenges.php](../../php/includes/creation-challenges.php)** — attach challenges to a track view: `listCircuitChallenges` (resolve `mkclrace` by type+circuit → `listChallenges`), `addCircuitChallenges`, `listClRewards`, `addClChallenges` (`?cl=` param). NB: these functions are duplicated at the top of [challenges.php](../../php/pages/challenges.php).
- **[php/includes/challenge-cldata.php](../../php/includes/challenge-cldata.php)** — resolves the current track context from GET params; builds the JS rule catalog for the editor; `getChallengeRulesByType` splits a saved challenge into main/basic/extra/setup.
- **[php/includes/challenge-associate.php](../../php/includes/challenge-associate.php)** — `challengeAssociate()`: set `mkclrace.type`+`circuit` for an owned clist.
- **[php/includes/editor-challenges.php](../../php/includes/editor-challenges.php)** — `getEditorCircuitChallenges($table,$circuitId)`: minimal `[{id,name,description}]` list for the track editor's challenge-override picker (see [Challenge overrides](#challenge-overrides-track-editor)).
- **[php/includes/challengeTry.php](../../php/includes/challengeTry.php)** — record an attempt (`mkcltry`), set autoset cookies, redirect.
- **Pages**: [challengeEdit.php](../../php/pages/challengeEdit.php) (create/edit), [challenges.php](../../php/pages/challenges.php) (per-track list UI), [challengesList.php](../../php/pages/challengesList.php) (moderation queue / top-rated / by-author), [challengeDetails.php](../../php/pages/challengeDetails.php) (moderation result to author), [challengeRanking.php](../../php/pages/challengeRanking.php) (leaderboard), [challengeReward*.php](../../php/pages/) (character rewards), [challengeOrder.php](../../php/pages/challengeOrder.php), [challengeZone.php](../../php/pages/challengeZone.php) (zone picker for `reach_zone`), [challengeDel.php](../../php/pages/challengeDel.php), [challengesBan.php](../../php/pages/challengesBan.php), [challengeRejections.php](../../php/pages/challengeRejections.php), [challengeReco.php](../../php/pages/challengeReco.php).
- **APIs** ([php/api/](../../php/api/)): `challengeModerate` (accept/reject), `challengeRemoderate` (un-publish), `challengeSucceeded` (record completion + award points/rewards), `challengeRate`, `challengeTry`, `challengeUpdateStatus` (the state machine).

---

## Game-side (runtime, `scripts/mk.js`)

### State globals
- **`challenges`** (`{mcup, cup, track}`) — server-injected catalog, keyed by scope then track/cup id: `challenges[type][cid].list` is the array of challenge objects. **Keyed by `getMapId(oMap)`** = `oMap.id` in `simplified` mode (built-in tracks) else `oMap.map` (custom tracks).
- **`clSelected`** — the single challenge the player explicitly chose (or `undefined` when playing freely).
- **`challengesForCircuit`** — the current circuit's active challenges bucketed by [verify category](#verify-categories).
- **`clLocalVars`** — per-race transient counters/flags (reset every race). `isSetup` flags that a setup rule mutated the world.
- **`clRuleVars[challengeId][ruleType]`** — persistent per-challenge rule state (survives across circuits in a GP; cumulative counters live here).
- **`clGlobalVars`** — cross-circuit session state (e.g. `nbcircuits`).
- **`clHud`** — active on-screen HUD counter widgets.

### `challengeRules`
A dictionary keyed by rule type. Each entry may define: `verify` (trigger category), `success(scope,ruleVars,challenge)` (returns true=passed / false=failed / falsy=pending), `initRuleVars`, `initLocalVars`, `initSelected` (HUD + world setup, **selected challenge only**), `preinitSelected` (rewrite map payload before build), `post_success`, `next_circuit` (cross-circuit event), `reset_on_fail`, `is_tt_compatible`. `goal` is `chRules[0]`; constraints follow.

### Verify categories
`challengesForCircuit` keys, each evaluated by `challengeCheck(verifType, events)` at a specific trigger:
- **`end_game`** — end of each race (race-result goals: position, points, finish).
- **`end_gp`** — end of a whole cup.
- **`each_frame`** — every frame (zone/survival goals + all constraint rules without an explicit `verify`).
- **`each_hit`** / **`each_kill`** / **`each_item`** / **`each_coin`** / **`each_decor_hit`** — on the corresponding gameplay event.
- **`end_lap`** — on lap completion.

### Lifecycle during a game
1. **Populate** — `addCreationChallenges(type, cid)` reads `challenges[type][cid].list`, skips already-succeeded (and **override** challenges unless explicitly selected), and pushes each into `challengesForCircuit[goal.verify]`, initializing rule vars.
2. **Init** — `reinitLocalVars` resets transient state; `initSelected`/`preinitSelected` run only for `clSelected`.
3. **Per-frame** — the selected challenge's constraints are checked; a definitive failure calls `challengeHandleFail()`. Then `challengeCheck("each_frame")` runs.
4. **Verify** — `challengeCheck` calls `challengeRulesSatisfied`; on full success calls `challengeSucceeded`; on failure drops the challenge for that race. When `isSetup` is true, only `clSelected` is evaluated (setup mutations would unfairly affect passive challenges).
5. **Report** — `challengeSucceeded` advances `pending_completion`→`pending_publication`, and for a genuine first completion POSTs to `challengeSucceeded.php` (which awards points + computes reward unlocks).

### `clSelected` vs passive challenges
Only the **selected** challenge gets HUD widgets, world setup (`initSelected`/`preinitSelected`), and per-frame fail detection. **Passive** challenges (every other one in the bucket) are silently verified in the background — they can succeed but never trigger a visible failure.

---

## Challenge overrides (track editor)

A track author can attach a per-challenge **override** in the editor so a track plays differently for a specific challenge (lock the player in a small area, add boss CPUs, swap items…). This reuses the **lap-override** machinery — see [editor.md](editor.md) and [track-data-model.md](track-data-model.md) for the override data model.

- **Editor**: in [scripts/editor.js](../../scripts/editor.js), the override popup has a "Challenge" trigger type alongside Lap/Zone/Time. The picker is fed by `circuitChallenges` (from `getEditorCircuitChallenges`, injected by [draw.php](../../php/pages/draw.php)/[course.php](../../php/pages/course.php)). One override per challenge (deduped). The override stores `meta.challenge = <challengeId>`.
- **Renderer**: [php/includes/mk/map.php](../../php/includes/mk/map.php) and [battle.php](../../php/includes/mk/battle.php) flatten `meta.challenge` to a top-level `challenge` field on the lap-override entry.
- **Runtime** (`initMap` in mk.js): a challenge override whose id matches `clSelected.id` is pushed into `oMap.conditionOverrides` (same bucket as zone/time overrides) and treated as an **always-on** condition (`shouldTriggerOverride` returns true for it, never untriggers). Karts are pre-seeded with the matching override id in `conditionOverrides` so it applies from frame 0. Precedence follows editor array order: **lap → conditions (challenge + zone/time interleaved)**, later wins.
- **Anti-cheat**: when a challenge has an override, it's flagged `isOverride` and `addCreationChallenges` refuses to verify it unless it's the *explicitly selected* challenge — so players can't satisfy the (easier, un-overridden) requirements while just playing the track normally.

---

## Adding a new challenge rule type

1. **Server**: add an entry to `$clRulesByType` in [utils-challenges.php](../../php/includes/utils-challenges.php) under the right class (`main` = a goal, or `basic`/`extra`/`setup` = a constraint). Provide `description`/`description_lambda` (bilingual), `course` (valid modes), and `parser`/`formatter` if it has parameters. Add `autoset` if it should preselect race settings.
2. **Runtime**: add a matching entry to `challengeRules` in [scripts/mk.js](../../scripts/mk.js) with the correct `verify` category and a `success` predicate (+ `initRuleVars`/`initLocalVars`/`initSelected` as needed). Remember `success` returns `true`/`false`/falsy.
3. Keep the type string identical on both sides — it's the contract between `data.goal.type`/`constraints[].type` and `challengeRules`/`$clRules`.
4. If it needs setup that mutates the world or HUD, implement `initSelected`/`preinitSelected` and be aware it sets `clLocalVars.isSetup`, which restricts verification to the selected challenge.

---

## Gotchas

- **`getMapId(oMap)` keying**: `challenges` is keyed by `oMap.id` (built-in/`simplified`) or `oMap.map` (custom). They coincide for custom tracks (the only ones with editor overrides), but use `getMapId(oMap)` when in doubt.
- **`creator=1` `mkclwin` rows** are the author's proof-of-possibility — exclude them from public winner lists, ratings, and reward eligibility.
- **Difficulty is a column, not in `data`.**
- **Re-moderation subtracts already-awarded points** — don't double-count.
- **Multiplayer/cheating short-circuits verification** — `challengeCheck` bails when `clLocalVars.cheated` or more than one human player.
- **Duplicate code**: `creation-challenges.php`'s helpers are mirrored at the top of `challenges.php`.
