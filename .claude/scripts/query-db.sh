#!/usr/bin/env bash
# Runs a SQL query against the local DEV MariaDB. Unlike a hypothetical
# query-prod-db.sh, this is NOT read-only — the dev DB is local and disposable.
# Usage: query-db.sh "<sql>"
#
# Credentials are hardcoded (local Docker-only DB, no secrets):
#   host=127.0.0.1 port=8306 user=mkpc_user pass=mkpc_pwd db=mkpc
#
# Example queries:
#   SELECT ID, nom, auteur FROM circuits WHERE ID = 123;
#   SELECT id, player, challenge FROM mkclwin WHERE player = 456;

set -euo pipefail

QUERY="${1:?Usage: $0 <query_string>}"

mysql --csv \
  -h 127.0.0.1 -P 8306 -u mkpc_user -pmkpc_pwd mkpc -e "$QUERY"
