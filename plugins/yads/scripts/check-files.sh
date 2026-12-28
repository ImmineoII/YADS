#!/usr/bin/env bash
# Runs every check of .project/facts/checks.tsv, those of an edit and those of a commit, for the files a patch changed,
# after `git apply <patch>` (with the function the Edit|Write hook uses, so the two cannot drift), then shows
# `git diff --stat` of those files, taken after the checks so `eslint --fix` changes are in it, new files included.
# Run it, like `git apply`, from the repository root: below the root, git apply changes only that folder's files.
# The table's commands run only for the repository the caller vouches for: --trust <expected-root>, the root the
# caller already knows it works in (for Claude, the session's project directory written out literally, never a
# value read back from this script), or else CLAUDE_PROJECT_DIR naming this repository. Both are compared with
# the current root by physical path and git common dir (a worktree of the same repository matches) before
# checks.tsv is read. Claude Code sets CLAUDE_PROJECT_DIR for hooks but not in its Bash tool, so in a session the
# flow is --trust <project directory>. A file reached through a symlink is skipped and named, never checked.
#   check-files.sh --trust <expected-root> --patch <patch>
#   check-files.sh --patch <patch>      (CLAUDE_PROJECT_DIR set to this repository)
#   check-files.sh --help
# Exit codes: 0 every check passed
#             1 usage error, not at the root, not the expected or session repository, or an unreadable patch
#             2 git failed while marking new files or showing the diff stat
#             3 a check failed (its [checks] FAILED line names it; the diff stat is still shown)
# Environment: CLAUDE_PROJECT_DIR, the session's project.
set -uo pipefail

EX_ERROR=1
EX_GIT=2
EX_CHECK_FAILED=3

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$HERE/../hooks/checks-table.sh"
source "$HERE/../hooks/patch-paths.sh"

die() { printf 'check-files: %s\n' "$2" >&2; exit "$1"; }

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }

# Patch paths are file names, never patterns: a `*` or `?` in one must not match its neighbours.
literal_git() { git --literal-pathspecs "$@"; }

# True when two folders belong to the same repository: the same shared git folder, by physical path.
same_repository() {
  local left right
  left="$(git_common_dir "$1")" && right="$(git_common_dir "$2")" && [[ -n "$left" && "$left" == "$right" ]]
}

PATCH="" EXPECTED=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --patch) [[ $# -ge 2 ]] || die "$EX_ERROR" "--patch needs a file"; PATCH="$2"; shift ;;
    --trust)
      [[ $# -ge 2 && -n "$2" && "$2" != -* ]] || die "$EX_ERROR" "--trust needs the expected repository root"
      EXPECTED="$2"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) usage >&2; die "$EX_ERROR" "unknown argument: $1" ;;
  esac
  shift
done
[[ -n "$PATCH" ]] || { usage >&2; die "$EX_ERROR" "--patch <patch> is required"; }
[[ -f "$PATCH" ]] || die "$EX_ERROR" "no such patch file: $PATCH"
PATCH="$(cd "$(dirname "$PATCH")" && pwd -P)/$(basename "$PATCH")"

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || die "$EX_ERROR" "not inside a git repository"
ROOT="$(cd "$ROOT" && pwd -P)" || die "$EX_ERROR" "cannot enter $ROOT"
[[ "$(pwd -P)" == "$ROOT" ]] \
  || die "$EX_ERROR" "run it from the repository root ($ROOT), where git apply must run too: below the root, git apply changes only that folder's files"
if [[ -n "$EXPECTED" ]]; then
  EXPECTED_ROOT="$(cd -P -- "$EXPECTED" 2>/dev/null && pwd -P)" || die "$EX_ERROR" "--trust: no such folder: $EXPECTED"
  same_repository "$ROOT" "$EXPECTED_ROOT" \
    || die "$EX_ERROR" "$ROOT is not the repository you named ($EXPECTED_ROOT): its checks.tsv was not read"
else
  [[ -n "${CLAUDE_PROJECT_DIR:-}" ]] && same_repository "$ROOT" "$CLAUDE_PROJECT_DIR" \
    || die "$EX_ERROR" "$ROOT is not the session's project (CLAUDE_PROJECT_DIR=${CLAUDE_PROJECT_DIR:-unset}): pass --trust <the repository root you are working in>"
fi

# Destinations from git's own reading (-z keeps names with spaces whole and lists new files); the parser adds what
# --numstat leaves out, the sources of renames and the deleted files.
git apply --numstat -- "$PATCH" >/dev/null 2>&1 || die "$EX_ERROR" "git cannot read the patch $PATCH"
declare -a AFFECTED=()
while IFS= read -r -d '' RECORD; do
  RECORD="${RECORD#*$'\t'*$'\t'}"
  [[ -n "$RECORD" ]] && AFFECTED+=("$RECORD")
done < <(git apply --numstat -z -- "$PATCH")
PARSED="$(patch_paths "$PATCH" 2>&1)" || die "$EX_ERROR" "cannot read the files of the patch: $PARSED"
while IFS=$'\t' read -r ROLE FILE; do
  [[ "$ROLE" == gone ]] && AFFECTED+=("$FILE")
done <<<"$PARSED"

# A path that exists after the patch is a surviving file; one that does not is gone (deleted or renamed away).
declare -a ENTRIES=() SURVIVING=()
for FILE in "${AFFECTED[@]}"; do
  if through_symlink "$ROOT" "$FILE"; then printf '[checks] skipped, a symlink on the path: %s\n' "$FILE"; continue; fi
  if [[ -f "$FILE" ]]; then ENTRIES+=("+$FILE"); SURVIVING+=("$FILE"); else ENTRIES+=("-$FILE"); fi
done
(( ${#ENTRIES[@]} )) || die "$EX_ERROR" "the patch names no file to check"

echo "[checks] $ROOT/.project/facts/checks.tsv"
run_checks "$ROOT" "${ENTRIES[@]}"
for FAILURE in "${CHECKS_FAILED[@]}"; do
  printf '[checks] FAILED (exit %s): %s\n' "${FAILURE%%$'\t'*}" "${FAILURE#*$'\t'}"
done
printf '[checks] %d of %d checks failed\n' "${#CHECKS_FAILED[@]}" "$CHECKS_RUN"

# Intent-to-add makes the new files show in `git diff`; they stay unstaged. An ignored new file cannot show there,
# so it is named on its own line.
declare -a UNTRACKED=() IGNORED=()
if (( ${#SURVIVING[@]} )); then
  literal_git ls-files -z --others --exclude-standard -- "${SURVIVING[@]}" >/dev/null \
    && literal_git ls-files -z --others --ignored --exclude-standard -- "${SURVIVING[@]}" >/dev/null \
    || die "$EX_GIT" "git ls-files failed"
  while IFS= read -r -d '' FILE; do UNTRACKED+=("$FILE"); done \
    < <(literal_git ls-files -z --others --exclude-standard -- "${SURVIVING[@]}")
  while IFS= read -r -d '' FILE; do IGNORED+=("$FILE"); done \
    < <(literal_git ls-files -z --others --ignored --exclude-standard -- "${SURVIVING[@]}")
fi
if (( ${#UNTRACKED[@]} )); then
  literal_git add -N -- "${UNTRACKED[@]}" || die "$EX_GIT" "git add -N failed for the new files"
fi
echo "[diff] git diff --stat"
literal_git diff --stat -- "${AFFECTED[@]}" || die "$EX_GIT" "git diff --stat failed"
for FILE in "${IGNORED[@]}"; do
  printf '[diff] new file ignored by git, not in the stat: %s\n' "$FILE"
done

(( ${#CHECKS_FAILED[@]} == 0 )) || exit "$EX_CHECK_FAILED"
exit 0
