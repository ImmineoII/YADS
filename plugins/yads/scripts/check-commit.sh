#!/usr/bin/env bash
# The commit check: run by the pre-commit hook, it runs the commit rows of .project/facts/checks.tsv (format in
# hooks/checks-table.sh) for the .ts and .tsx files of the commit, and refuses the commit when one of those files has
# a lint or type error. The files and the table are those of the checkout that commits; no other table can be named.
#   check-commit.sh            no arguments: the files are what git is about to commit
#   check-commit.sh --help
# Exit codes: 0 commit: no error in the commit's own files, or nothing to check
#             1 refused: an own file has an error (shown above the last line), or the check was interrupted
# What never refuses a commit, and is said instead: errors only in other files; an app whose dependencies are not
# installed; type errors of an app whose generated files are missing or outdated (column `fresh`); a check that fails
# with no error that can be read. A commit that finishes a merge is not checked (CI checks the result).
# Nothing is written or staged: checks run without fixes, on the files on disk. `npx` runs with --no-install.
# Environment: GIT_DIR, GIT_INDEX_FILE and the like, which git sets for a hook, name the commit's index.
set -uo pipefail

EX_COMMIT=0
EX_REFUSED=1
MAX_PARALLEL=3   # each tsc holds several hundred MB
LAST_LINES=20    # of a check that gives no answer

say() { printf '[commit] %s\n' "$1"; }

# A fault of the check itself never blocks work, and never passes for a clean commit.
give_up() { say "$1: this commit was not checked"; exit "$EX_COMMIT"; }

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p}' "${BASH_SOURCE[0]}"; }

case "${1:-}" in
  "") ;;
  -h|--help) usage; exit 0 ;;
  *) usage >&2; give_up "unknown argument $1" ;;
esac

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=../hooks/checks-table.sh
source "$HERE/../hooks/checks-table.sh" 2>/dev/null || give_up "hooks/checks-table.sh is missing beside scripts/"
bash_runs_commit_check || give_up "bash $BASH_VERSION is too old (4.4 or newer is needed)"

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" && ROOT="$(cd "$ROOT" && pwd -P)" && cd "$ROOT" \
  || give_up "not inside a git checkout"
TABLE="$ROOT/.project/facts/checks.tsv"
[[ -f "$TABLE" && ! -e "$(git rev-parse --git-path MERGE_HEAD)" ]] || exit "$EX_COMMIT"

TMP="$(mktemp -d)" || give_up "no temporary folder"
trap 'rm -rf "$TMP"' EXIT
trap 'exit "$EX_REFUSED"' INT TERM

# Reads only: git would otherwise refresh the index on the way, and a file name is never a pattern.
export GIT_OPTIONAL_LOCKS=0 GIT_LITERAL_PATHSPECS=1

# --- The files of the commit ------------------------------------------------------------------------------------------

# FILES holds the commit's .ts and .tsx paths; KIND says what each is: own (on disk), gone (deleted, or the old name of
# a renamed file: it starts the project checks only) or link (reached through a symlink: skipped).
declare -a FILES=() KIND=()
read_commit_files() {
  local status file kind
  git diff --cached --name-status --no-renames --no-ext-diff -z >"$TMP/staged" 2>/dev/null \
    || give_up "git cannot list the files of the commit"
  while IFS= read -r -d '' status && IFS= read -r -d '' file; do
    is_typescript "$file" || continue
    kind=own
    if through_symlink "$ROOT" "$file"; then kind=link
    elif [[ "$status" == D* || ! -f "$file" ]]; then kind=gone; fi
    FILES+=("$file"); KIND+=("$kind")
  done <"$TMP/staged"
}

# --- The checks to run ------------------------------------------------------------------------------------------------

# One job per command and working directory (per file too for a {file} row): parallel arrays, JOB_FILES holding the
# indexes in FILES of the files passed to the command, separated by spaces.
declare -a JOB_WORKDIR=() JOB_CMD=() JOB_FRESH=() JOB_FILES=()
declare -A JOB_OF=() UNDER_PREFIX=()

# Adds a file (its index, or nothing for a project check) to the job of that key, creating the job when it is new.
add_to_job() {
  local key="$1" workdir="$2" cmd="$3" fresh="$4" index="$5" job
  if [[ -z "${JOB_OF[$key]:-}" ]]; then
    JOB_OF[$key]="${#JOB_CMD[@]}"
    JOB_WORKDIR+=("$workdir"); JOB_CMD+=("$cmd"); JOB_FRESH+=("$fresh"); JOB_FILES+=("")
  fi
  job="${JOB_OF[$key]}"
  [[ -z "$index" || " ${JOB_FILES[job]} " == *" $index "* ]] || JOB_FILES[job]+=" $index"
}

plan_jobs() {
  local prefix workdir cmd when fresh moment i key
  while IFS=$'\t' read -r prefix workdir cmd when fresh; do
    [[ -z "$prefix" || "$prefix" == \#* || ! -d "$workdir" ]] && continue
    moment=""
    for i in "${!FILES[@]}"; do
      [[ "${FILES[i]}" == "$prefix"* ]] || continue
      if [[ -z "$moment" ]]; then
        moment="$(row_moment "$cmd" "$when")" \
          || say "checks.tsv: '$when' is not edit, commit, both or -; the row counts as $moment: $cmd ($workdir)"
      fi
      [[ "$moment" != edit ]] || break
      UNDER_PREFIX[$i]=1
      [[ "${KIND[i]}" != link ]] || continue
      key="$workdir"$'\t'"$cmd"
      if is_file_check "$cmd"; then
        [[ "${KIND[i]}" == own ]] || continue
        [[ "$cmd" == *"{files}"* ]] || key+=$'\t'"$i"
        add_to_job "$key" "$workdir" "$cmd" "$fresh" "$i"
      else
        add_to_job "$key" "$workdir" "$cmd" "$fresh" ""
      fi
    done
  done <"$TABLE"
}

# True when a row's tool is not installed for its working directory: for `npx <tool>`, no node_modules/.bin/<tool> from
# there up to the root of the checkout; for any other command, a package.json with no node_modules.
dependencies_missing() {
  local dir="$1" cmd="$2" word tool=""
  local -a words
  read -ra words <<<"$cmd"
  if [[ "${words[0]}" == npx ]]; then
    for word in "${words[@]:1}"; do [[ "$word" == -* ]] || { tool="/.bin/$word"; break; }; done
  elif [[ ! -f "$ROOT/$dir/package.json" ]]; then
    return 1
  fi
  dir="$ROOT/$dir"
  while [[ "$dir" == "$ROOT"* ]]; do
    [[ -e "$dir/node_modules$tool" ]] && return 1
    dir="${dir%/*}"
  done
  return 0
}

# --- Generated files (column `fresh`, AC8) ----------------------------------------------------------------------------

# True when the output of a type check says a module of the generated folder is not there although its source is.
# BY_NAME (the caller's) maps a file name to its paths in the source folder.
copy_is_missing() {
  local folder="$1" output="$2" quoted name extension
  while IFS= read -r quoted; do
    quoted="${quoted#*\'}"; quoted="${quoted%\'}"
    [[ "$quoted" == *"/${folder##*/}/"* ]] || continue
    quoted="${quoted##*"/${folder##*/}/"}"
    name="${quoted%.[jt]s}"
    for extension in ts tsx; do
      [[ -n "${BY_NAME[${name##*/}.$extension]:-}" && ! -e "$folder/$name.$extension" ]] && return 0
    done
  done < <(grep -oE "Cannot find module '[^']+'" <<<"$output")
  return 1
}

# True when a generated folder is missing, empty or outdated against its source. A copy of files of the source folder
# is compared by content, since a sync script leaves equal files, and their dates, alone; anything else by date.
generated_is_stale() {
  local folder="${1%/}" source="${2%/}" output="$3" file from newest="" copies=0 current
  local -A BY_NAME=()
  [[ -d "$folder" && -n "$(find "$folder" -type f -print -quit)" ]] || return 0
  [[ -e "$source" ]] || return 1
  if [[ -d "$source" ]]; then
    while IFS= read -r -d '' from; do BY_NAME[${from##*/}]+="$from"$'\n'; done \
      < <(find "$source" -name node_modules -prune -o -type f -print0)
  fi
  while IFS= read -r -d '' file; do
    [[ -n "$newest" && ! "$file" -nt "$newest" ]] || newest="$file"
    [[ -n "${BY_NAME[${file##*/}]:-}" ]] || continue
    copies=1 current=0
    while IFS= read -r from; do
      [[ -n "$from" ]] && cmp -s -- "$from" "$file" && { current=1; break; }
    done <<<"${BY_NAME[${file##*/}]}"
    (( current )) || return 0
  done < <(find "$folder" -type f -print0)
  if (( copies )); then copy_is_missing "$folder" "$output"; return; fi
  [[ -n "$(find "$source" -name node_modules -prune -o -type f -newer "$newest" -print -quit)" ]]
}

# Prints the commands of the `fresh` entries whose generated folder is stale, joined with " && ", each once.
stale_commands() {
  local workdir="$1" fresh="$2" output="$3" entry folder source command commands=""
  local -a entries
  cd "$ROOT/$workdir" || return 0
  IFS=';' read -ra entries <<<"$fresh"
  for entry in "${entries[@]}"; do
    entry="${entry#"${entry%%[![:space:]]*}"}"; entry="${entry%"${entry##*[![:space:]]}"}"
    [[ "$entry" == *:*:* ]] || continue
    folder="${entry%%:*}"; command="${entry#*:}"; source="${command%%:*}"; command="${command#*:}"
    [[ " && $commands && " != *" && $command && "* ]] || continue
    generated_is_stale "$folder" "$source" "$output" && commands+="${commands:+ && }$command"
  done
  printf '%s' "$commands"
}

# --- Running one check ------------------------------------------------------------------------------------------------

# Microseconds, from a clock that is only compared with itself. The decimal mark follows the locale.
now_us() { if [[ -n "${EPOCHREALTIME:-}" ]]; then printf '%s' "${EPOCHREALTIME/[.,]/}"; else printf '%s000000' "$SECONDS"; fi; }

# Prints the time since a now_us value, such as "4.1 s".
elapsed() { local tenths=$(( ($(now_us) - $1) / 100000 )); printf '%d.%d s' $((tenths / 10)) $((tenths % 10)); }

plural() { if (( $1 == 1 )); then printf '1 %s' "$2"; else printf '%d %ss' "$1" "$2"; fi; }

# Prints how many errors a linter's output reports: ESLint's own format ("  12:5  error  message  rule") and lines that
# start with a checked file ("src/a.ts:12:5 message", "src/a.ts(12,5): message"). A stack trace has neither.
lint_errors() {
  FILES="$(printf '%s\n' "$@")" DIR="$PWD/" awk '
    BEGIN { n = split(ENVIRON["FILES"], file, "\n"); for (i = 1; i <= n; i++) sub(/^\.\//, "", file[i]); dir = ENVIRON["DIR"] }
    /^[ \t]+[0-9]+:[0-9]+[ \t]+error[ \t]/ { errors++; next }
    {
      line = $0
      if (index(line, dir) == 1) line = substr(line, length(dir) + 1); else sub(/^\.\//, "", line)
      for (i = 1; i <= n; i++)
        if (file[i] != "" && index(line, file[i]) == 1 && substr(line, length(file[i]) + 1) ~ /^[:(][0-9]/) { errors++; break }
    }
    END { print errors + 0 }'
}

# Prints a check that gave no answer: what it said last.
report_no_answer() {
  local label="$1" status="$2" time="$3" output="$4"
  say "$label: NO ANSWER (exit $status, no error that can be read), $time; the commit is not refused for it. Last lines:"
  if [[ -n "$output" ]]; then tail -n "$LAST_LINES" <<<"$output" | sed 's/^/[check] /'; else echo "[check] no output"; fi
}

# Reports a file check. Fails when it refuses the commit.
run_file_check() {
  local workdir="$1" cmd="$2" run="$3" label output status start time count
  shift 3
  start="$(now_us)"
  output="$(run_row "$ROOT" "$workdir" "$run" "$@")"
  status=$?
  time="$(elapsed "$start")"
  label="${cmd//\{file\}/"$1"}"
  if (( $# == 1 )); then label="${label//\{files\}/"$1"}"; else label="${label//\{files\}/"<$# files>"}"; fi
  label="$workdir: $label"
  if (( status == 0 )); then say "$label: passed, $time"; return 0; fi
  count="$(cd "$ROOT/$workdir" && cd "$(pwd -P)" && lint_errors "$@" <<<"$output")"
  if (( count == 0 )); then report_no_answer "$label" "$status" "$time" "$output"; return 0; fi
  say "$label: FAILED, $(plural "$count" error), $time"
  sed 's/^/[check] /' <<<"$output"
  return 1
}

# Prints "<errors> <files>" for the other files of a split type check, without the files git ignores.
count_others() {
  local split="$1" tag count path ignored=$'\n' errors=0 files=0
  # A path outside the repository would make check-ignore stop.
  while IFS= read -r -d '' path; do ignored+="$path"$'\n'; done < <(
    while IFS=$'\t' read -r tag count path; do
      [[ "$tag" == other && "$path" != /* && "$path" != ../* ]] && printf '%s\0' "$path"
    done <<<"$split" | git check-ignore -z --stdin 2>/dev/null)
  while IFS=$'\t' read -r tag count path; do
    [[ "$tag" == other && "$ignored" != *$'\n'"$path"$'\n'* ]] || continue
    errors=$((errors + count)); files=$((files + 1))
  done <<<"$split"
  printf '%d %d\n' "$errors" "$files"
}

# Reports a project check, telling the commit's own errors from those of other files. Fails when it refuses the commit.
run_project_check() {
  local workdir="$1" cmd="$2" run="$3" fresh="$4" label="$1: $2" output status start time split own others files generate refused=0
  start="$(now_us)"
  output="$(run_row "$ROOT" "$workdir" "$run")"
  status=$?
  time="$(elapsed "$start")"
  if (( status == 0 )); then say "$label: passed, $time"; return 0; fi
  # A command killed by a signal (126 and above) may have stopped before its first error.
  if ! split="$(split_typecheck "$(physical_workdir "$ROOT" "$workdir")" "$ROOT" <<<"$output")"; then
    report_no_answer "$label" "$status" "$time" "$output"; return 0
  fi
  own="$(grep -c $'^error\t' <<<"$split")"
  if (( own == 0 && status >= 126 )); then report_no_answer "$label" "$status" "$time" "$output"; return 0; fi
  read -r others files <<<"$(count_others "$split")"
  generate="$(stale_commands "$workdir" "$fresh" "$output")"
  if (( own == 0 )); then
    say "$label: no errors in the commit's files, $time"
  elif [[ -n "$generate" ]]; then
    say "$label: $(plural "$own" error) in the commit's files, NOT REFUSED because generated files are missing or outdated, $time"
  else
    say "$label: FAILED, $(plural "$own" error) in the commit's files, $time"
    refused=1
  fi
  sed -nE $'s/^(error|more|text)\t/[check] /p' <<<"$split"
  (( others == 0 )) || say "$workdir: $(plural "$others" error) in $(plural "$files" "other file"), not refused; list them with: (cd $workdir && $cmd)"
  [[ -z "$generate" ]] || say "$workdir: generated files are missing or outdated; generate them with: (cd $workdir && $generate)"
  return "$refused"
}

# Runs one job, its report on stdout. Fails when it refuses the commit.
run_job() {
  local workdir="${JOB_WORKDIR[$1]}" cmd="${JOB_CMD[$1]}" run i
  local -a args=()
  run="$cmd"
  # Split by hand: the list is indexes, never names.
  for i in ${JOB_FILES[$1]}; do args+=("$(path_from_workdir "$workdir" "${FILES[i]}")"); done
  # A tsconfig may ask for pretty output, in which own and other files could not be told apart.
  if is_project_typecheck "$cmd" && [[ "$cmd" != *--pretty* ]]; then run+=" --pretty false"; fi
  [[ "$run" != "npx "* ]] || run="npx --no-install ${run#npx }"
  if is_file_check "$cmd"; then run_file_check "$workdir" "$cmd" "$run" "${args[@]}"
  else run_project_check "$workdir" "$cmd" "$run" "${JOB_FRESH[$1]}"; fi
}

# --- Main -------------------------------------------------------------------------------------------------------------

read_commit_files
(( ${#FILES[@]} )) || exit "$EX_COMMIT"
plan_jobs
(( ${#UNDER_PREFIX[@]} )) || exit "$EX_COMMIT"

declare -a OWN=() OWN_CHECKED=() RUN=()
for i in "${!FILES[@]}"; do
  if [[ "${KIND[i]}" == own ]]; then OWN+=("${FILES[i]}"); fi
  [[ -n "${UNDER_PREFIX[$i]:-}" ]] || continue
  case "${KIND[i]}" in
    link) say "skipped, a symlink on the path: ${FILES[i]}" ;;
    *) OWN_CHECKED+=("${FILES[i]}") ;;
  esac
done

declare -A NOT_INSTALLED=()
for i in "${!JOB_CMD[@]}"; do
  if ! dependencies_missing "${JOB_WORKDIR[i]}" "${JOB_CMD[i]}"; then RUN+=("$i"); continue; fi
  [[ -z "${NOT_INSTALLED[${JOB_WORKDIR[i]}]:-}" ]] || continue
  NOT_INSTALLED[${JOB_WORKDIR[i]}]=1
  say "${JOB_WORKDIR[i]}: not checked, its dependencies are not installed in this checkout"
done
(( ${#RUN[@]} )) || exit "$EX_COMMIT"

# Read before the variables are unset: for `git commit <path>` the commit's index is not the checkout's.
LEFT_OUT=""
while IFS= read -r -d '' FILE; do LEFT_OUT+="${LEFT_OUT:+, }$FILE"; done \
  < <(git diff --name-only --no-ext-diff -z -- "${OWN_CHECKED[@]}" 2>/dev/null)
[[ -z "$LEFT_OUT" ]] || say "changes left out of the commit are checked too (the file on disk is what is read): $LEFT_OUT"

# A check that calls git must see the checkout, not the index of the commit in progress.
mapfile -t GIT_VARIABLES < <(git rev-parse --local-env-vars)
unset "${GIT_VARIABLES[@]}" GIT_LITERAL_PATHSPECS
# Colour codes would hide the errors from the parsers.
unset FORCE_COLOR CLICOLOR_FORCE
export NO_COLOR=1

CHECKS_FOCUS="$(printf '%s\n' "${OWN[@]}")"
RUNNING=0
for i in "${RUN[@]}"; do
  if (( RUNNING >= MAX_PARALLEL )); then wait -n; RUNNING=$((RUNNING - 1)); fi
  { run_job "$i" >"$TMP/$i.report" 2>&1 || : >"$TMP/$i.refused"; } &
  RUNNING=$((RUNNING + 1))
done
wait

REFUSED=0
for i in "${RUN[@]}"; do
  cat "$TMP/$i.report"
  [[ ! -e "$TMP/$i.refused" ]] || REFUSED=1
done
(( REFUSED )) || exit "$EX_COMMIT"
say "REFUSED: fix the errors above, stage the fixes and commit again"
exit "$EX_REFUSED"
