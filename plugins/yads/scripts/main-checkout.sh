#!/usr/bin/env bash
# The steps that touch the main checkout (the folder that holds .git, which the dev containers mount) when the work is
# done in git worktrees: who is running, borrowing it for a test run, putting it back. Run it from any checkout.
#   main-checkout.sh path                      the absolute path of the main checkout
#   main-checkout.sh status                    its branch and changes, the borrow record and both claims; changes nothing
#   main-checkout.sh claim <kind> <text>       take the claim of a session kind (design or implement); <text> names the
#                                              ids and the worktree. Refused, showing it, when somebody holds it
#   main-checkout.sh step <kind> <text>        write the last finished step in the claim
#   main-checkout.sh release <kind>            delete the claim; `implement` only once the main checkout is put back
#   main-checkout.sh borrow <commit> <feature> put the main checkout on a commit, detached; again for the same feature
#                                              moves it to a new commit
#   main-checkout.sh return <feature>          put it back on its branch and delete the record; <feature> is the name it was
#                                              borrowed with, so that no run puts back the borrow of another
#   main-checkout.sh update                    fast-forward the local integration branch to origin's, or say in one line
#                                              why it is left alone
#   main-checkout.sh --help
# Exit codes: 0 done, or nothing to do (`return` when not borrowed, `release` with no claim, `update` left alone)
#             1 refused, with the reason: nothing was changed, unless the message says what was
#             2 wrong arguments
#             3 borrowed, put back or fast-forwarded, but a service that had to be recreated does not answer. The same
#               `borrow` again recreates the services that did not
# It never stashes, resets, forces or discards, and runs nothing it reads from a claim or a record. What a claim or
# record holds is in the main checkout's git-ignored .project/worktrees/, so every worktree sees the same files.
# Services: a container can keep running the old commit after a switch. The optional .project/facts/checkout.tsv of the
# checkout this runs from says which services a changed path concerns and how to recreate them (format in that file).
# Environment (tests only): MAIN_CHECKOUT_TRIES and MAIN_CHECKOUT_WAIT, how often and how many seconds apart a
# service is asked whether it answers.
# Stays within bash 3.2 (a stock macOS shell): no associative arrays.
set -uo pipefail

EX_REFUSED=1
EX_USAGE=2
EX_SERVICE=3
LOCK_WAIT=10   # seconds; a longer holder is a borrow that is recreating services
TRIES="${MAIN_CHECKOUT_TRIES:-60}"
WAIT="${MAIN_CHECKOUT_WAIT:-2}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

say() { printf 'main-checkout: %s\n' "$1"; }
refuse() { printf 'main-checkout: refused: %s\n' "$1" >&2; exit "$EX_REFUSED"; }
usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }
wrong_usage() { printf 'main-checkout: %s (see --help)\n' "$1" >&2; exit "$EX_USAGE"; }

# Without the lock's descriptor: a background `git gc` would keep the lock.
git() { command git "$@" 9>&-; }
in_main() { git -C "$MAIN" "$@"; }

# --- Where things are -------------------------------------------------------------------------------------------------

# Sets MAIN, COMMON (its .git), TOP (the checkout this runs from), STATE and RECORD.
find_checkouts() {
  # shellcheck disable=SC2046  # a list of variable names
  unset $(command git rev-parse --local-env-vars 2>/dev/null)
  COMMON="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || refuse "not inside a git repository"
  [[ "$COMMON" == */.git && -d "$COMMON" ]] || refuse "this repository has no main checkout ($COMMON)"
  MAIN="${COMMON%/.git}"
  TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || TOP="$MAIN"
  STATE="$MAIN/.project/worktrees"
  RECORD="$STATE/main-checkout.borrow"
}

# A claim or a record that git sees would make the main checkout look changed.
need_state_folder() {
  in_main check-ignore -q .project/worktrees/x \
    || refuse "$MAIN/.project/worktrees/ is not git-ignored: add .project/worktrees/ to .gitignore or .git/info/exclude"
  mkdir -p "$STATE" || refuse "cannot create $STATE"
}

# One borrow, return or update at a time. The lock ends with the process, so a killed run leaves none.
take_lock() {
  command -v flock >/dev/null 2>&1 || return 0
  exec 9>"$COMMON/main-checkout.lock" || return 1
  flock -w "$LOCK_WAIT" 9
}
need_lock() { take_lock || refuse "another main-checkout.sh is working on the main checkout: try again when it has finished"; }

# --- Claims and the borrow record -------------------------------------------------------------------------------------

one_line() { tr -s '[:cntrl:]' ' ' <<<"$1" | sed 's/ *$//'; }
now() { date -u +%Y-%m-%dT%H:%M:%SZ; }

# Prints the value of a `name: value` line of a claim or record.
field() { awk -v name="$2: " 'index($0, name) == 1 { print substr($0, length(name) + 1); exit }' "$1" 2>/dev/null; }

# Prints a claim or record as data, indented.
show() { tr -d '\000-\010\013-\037\177' <"$1" | sed 's/^/  /'; }

# Creates a file with the text on stdin; fails when it exists, also when two runs start together.
create_new() { (set -C; cat >"$1") 2>/dev/null; }

# Replaces a file in one move, so nobody reads half of it.
replace() {
  local new="$1.new.$$"
  cat >"$new" && mv -f -- "$new" "$1" || { rm -f -- "$new"; return 1; }
}

need_kind() {
  [[ "$1" == design || "$1" == implement ]] || wrong_usage "the kind of session is design or implement, not '$1'"
  CLAIM="$STATE/$1.claim"
}

cmd_claim() {
  local kind="$1" text
  need_kind "$kind"
  text="$(one_line "$2")"
  [[ -n "$text" ]] || wrong_usage "a claim says what the session works on"
  need_state_folder
  if printf 'kind: %s\non: %s\nstarted: %s\nlast step: claimed\n' "$kind" "$text" "$(now)" | create_new "$CLAIM"; then
    say "claimed $kind: $text"
    return
  fi
  [[ -e "$CLAIM" ]] || refuse "cannot write $CLAIM"
  show "$CLAIM" >&2
  refuse "another $kind session holds the claim above ($CLAIM)"
}

cmd_step() {
  local text
  need_kind "$1"
  text="$(one_line "$2")"
  [[ -n "$text" ]] || wrong_usage "a step needs a text"
  [[ -f "$CLAIM" ]] || refuse "there is no $1 claim"
  { grep -v '^last step: ' "$CLAIM"; printf 'last step: %s (%s)\n' "$text" "$(now)"; } | replace "$CLAIM" \
    || refuse "cannot write $CLAIM"
  say "$1: $text"
}

cmd_release() {
  need_kind "$1"
  if [[ ! -e "$CLAIM" ]]; then say "no $1 claim"; return; fi
  [[ "$1" != implement || ! -e "$RECORD" ]] \
    || refuse "the main checkout is still borrowed for $(one_line "$(field "$RECORD" feature)"): it must be put back first (return)"
  rm -f -- "$CLAIM" || refuse "cannot delete $CLAIM"
  say "released the $1 claim"
}

# --- The main checkout ------------------------------------------------------------------------------------------------

# Sets HEAD_NOW and BRANCH_NOW (empty when detached).
read_head() {
  HEAD_NOW="$(in_main rev-parse --verify --quiet HEAD)" || refuse "the main checkout has no commit"
  BRANCH_NOW="$(in_main symbolic-ref --quiet --short HEAD)" || BRANCH_NOW=""
}

changes() { in_main status --porcelain --untracked-files=normal; }

need_clean() {
  local list
  list="$(changes)" || refuse "git cannot read the state of $MAIN"
  [[ -z "$list" ]] || refuse "the main checkout has uncommitted or untracked files:"$'\n'"$list"
}

# Switches the main checkout without losing a file: git refuses instead of overwriting one, ignored files included.
switch_main() { in_main switch --quiet --no-guess --no-overwrite-ignore "$@" 2>&1; }

# Prints the record: its commit and the one it is moving from, the rest from R_*.
write_record() {
  printf 'feature: %s\ncommit: %s\nmoving from: %s\nbranch: %s\nbranch commit: %s\nsince: %s\nrunning: %s\nto refresh: %s\n' \
    "$R_FEATURE" "$1" "$2" "$R_BRANCH" "$R_BRANCH_COMMIT" "$R_SINCE" "$R_RUNNING" "$R_PENDING"
}

# Reads the record into R_*, refusing one that does not hold what git can check.
read_record() {
  R_FEATURE="$(field "$RECORD" feature)" R_BRANCH="$(field "$RECORD" branch)" R_SINCE="$(field "$RECORD" since)"
  R_RUNNING="$(field "$RECORD" running)" R_PENDING="$(field "$RECORD" "to refresh")"
  # The two lists are split into words below, so a wildcard in them would become file names.
  [[ "$R_RUNNING $R_PENDING" =~ ^[A-Za-z0-9\ _.-]*$ ]] || refuse "the borrow record cannot be read, look at it by hand: $RECORD"
  R_COMMIT="$(commit_of "$(field "$RECORD" commit)")" && R_FROM="$(commit_of "$(field "$RECORD" "moving from")")" \
    && R_BRANCH_COMMIT="$(commit_of "$(field "$RECORD" "branch commit")")" \
    && git check-ref-format "refs/heads/$R_BRANCH" \
    || refuse "the borrow record cannot be read, look at it by hand: $RECORD"
}

# Prints the full name of a commit, or fails. HEAD is that of the checkout this runs from.
commit_of() { [[ -n "$1" ]] && git rev-parse --verify --quiet --end-of-options "$1^{commit}"; }

cmd_borrow() {
  local commit feature="$2" from="" pending_before output
  [[ "$feature" =~ ^[A-Za-z0-9][A-Za-z0-9\ ,._/-]*$ ]] || wrong_usage "the feature is a plain name such as F12"
  commit="$(commit_of "$1")" || refuse "'$1' is not a commit of this repository"
  need_state_folder
  need_lock
  read_head
  if [[ -e "$RECORD" ]]; then
    read_record
    [[ "$R_FEATURE" == "$feature" ]] || refuse "already borrowed for $R_FEATURE since $R_SINCE: wait until that run puts it back"
    [[ -z "$BRANCH_NOW" && ( "$HEAD_NOW" == "$R_COMMIT" || "$HEAD_NOW" == "$R_FROM" ) ]] \
      || refuse "the main checkout is not on the borrowed commit ${R_COMMIT:0:12}: put it back first (return)"
    from="$HEAD_NOW"
  else
    [[ -n "$BRANCH_NOW" ]] || refuse "the main checkout is on no branch (${HEAD_NOW:0:12}), so there is none to put back"
    R_FEATURE="$feature" R_BRANCH="$BRANCH_NOW" R_BRANCH_COMMIT="$HEAD_NOW" R_SINCE="$(now)"
  fi
  need_clean
  read_services
  pending_before="$R_PENDING"
  plan_refresh "$HEAD_NOW" "$commit"

  # Written before the switch: a run killed in between leaves a record, never a borrowed checkout nobody knows of.
  if [[ -n "$from" ]]; then write_record "$commit" "$from" | replace "$RECORD"
  else write_record "$commit" "$commit" | create_new "$RECORD"; fi || refuse "cannot write $RECORD"
  if ! output="$(switch_main --detach "$commit")"; then
    R_PENDING="$pending_before"
    undo_borrow "$from" "$output"
  fi
  write_record "$commit" "$commit" | replace "$RECORD" || say "the record still names the commit before this one: $RECORD"
  say "borrowed for $feature: $MAIN is on $commit (it was on $R_BRANCH)"
  refresh_services
  write_record "$commit" "$commit" | replace "$RECORD" || say "the record still lists services that were recreated: $RECORD"
  return "$SERVICE_STATUS"
}

# After a refused switch: takes the record back when git changed nothing, else keeps it and says so.
undo_borrow() {
  local from="$1" output="$2" before="$HEAD_NOW" left
  read_head
  left="$(changes)" || left="unknown"
  [[ "$HEAD_NOW" == "$before" && -z "$left" ]] \
    || refuse "the switch stopped half way; the record is kept, look at $MAIN by hand:"$'\n'"$output"$'\n'"$left"
  if [[ -n "$from" ]]; then
    write_record "$from" "$from" | replace "$RECORD"
  else rm -f -- "$RECORD"; fi
  refuse "git cannot switch the main checkout:"$'\n'"$output"
}

cmd_return() {
  local output tip used feature="$1"
  if [[ ! -e "$RECORD" ]]; then say "not borrowed, nothing to put back"; return; fi
  need_lock
  read_record
  [[ "$R_FEATURE" == "$feature" ]] \
    || refuse "it is borrowed for $R_FEATURE since $R_SINCE, not for $(one_line "$feature"): only the run that borrowed it puts it back"
  read_head
  used="$R_COMMIT"
  if [[ -n "$BRANCH_NOW" && "$BRANCH_NOW" != "$R_BRANCH" ]]; then
    refuse "the main checkout is on $BRANCH_NOW, not on the borrowed commit ${R_COMMIT:0:12}: somebody switched it; ask before going on"
  elif [[ -z "$BRANCH_NOW" && "$HEAD_NOW" == "$R_FROM" ]]; then
    used="$R_FROM"
  elif [[ -z "$BRANCH_NOW" && "$HEAD_NOW" != "$R_COMMIT" ]]; then
    refuse "HEAD is ${HEAD_NOW:0:12}, not the borrowed commit ${R_COMMIT:0:12}. A commit made here is on no branch: keep it (git branch <name> $HEAD_NOW), then git switch --detach $R_COMMIT and return again"
  fi
  need_clean
  tip="$(commit_of "refs/heads/$R_BRANCH")" || refuse "the branch $R_BRANCH it was on no longer exists"
  read_services
  plan_refresh "$used" "$tip"
  # Already on the branch: a run was killed just before the switch of a borrow or just after that of a return.
  if [[ -z "$BRANCH_NOW" ]]; then
    write_record "$R_COMMIT" "$R_FROM" | replace "$RECORD" || refuse "cannot write $RECORD"
    output="$(switch_main "$R_BRANCH")" || refuse "git cannot switch the main checkout back:"$'\n'"$output"
  fi
  say "put back: $MAIN is on $R_BRANCH ($tip)"
  [[ "$tip" == "$R_BRANCH_COMMIT" ]] || say "$R_BRANCH was moved from ${R_BRANCH_COMMIT:0:12} by somebody else meanwhile"
  # The record goes last, so a run killed while services restart is finished by the next `return`.
  refresh_services
  rm -f -- "$RECORD" || refuse "it is put back, but the record cannot be deleted: $RECORD"
  return "$SERVICE_STATUS"
}

# --- Services that keep the old commit --------------------------------------------------------------------------------

declare -a SERVICE_PATHS=() SERVICE_NAMES=() HEALTH_NAMES=() HEALTH_COMMANDS=()
RUN_RUNNING="" RUN_SYNC="" RUN_RECREATE=""
SERVICE_STATUS=0
# Kept in the record, because a run can be cut short between the switch and the last answer: the services that ran before
# it (one that the switch stopped still counts) and those not yet known to run the commit that is checked out.
R_RUNNING="" R_PENDING=""

# Prints the health command of a service (its last row wins), or fails when it has none.
health_of() {
  local i found=""
  for (( i = 0; i < ${#HEALTH_NAMES[@]}; i++ )); do
    [[ "${HEALTH_NAMES[i]}" == "$1" ]] && found="${HEALTH_COMMANDS[i]}"
  done
  [[ -n "$found" ]] && printf '%s' "$found"
}

# Reads checkout.tsv before the switch, which may replace it.
read_services() {
  local table="$TOP/.project/facts/checkout.tsv" kind name value
  [[ -f "$table" ]] || return 0
  while IFS=$'\t' read -r kind name value || [[ -n "$kind" ]]; do
    [[ -z "$kind" || "$kind" == \#* ]] && continue
    [[ -n "$name" && -n "$value" ]] || refuse "checkout.tsv: a row needs three columns: $kind $name"
    case "$kind" in
      run)
        case "$name" in
          running) RUN_RUNNING="$value" ;;
          sync) RUN_SYNC="$value" ;;
          recreate) RUN_RECREATE="$value" ;;
        esac ;;
      health)
        [[ "$name" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || refuse "checkout.tsv: '$name' is not a service name"
        HEALTH_NAMES+=("$name"); HEALTH_COMMANDS+=("$value") ;;
      path) SERVICE_PATHS+=("$name"); SERVICE_NAMES+=("$value") ;;
      *) refuse "checkout.tsv: a row starts with run, health or path, not '$kind'" ;;
    esac
  done <"$table"
  for name in ${SERVICE_NAMES[@]+"${SERVICE_NAMES[@]}"}; do
    for value in $name; do
      health_of "$value" >/dev/null || refuse "checkout.tsv: no health row for the service '$value'"
    done
  done
}

# Runs a command of checkout.tsv in the main checkout, quietly; prints its last lines when it fails.
run_command() {
  local output
  output="$(cd "$MAIN" && bash -c "$1" 9>&- </dev/null 2>&1)" && return 0
  tail -n 3 <<<"$output"
  return 1
}

# Prints the services a change between two commits concerns, each once.
services_to_refresh() {
  local file i name seen=" "
  while IFS= read -r -d '' file; do
    for i in "${!SERVICE_PATHS[@]}"; do
      [[ "$file" == "${SERVICE_PATHS[i]}" || ( "${SERVICE_PATHS[i]}" == */ && "$file" == "${SERVICE_PATHS[i]}"* ) ]] || continue
      for name in ${SERVICE_NAMES[i]}; do
        [[ "$seen" == *" $name "* ]] || { seen+="$name "; printf '%s\n' "$name"; }
      done
    done
  done < <(in_main diff --name-only --no-renames --no-ext-diff -z "$1" "$2")
}

answers() {
  local try
  for (( try = 1; try <= TRIES; try++ )); do
    run_command "$1" >/dev/null && return 0
    (( try == TRIES )) || sleep "$WAIT"
  done
  return 1
}

# Prints the services of the lists, each once, without those that checkout.tsv no longer names.
unite() {
  local name seen=" "
  for name in $*; do
    [[ "$seen" != *" $name "* ]] && health_of "$name" >/dev/null && seen+="$name "
  done
  seen="${seen# }"
  printf '%s' "${seen% }"
}

is_running() {
  [[ -z "$RUN_RUNNING" ]] || run_command "${RUN_RUNNING//\{service\}/$1}" >/dev/null
}

# Before a switch: adds to R_PENDING the services that a change between two commits leaves on old files, and to R_RUNNING
# those of them that run now.
plan_refresh() {
  local service
  R_PENDING="$(unite "$R_PENDING" "$(services_to_refresh "$1" "$2")")"
  for service in $R_PENDING; do
    is_running "$service" && R_RUNNING="$(unite "$R_RUNNING" "$service")"
  done
}

# After a switch: recreates the services of R_PENDING that ran before it, and waits until all of them answer. Leaves in
# R_PENDING those that do not, and sets SERVICE_STATUS.
refresh_services() {
  local service step command output failed=""
  local -a recreated=()
  for service in $R_PENDING; do
    if [[ " $R_RUNNING " != *" $service "* ]]; then
      say "$service: not running, left alone"
      continue
    fi
    for step in sync recreate; do
      if [[ "$step" == sync ]]; then command="$RUN_SYNC"; else command="$RUN_RECREATE"; fi
      [[ -n "$command" ]] || continue
      output="$(run_command "${command//\{service\}/$service}")" && continue
      say "$service: $step failed: $output"
      # A crashed service cannot sync; recreating it does the same. Its health decides.
    done
    recreated+=("$service")
  done
  for service in ${recreated[@]+"${recreated[@]}"}; do
    if answers "$(health_of "$service")"; then say "$service: recreated, answers"
    else
      say "$service: DOES NOT ANSWER after it was recreated: nothing it runs proves this commit"
      failed+=" $service" SERVICE_STATUS="$EX_SERVICE"
    fi
  done
  R_PENDING="$(unite "$failed")"
}

# --- The local integration branch -------------------------------------------------------------------------------------

left_alone() { say "$1 left alone: $2"; exit 0; }

cmd_update() {
  local branch local_tip remote_tip output
  branch="$(cd "$TOP" && "$HERE/project-info.sh" get git-flow.integration-branch)" && git check-ref-format "refs/heads/$branch" \
    || refuse "no integration branch in the git-flow facts"
  output="$(in_main fetch --quiet origin "+refs/heads/$branch:refs/remotes/origin/$branch" 2>&1)" || refuse "cannot fetch $branch:"$'\n'"$output"
  take_lock || left_alone "$branch" "the main checkout is being borrowed or put back"
  # A borrow detaches HEAD, so the branch looks free, but it must be put back at the same commit.
  [[ ! -e "$RECORD" ]] || left_alone "$branch" "the main checkout is borrowed for $(one_line "$(field "$RECORD" feature)")"
  local_tip="$(commit_of "refs/heads/$branch")" || left_alone "$branch" "there is no local branch"
  remote_tip="$(commit_of "refs/remotes/origin/$branch")" || refuse "origin has no $branch"
  [[ "$local_tip" != "$remote_tip" ]] || { say "$branch is up to date (${local_tip:0:12})"; return; }
  in_main merge-base --is-ancestor "$local_tip" "$remote_tip" || left_alone "$branch" "it has commits that origin's does not"
  read_head
  if [[ "$BRANCH_NOW" == "$branch" ]]; then
    output="$(changes)" || refuse "git cannot read the state of $MAIN"
    [[ -z "$output" ]] || left_alone "$branch" "it is checked out in the main checkout, which has uncommitted or untracked files"
    read_services
    plan_refresh "$local_tip" "$remote_tip"
    output="$(in_main merge --quiet --ff-only --no-overwrite-ignore "refs/remotes/origin/$branch" 2>&1)" \
      || refuse "git cannot fast-forward $branch:"$'\n'"$output"
  elif grep -qxF -- "branch refs/heads/$branch" <<<"$(in_main worktree list --porcelain)"; then
    left_alone "$branch" "it is checked out in another worktree"
  else
    output="$(in_main fetch --quiet . "refs/remotes/origin/$branch:refs/heads/$branch" 2>&1)" \
      || refuse "git cannot fast-forward $branch:"$'\n'"$output"
  fi
  say "$branch fast-forwarded to ${remote_tip:0:12}"
  refresh_services
  return "$SERVICE_STATUS"
}

# --- Status -----------------------------------------------------------------------------------------------------------

cmd_status() {
  local list kind
  export GIT_OPTIONAL_LOCKS=0
  read_head
  printf 'main checkout: %s\non: %s (%s)\n' "$MAIN" "${BRANCH_NOW:-no branch}" "$HEAD_NOW"
  list="$(changes)" || refuse "git cannot read the state of $MAIN"
  if [[ -z "$list" ]]; then echo "tree: clean"; else printf 'tree: changed\n%s\n' "$list"; fi
  if [[ -e "$RECORD" ]]; then
    echo "borrow: BORROWED"; show "$RECORD"
    [[ "$HEAD_NOW" == "$(field "$RECORD" commit)" && -z "$BRANCH_NOW" ]] || echo "  HEAD is not the borrowed commit"
  else echo "borrow: none"; fi
  for kind in design implement; do
    if [[ -e "$STATE/$kind.claim" ]]; then printf 'claim %s: HELD\n' "$kind"; show "$STATE/$kind.claim"
    else printf 'claim %s: none\n' "$kind"; fi
  done
}

# --- Main -------------------------------------------------------------------------------------------------------------

need_arguments() { (( $1 == $2 )) || wrong_usage "$3"; }

# A function read whole before it runs: a borrow can replace this very file.
main() {
  local command="${1:-}"
  (( $# == 0 )) || shift
  case "$command" in
    -h|--help) usage; return ;;
    path|status|update) need_arguments $# 0 "$command takes no argument" ;;
    claim|step) need_arguments $# 2 "$command <design|implement> <text>" ;;
    release) need_arguments $# 1 "release <design|implement>" ;;
    return) need_arguments $# 1 "return <feature>, the name it was borrowed with" ;;
    borrow) need_arguments $# 2 "borrow <commit> <feature>" ;;
    *) wrong_usage "unknown command '$command'" ;;
  esac
  find_checkouts
  case "$command" in
    path) printf '%s\n' "$MAIN" ;;
    *) "cmd_$command" "$@" ;;
  esac
}

main "$@"; exit
