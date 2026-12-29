#!/usr/bin/env bash
# SessionStart hook, for the plugin install:
#   - exports YADS_PLUGIN_ROOT to the session's shell commands (subagents included), so a project's copy of
#     project-info.sh reads the layer-skill contract from the plugin that is installed now;
#   - says in one line when the scripts a project holds a copy of differ from the plugin's. Claude reads this output.
# Registered by the plugin's hooks.json. Never fails a session.
set -uo pipefail

ROOT="${CLAUDE_PLUGIN_ROOT:-}"
[[ -n "$ROOT" && -d "$ROOT" ]] || exit 0
[[ -z "${CLAUDE_ENV_FILE:-}" ]] || printf 'export YADS_PLUGIN_ROOT=%q\n' "$ROOT" >>"$CLAUDE_ENV_FILE"

# Only a project set up with YADS holds copies.
PROJECT="${CLAUDE_PROJECT_DIR:-$PWD}"
[[ -d "$PROJECT/.project/facts" ]] || exit 0
OUTDATED=""
for FILE in scripts/project-info.sh scripts/main-checkout.sh scripts/check-commit.sh hooks/checks-table.sh; do
  [[ -f "$PROJECT/.claude/$FILE" ]] || continue
  cmp -s -- "$ROOT/$FILE" "$PROJECT/.claude/$FILE" || OUTDATED+="${OUTDATED:+, }.claude/$FILE"
done
[[ -z "$OUTDATED" ]] || echo "yads: these files differ from the installed plugin's: $OUTDATED. Tell the user once that /yads:project-init updates them."
exit 0
