# Querying the MKPC (local) DB

- Usage: `./scripts/query-db.sh "<sql>"` — query the local dev DB (mariadb)

# Schema overview

## Core content (tracks & arenas)

- **circuits** — user-created tracks; stores metadata (name, author, ratings, scores). Row per track. Schema: see `circuits_data.id` → blob lookup.
- **circuits_data** — track payload storage (BLOB); keyed by `circuits.ID`.
- **arenes** — legacy arenas (similar to circuits); older format, still used.
- **arenes_data** — arena payload (BLOB).
- **mkcircuits** — another track table variant; `type` (bit), `map` (tinyint), `laps` (tinyint).
- **mkcups** — 4-track cups; references `circuit0` / `circuit1` / `circuit2` / `circuit3` by ID. Stores `mode` (1=normal, other TBD), ratings, scores. `options` JSON.
- **mkmcups** — multicups (collections of cups). `mode` int (differs from cup), `options` JSON for settings. Linked to cups via **mkmcups_tracks** join (ordered by `ordering` tinyint).
- **mkmcups_tracks** — orders cups within a multicup; `mcup` → `cup` with position.

## Game content & customization

- **mkchars** — playable characters; stores sprites, stats (speed/acceleration/handling/mass). `identifiant` (user ID) is author. Ratings + playcount.
- **mkdecors** — track decorations (objects); `type` disambiguates (e.g. "bush", "pipe"). `extra_parent_id` allows nesting. `options` JSON.
- **mkbgs** — background images; `identifiant` author. Linked to layer sprites via **mkbglayers**.
- **mkbglayers** — BG layer ordering/rendering; `bg` → `mkbgs.id`, `filename` (sprite ref), `url` external link, `ordering` for z-order.
- **mkoffroads** — offroad terrain profiles; `profile` JSON (likely terrain/grip config). Per-user with `identifiant`.

## Players & accounts

- **mkprofiles** — user account data: avatar, nick_color, email, country, birthdate, profile description. `identifiant` (primary user ID).
- **mkjoueurs** — in-game player entity (nickname, code, character choice, online flag, banned flag). Linked to account implicitly. `pts_vs` / `pts_battle` / `pts_challenge` rank points by mode.
- **mkpersosel** — character selection per-player (2 char slots); `perso1` / `perso2` are `mkchars.id`.
- **mkconnectes** — online player list (temporary, memory-backed state).

## Game state & runtime (MEMORY tables)

- **mkplayers** — live player physics state in an active race: position (x/y/z), velocity, rotation, drift, item inventory (`arme` / `stash`), lap count (`tours` / `demitours`), balloon count, item counts (mushroom/star/shell/etc), rank (`place`), AI point, points, final time. Keyed by `id` (player). Row = player in a race.
- **items** — active item-box state in a race: `course` (race ID), `type` (item kind), `holder` (player ID), binary `data` payload, versioning (`updated_at` / `updated_by`).
- **mkchatvoc** / **mkchatvocpeer** — WebRTC voice chat peers and signals (ephemeral).
- **mariokart** — race result snapshot: player `id`, map, time (ms), cup, mode, results link.

## Timing & leaderboards

- **mkgametime** — personal best times; `player` → `identifiant` (track ID) → `time` (ms). Primary key on both.
- **mkgametimehist** — time history (immutable log); tracks improvement/decline over time.
- **mkghosts** — ghost replay metadata: player + track + character, time, lap-time breakdown. `type` disambiguates track source (circuits vs mkcircuits). `class` likely difficulty tier.
- **mkghostsdata** — ghost replay blob; keyed by `mkghosts.id`.

## Challenges (user-created goals)

- **mkchallenges** — challenge definitions: name, difficulty, goal+constraints JSON (`data`), rating, status enum (pending_completion → pending_publication → pending_moderation → active / deleted). `clist` groups into challenge lists.
- **mkclrace** — maps challenges to playable races; `type` enum (arenes/circuits/mkcircuits/mkcups/mkmcups), `circuit` (target ID), reverse lookup by identifiant quad.
- **mkclwin** — challenge completions; `player` → `challenge` with `creator` flag + win date. Composite unique.
- **mkclorder** — challenge ordering within a clist; `position`.
- **mkclrewards** — reward catalog (character unlock); keyed by `clist` + `charid`.
- **mkclrewardchs** — links rewards to challenges that grant them.
- **mkclrewarded** — unlocked rewards per player; composite unique on `player` + `reward`.
- **mkclvalidations** — challenge rating log; validator + accepted flag + feedback text.
- **mkclbans** — disqualified challenge lists (admin action); `link` + reason.
- **mkclrecheck** — queue for re-validation.

## Community & social

- **mkmessages** — forum/topic posts; `topic` → thread, `auteur` → poster. FULLTEXT on message body. Composite PK (topic, id).
- **mkcomments** — track comments; `circuit` → track, `type` disambiguates (arenes/circuits/mkcircuits/mkcups/mkmcups).
- **mknotes** / **marks** / **mkavis** — track ratings; player vote per track. Composite unique.
- **mkchats** — private messages; `sender` → `receiver`, `seen` flag. Indexed for unseen notifications.
- **mkchat** — in-game chat during a race; `course` → race, `auteur` → sender.
- **mkfollowers** — topics/tracks subscribed by user.
- **mkfollowusers** — user follows; follow date tracked.
- **mkignores** — muted players; ignore pair.

## Moderation, administration & content control

- **mkbans** — player account ban; `msg` (reason), `ban_date`, `end_date` (temp ban).
- **mkmuted** — player chat mute; `end_date`.
- **mkbadwords** — profanity filter; `action` enum (none/block/mute).
- **mkbadmsglog** — flagged message audit; player + course + chat + code (violation type).
- **mknews** / **mknewscoms** — site news + comments. Status enum (pending/accepted/rejected).
- **mknewsdraft** — author draft (temp).
- **mknewsread** — last-read timestamp per user.
- **mkawards** / **mkawarded** — achievement system; awards with notification messages, per-user grant.
- **mkcollablinks** — collab share links for editable content (tracks/chars/decors/etc); secret token, grant rights JSON.

## Logging & analytics

- **mkgamecrash** — JavaScript crash reports; stack trace + referrer. Indexed by player + date.
- **mkanalytics** — event log; `event` name + metadata JSON. Indexed by event + date.
- **mklogs** — admin action log; `log` (action type).
- **mkmmlogs** — match-making traces; `ctx` (context), `message`.
- **mkmatches** — race result history; player rank per race. Indexed by date/player/course.
- **mkcooldownhist** — track creation rate-limit audit; tracks when user last submitted (per type).

## User tracking & infrastructure

- **mkips** — player IP addresses (quad); deduped by player + IP.
- **ip_bans** — IP-level bans.
- **mkipcountry** — IP → country cache (reverse geocode).
- **mkbrowsers** — player user-agent tracking.
- **mkinvitations** — player-to-player invites (race/battle); response status, message.
- **mkidentifiants** — per-user quotas/settings (file limit, upload size, cooldown override flag).
- **mkcountries** — country reference (id, code, name_fr/en, ordering).

## Other utilities

- **mkgamedata** — race statistics (aRaceCount, raceCount totals).
- **mkgameoptions** — race rules + public flag.
- **mkgamerank** — race ranking; player points per race.
- **mkgamestates** — race state snapshot + `extra` JSON.
- **mkr** — race split/segment data; `s` (segment), `r` (result type).
- **mka**, **mkb**, **mkc**, **mkd**, **mkd**, **mke**, **mkf**, **mkg**, **mkh**, **mki**, **mkj**, **mko** — single-column (x, y) coordinate tables keyed by circuit. Purpose unclear (checkpoint/collision/decoration placement?).
- **mkp** — circuit piece/segment table (id, piece tinyint).
- **mkpassrecovery** — password reset tokens; expiry-based.
- **mkpersos_bkp** — legacy player character backup.
- **mkprivgame** — private race state; creation + last-used dates.
- **mkpolls** / **mkpollres** — site polls + responses (title/question in FR+EN, type radio/checkbox, over flag).
- **metaitem** — item metadata/settings JSON.

## Gotchas & patterns

- **identifiant quad** (identifiant/2/3/4) — composite user ID used as reverse lookup in many tables (mkprofiles, mkchars, mkdecors, etc). When querying by owner, use all four fields.
- **Data tables** (circuits_data, arenes_data, mkghostsdata) — binary BLOPs; always paired with metadata in the main table keyed by `id`.
- **MEMORY vs InnoDB** — mariokart, items, mkchatvoc* are MEMORY (volatile); mkplayers is MEMORY during races. These are cleared on restart.
- **Type disambiguation** — many tables have a `type` enum to distinguish source (e.g., circuits vs mkcircuits vs arenes). Always filter/check `type` when querying cross-table.
- **Dual ratings** — tracks have `note` (average rating), `nbnotes` (vote count), also `pscore`/`pscore` (popularity/trending scores).
- **Composite keys** — many join tables use composite PKs (e.g., mkcups_tracks, mkpersosel). Use all fields when filtering.
- **Mode field** — cups have `mode` tinyint (1 = normal, others TBD), distinct from race `mode`. Check context.