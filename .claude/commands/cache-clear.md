You are bumping cache-busting query strings on stylesheet and script tags so browsers fetch the new version of files that changed in this branch.

## Step 1 — Identify changed assets

The user may pass a base ref as `$ARGUMENTS` (a branch name or commit SHA). If `$ARGUMENTS` is empty, default to `origin/master`.

Run `git diff --name-only $BASE...HEAD` (where `$BASE` is the resolved ref) and keep only files matching:
- `*.css`
- `*.js` **but excluding** any file whose basename starts with `mk` (e.g. `mk.js`, `mk.v123.js`, `mkmenus.js`). These are versioned via the `mk.vNNN.js` release file and must not be touched.

If the resulting list is empty, report that there is nothing to do and stop.

## Step 2 — For each changed asset, find every reference

For each file in the list (use its **basename**, e.g. `decor-editor.css`), search the whole repo for `<link …href="…/<basename>(\?reload=\d+)?"` and `<script …src="…/<basename>(\?reload=\d+)?"` references. PHP files under [php/](php/) are the usual location but do not limit the search.

Collect every matching line so you can update them together — the goal is for **all references to a given file to use the same `?reload=` value** after the change.

## Step 3 — Choose the next `?reload=` value

For each changed asset, you need to pick a single new cache-busting suffix and apply it to every reference. The suffix is either:
- nothing at all (no `?reload=` query string), or
- `?reload=N` for some positive integer `N`.

To pick it:

1. Look at the git history of the last 15 days for that file's references. Roughly:
   ```
   git log --since='15 days ago' -p -- <files that reference this asset>
   ```
   or grep the diff output for `<basename>(\?reload=\d+)?` to enumerate the values that have appeared recently (both added and removed lines count — anything a browser may still have cached).
2. Build the set of "recently used" suffixes for this asset, including the **current** suffix on disk.
3. Pick the **first available** suffix that is **not** in that set, scanning in this order:
   - no `?reload=` at all (highest priority — prefer dropping the query string if it hasn't been used recently)
   - `?reload=1`
   - `?reload=2`
   - `?reload=3`
   - … and so on.

Example: if `decor-editor.css` currently appears as `?reload=3` in some files and unsuffixed in others, and the last 15 days of history show `?reload=2` and `?reload=3` having been used, then "no suffix" is unavailable (it's still on disk), `?reload=1` is the first free value — pick it. See commit `26bb377d` for a real instance of this pattern.

## Step 4 — Apply the change

Edit every reference to that asset so it uses the chosen suffix. All references to the same asset must end up identical.

Repeat steps 2–4 for each changed asset.

## Step 5 — Report

Summarize:
- which assets were bumped,
- the suffix chosen for each,
- the files that were edited.

Do **not** commit the changes — leave them staged for the user to review.
