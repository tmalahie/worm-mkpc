#!/usr/bin/env bash
# on_create hook. Runs inside the slot's worktree (cwd = worktree root) when the
# slot is bound/created (worm init, clone, universe add) and on worm switch.
# Env: WORM_PROJECT_ROOT, WORM_SLOT, WORM_SLOT_INDEX (0-based), WORM_BRANCH, WORM_WORKTREE.
set -euo pipefail

# NAME / CONTAINER_NAME / PORT are declared in config.json's `env` block; worm
# renders them into .env.worm (per slot) BEFORE this hook runs. Just source it.
source "$PWD/.env.worm"

SCRIPTS="$WORM_PROJECT_ROOT/.worm/scripts"

# Render the per-slot docker-compose.override.yml from the template. The shared
# upload dirs live in the worm profile — WORM_PROFILE points there (honours WORM_HOME).
worm template render "$SCRIPTS/docker-compose.override.template.yml" \
    NAME="$NAME" CONTAINER_NAME="$CONTAINER_NAME" PORT="$PORT" \
    UPLOADS_ROOT="$WORM_PROFILE/shared-uploads" \
    > "$PWD/docker-compose.override.yml"
echo "  wrote docker-compose.override.yml  (name=$NAME, port=$PORT)"

# Render CLAUDE.local.md only for non-default slots (slot 0 uses the upstream defaults).
if [ "$WORM_SLOT_INDEX" -ne 0 ]; then
    worm template render "$SCRIPTS/CLAUDE.local.md.template" \
        NAME="$NAME" CONTAINER_NAME="$CONTAINER_NAME" PORT="$PORT" \
        > "$PWD/CLAUDE.local.md"
    echo "  wrote CLAUDE.local.md"
fi

# (Claude history is now shared across slots by the `shareHistory` worm recipe,
# not here — see ~/.worm/projects/mkpc/config.json.)

# Install Node deps if missing or if the lockfile is newer.
if [ ! -d node_modules ] || [ package-lock.json -nt node_modules ]; then
    echo "  installing node dependencies…"
    npm install --no-audit --no-fund
fi
