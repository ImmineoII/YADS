#!/usr/bin/env bash
# PostToolUse hook (Edit|Write): runs the edit checks of .project/facts/checks.tsv for the edited file. The project
# checks (the type check) wait for the commit when the commit check is active, and run here too when it is not.
# Exit 0 without output: every check passed, or there was nothing to check. Exit 2: a check failed, and the report is on
# stderr: Claude does not see plain output of a PostToolUse hook that exits 0. The edit stays, it is already made.
# Registered by the plugin's hooks.json.
# The table and its rules live in checks-table.sh, shared with check-files.sh (after a patch) and check-commit.sh.
set -uo pipefail

HOOKS="$(dirname "${BASH_SOURCE[0]}")"
source "$HOOKS/hook-input.sh"
source "$HOOKS/checks-table.sh"

FILE="$(read_tool_input file_path)"
is_typescript "$FILE" || exit 0

ROOT="$(checks_root "$(dirname "$FILE")")" || exit 0

# The root is physical, so the file's folder is resolved too: a project opened through a symlink still matches.
REL="$(cd "$(dirname "$FILE")" 2>/dev/null && pwd -P)/$(basename "$FILE")"; REL="${REL#"$ROOT/"}"

CHECKS_FOCUS="$REL"
if commit_check_active "$ROOT"; then CHECKS_WHEN=edit; else CHECKS_WHEN=edit-and-project; fi
CHECKS_SKIP_MISSING=yes

# A file rather than $(…): run_checks must run in this shell for CHECKS_FAILED to be set here.
REPORT="$(mktemp)" || exit 0
trap 'rm -f "$REPORT"' EXIT
run_checks "$ROOT" "+$REL" >"$REPORT" 2>&1
(( ${#CHECKS_FAILED[@]} )) || exit 0
cat "$REPORT" >&2
exit 2
