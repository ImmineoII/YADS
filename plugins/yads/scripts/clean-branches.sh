#!/usr/bin/env bash
# Cleans up after a merge: for each branch that is really merged into the integration branch, removes its worktree and
# the local branch, then fast-forwards the local integration branch and lists what is left.
#   clean-branches.sh [--dry-run] <branch>...            the branches this run merged
#   clean-branches.sh [--dry-run] <branch>... <part>=<commit>...
#                          <part> is a branch that was joined into one of the others (a feature of a batch, a group of a
#                          run) when it was at <commit>: it goes only when it is still there and all the others passed
#   clean-branches.sh [--dry-run]                        every local branch whose remote branch is gone; one that has a
#                          worktree or stands in a record of .project/worktrees/ may be in use, so it is only named
#   clean-branches.sh --help
# A branch counts as merged when the integration branch on origin holds each of its changes, commit by commit (a rebase
# merge) or as one commit (a squash). A merged pull request of the same name proves nothing. Anything else is kept, with
# the reason. It never uses force on a worktree, never touches the protected, integration, spec and draft branches, and
# never pushes: for a branch still on the remote it prints the command.
# Exit codes: 0 all removed, or nothing to do   1 something was kept, or refused   2 wrong arguments
#             3 as 0, but a dev service does not answer after the update (main-checkout.sh update)
# Stays within bash 3.2 (a stock macOS shell).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DRY="" KEPT=0

say() { printf 'clean-branches: %s\n' "$1"; }
refuse() { printf 'clean-branches: refused: %s\n' "$1" >&2; exit 1; }
wrong_usage() { printf 'clean-branches: %s (see --help)\n' "$1" >&2; exit 2; }
usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }
keep() { KEPT=1; say "kept $1: $2"; }
in_main() { git -C "$MAIN" "$@"; }
tip_of() { in_main rev-parse --verify --quiet --end-of-options "$1^{commit}"; }
# Prints a branch name of the git-flow facts, without backticks or a note after it.
fact() { (cd "$TOP" && "$HERE/project-info.sh" get "git-flow.$1" 2>/dev/null) | tr -d '`' | awk '{ print $1 }'; }

# Prints the folder of the worktree that has a branch checked out, or nothing.
worktree_of() {
  in_main worktree list --porcelain | awk -v ref="branch refs/heads/$1" '
    index($0, "worktree ") == 1 { dir = substr($0, 10) } $0 == ref { print dir; exit }'
}

# Succeeds when the integration branch holds every change of commit $1; else prints why not.
is_merged() {
  local tip="$1" base sha missing=0 squashed
  in_main merge-base --is-ancestor "$tip" "$TARGET" && return 0
  base="$(in_main merge-base "$tip" "$TARGET")" || { echo "it has no common history with $INTEGRATION"; return 1; }
  # `git cherry` leaves merge commits out, and one can hold changes of its own.
  if [[ -z "$(in_main rev-list --merges -n 1 "$TARGET..$tip")" ]]; then
    while read -r sha; do
      in_main diff --quiet "$sha^" "$sha" || missing=$((missing + 1))   # an empty commit has no match and no change
    done < <(in_main cherry "$TARGET" "$tip" | sed -n 's/^+ //p')
    [[ $missing -eq 0 ]] && return 0
  fi
  squashed="$(in_main -c user.name=clean-branches -c user.email=clean-branches@invalid commit-tree "$tip^{tree}" -p "$base" -m squashed)" \
    && [[ "$(in_main cherry "$TARGET" "$squashed")" == "- "* ]] && return 0
  echo "$INTEGRATION on origin does not hold all its changes"
  return 1
}

# Succeeds for a branch that this script never removes, printing what it is.
is_reserved() {
  case "$1" in
    "$INTEGRATION") echo "it is the integration branch" ;;
    "$PROTECTED") echo "it is the protected branch" ;;
    "$SPEC"|"$SPEC"-draft-*) [[ -n "$SPEC" ]] && echo "only /yads:feature-design removes it" ;;
    *) return 1 ;;
  esac
}

# Removes the worktree and the local branch $1, which was checked at commit $2.
remove_branch() {
  local branch="$1" tip="$2" dir output
  dir="$(worktree_of "$branch")"
  if [[ "$dir" == "$MAIN" ]]; then keep "$branch" "it is checked out in the main checkout: switch off it first"; return; fi
  if [[ -n "$dir" && "$dir" == "$TOP" ]]; then keep "$branch" "this runs from its worktree: cd to $MAIN first"; return; fi
  if [[ -n "$DRY" ]]; then say "would remove $branch${dir:+ and its worktree $dir}"; return; fi
  if [[ -n "$dir" ]] && ! output="$(in_main worktree remove "$dir" 2>&1)"; then
    keep "$branch" "git does not remove its worktree $dir: $output"
    [[ ! -d "$dir" ]] || git -C "$dir" status --short | head -n 10
    return
  fi
  [[ "$(tip_of "refs/heads/$branch")" == "$tip" ]] || { keep "$branch" "it moved meanwhile"; return; }
  if output="$(in_main branch -D -- "$branch" 2>&1)"; then say "removed $branch${dir:+ and its worktree}"
  else keep "$branch" "$output"; fi
}

# Checks a branch, local and remote. Returns 0 when it can go, 1 when it is kept (said here), 2 when it is not there.
check_branch() {
  local branch="$1" tip remote why
  if why="$(is_reserved "$branch")"; then keep "$branch" "$why"; return 1; fi
  tip="$(tip_of "refs/heads/$branch")"; remote="$(tip_of "refs/remotes/origin/$branch")"
  [[ -n "$tip$remote" ]] || return 2
  if [[ -n "$tip" ]] && ! why="$(is_merged "$tip")"; then keep "$branch" "$why"; return 1; fi
  if [[ -n "$remote" && "$remote" != "$tip" ]] && ! why="$(is_merged "$remote")"; then
    keep "$branch" "its remote branch has other commits: $why"; return 1
  fi
}

# Checks a branch and removes it.
clean_branch() {
  local branch="$1" status=0 tip
  tip="$(tip_of "refs/heads/$branch")"   # before the check: remove_branch refuses a branch that moved since
  check_branch "$branch" || status=$?
  case $status in
    1) return ;;
    2) say "$branch is already gone"; return ;;
  esac
  [[ -z "$tip" ]] || remove_branch "$branch" "$tip"
  [[ -z "$(tip_of "refs/remotes/origin/$branch")" ]] || say "$branch is merged and still on the remote: git push origin --delete $branch"
}

# The same for a branch that was joined into another one at commit $2.
clean_part() {
  local branch="$1" joined="$2" tip why
  if why="$(is_reserved "$branch")"; then keep "$branch" "$why"; return; fi
  tip="$(tip_of "refs/heads/$branch")"
  if [[ -z "$tip" ]]; then say "$branch is already gone"; return; fi
  if [[ "$tip" != "$(tip_of "$joined")" ]]; then keep "$branch" "it is at ${tip:0:12}, not at $joined where it was joined"; return; fi
  remove_branch "$branch" "$tip"
}

# Cleans the local branches whose remote branch is gone, except those that somebody may be using.
clean_gone() {
  local branch dir
  while IFS= read -r branch; do
    is_reserved "$branch" >/dev/null && continue
    dir="$(worktree_of "$branch")"
    if [[ "$dir" == "$MAIN" ]]; then keep "$branch" "it is checked out in the main checkout: switch off it first"
    elif [[ -n "$dir" ]]; then keep "$branch" "it has the worktree $dir, where a session may be working: name it to remove it"
    elif grep -qsF -- "$branch" "$MAIN"/.project/worktrees/*.md; then keep "$branch" "a record in .project/worktrees/ names it"
    else clean_branch "$branch"; fi
  done < <(in_main for-each-ref --format='%(refname:short)%09%(upstream:track)' refs/heads | sed -n 's/	\[gone\]$//p')
}

main() {
  local arg common status=0 output passed=1
  local -a branches=() parts=()
  for arg in "$@"; do
    case "$arg" in
      -h|--help) usage; return ;;
      --dry-run) DRY=1 ;;
      -*) wrong_usage "unknown option '$arg'" ;;
      *=*) [[ "${arg##*=}" =~ ^[0-9a-f]{7,64}$ ]] || wrong_usage "'$arg': the part after = is a commit"
           parts+=("$arg") ;;
      *) git check-ref-format "refs/heads/$arg" || wrong_usage "'$arg' is not a branch name"
         branches+=("$arg") ;;
    esac
  done
  [[ ${#parts[@]} -eq 0 || ${#branches[@]} -gt 0 ]] || wrong_usage "name the branch the parts were joined into"

  common="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || refuse "not inside a git repository"
  [[ "$common" == */.git ]] || refuse "this repository has no main checkout ($common)"
  MAIN="${common%/.git}"; TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || TOP="$MAIN"
  INTEGRATION="$(fact integration-branch)"; PROTECTED="$(fact protected-branch)"; SPEC="$(fact branch-spec)"
  [[ -n "$INTEGRATION" && -n "$PROTECTED" ]] || refuse "no integration or protected branch in the git-flow facts"
  TARGET="refs/remotes/origin/$INTEGRATION"
  output="$(in_main fetch --quiet --prune origin 2>&1)" || refuse "cannot fetch: $output"
  [[ -n "$(tip_of "$TARGET")" ]] || refuse "origin has no $INTEGRATION"

  if [[ ${#branches[@]} -eq 0 ]]; then clean_gone; fi
  # The parts go first: once the branch that holds them is gone, nothing proves that they were merged.
  if [[ ${#parts[@]} -gt 0 ]]; then
    for arg in "${branches[@]}"; do check_branch "$arg" >/dev/null || passed=0; done
    for arg in "${parts[@]}"; do
      if [[ $passed -eq 1 ]]; then clean_part "${arg%=*}" "${arg##*=}"
      else keep "${arg%=*}" "a branch named with it is not there or not merged"; fi
    done
  fi
  for arg in ${branches[@]+"${branches[@]}"}; do clean_branch "$arg"; done

  if [[ -z "$DRY" ]]; then
    in_main worktree prune
    (cd "$MAIN" && "$HERE/main-checkout.sh" update) || status=$?
    [[ $status -eq 0 || $status -eq 3 ]] || KEPT=1
  fi
  echo "left, worktrees:"; in_main worktree list | sed 's/^/  /'
  echo "left, local branches:"; in_main for-each-ref --format='  %(refname:short) %(upstream:track)' refs/heads
  [[ $KEPT -eq 0 ]] || return 1
  return "$status"
}

main "$@"; exit
