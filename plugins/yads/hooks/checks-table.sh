#!/usr/bin/env bash
# Sourced by the edit hook (lint-and-typecheck.sh), by check-files.sh and by the commit check (check-commit.sh):
# defines functions and variables only, so the checks of an edit, a patch and a commit cannot drift apart.
#   checks_root <folder>           prints the physical root of the project holding <folder>, fails when it is not trusted
#   commit_check_active <root>     succeeds when a commit of that checkout runs check-commit.sh
#   run_checks <root> <entry>...   runs the rows of <root>/.project/facts/checks.tsv that match the entries and
#                                  CHECKS_WHEN, counting them in CHECKS_RUN and listing the failed ones in CHECKS_FAILED
# Row format (tab separated; the last two columns are optional):
#   path-prefix, working-directory, command, when, fresh
#   command  {file} = one file, {files} = every file of the change in one run, as paths relative to the working
#            directory. A row with either is a file check; a row with neither checks the whole project.
#   when     edit, commit or both; `-` or missing: edit for a row with {file}, commit for any other.
#   fresh    <generated folder>:<source file or folder>:<command that generates it>, several separated by `;`, read by
#            check-commit.sh. A row with `fresh` writes its `when` (or `-`): `read` joins two tabs in a row into one.
# Only .ts and .tsx paths match a row. An entry is "+<path>" for a file that exists after the change, "-<path>" for one
# that is gone (deleted, or the source of a rename); paths are relative to the root.

# The commit check, relative to the root of a checkout: what the pre-commit hook runs.
COMMIT_CHECK=.claude/scripts/check-commit.sh

# Prints the physical path of a repository's shared git folder (the same for the main checkout and its worktrees).
# `cd` and `pwd -P` rather than `realpath`, which stock macOS lacks.
git_common_dir() { (cd "$1" 2>/dev/null && cd "$(git rev-parse --git-common-dir 2>/dev/null)" 2>/dev/null && pwd -P); }

# The project is the folder's repository, never the caller's folder: the scripts may run from an installed plugin, and
# a change inside a git worktree runs that worktree's checks. The table runs shell commands, so only the session's own
# project (or one of its worktrees) is trusted: a change in another repository, such as a clone in /tmp, runs nothing.
checks_root() {
  local root
  root="$(git -C "$1" rev-parse --show-toplevel 2>/dev/null || printf '%s' "${CLAUDE_PROJECT_DIR:-}")"
  [[ -n "$root" ]] || return 1
  # Physical, so a project opened through a symlink still matches the physical paths of its files.
  root="$(cd "$root" 2>/dev/null && pwd -P)" || return 1
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" && "$(git_common_dir "$root")" != "$(git_common_dir "$CLAUDE_PROJECT_DIR")" ]]; then
    return 1
  fi
  printf '%s\n' "$root"
}

# True when this bash can run check-commit.sh, which uses `wait -n` and empty arrays under `set -u` (bash 4.4).
bash_runs_commit_check() { (( BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 4) )); }

# True when git's hooks folder for this checkout holds a pre-commit that runs the commit check, and the checkout has
# the script. Git skips a hook that is not executable, so such a one does not count.
commit_check_active() {
  local root="$1" hooks
  bash_runs_commit_check && [[ -f "$root/$COMMIT_CHECK" ]] || return 1
  hooks="$(git -C "$root" rev-parse --git-path hooks 2>/dev/null)" || return 1
  # A relative core.hooksPath starts at the root of the checkout, where git runs the hooks.
  [[ "$hooks" == /* ]] || hooks="$root/$hooks"
  [[ -x "$hooks/pre-commit" && "$(grep -v '^[[:space:]]*#' "$hooks/pre-commit" 2>/dev/null)" == *"$COMMIT_CHECK"* ]]
}

# True for the files the table's checks apply to.
is_typescript() { [[ "$1" == *.ts || "$1" == *.tsx ]]; }

# True when a folder or the file on a path below the root is a symlink: a check given that path would read or fix
# a file outside what was changed.
through_symlink() {
  local path="$1" part
  local -a parts
  IFS=/ read -ra parts <<<"$2"
  for part in "${parts[@]}"; do
    path+="/$part"
    [[ -L "$path" ]] && return 0
  done
  return 1
}

# True for a row that checks named files rather than the whole project.
is_file_check() { [[ "$1" == *"{file}"* || "$1" == *"{files}"* ]]; }

# Prints when a row runs (edit, commit or both) from its command and its `when` column. An unknown value counts as a
# missing one and fails, so the caller can say so.
row_moment() {
  local default=commit
  [[ "$1" == *"{file}"* ]] && default=edit
  case "$2" in
    edit|commit|both) printf '%s\n' "$2" ;;
    ""|-) printf '%s\n' "$default" ;;
    *) printf '%s\n' "$default"; return 1 ;;
  esac
}

# Prints a root-relative path as seen from a row's working directory. The leading ./ (or ../) keeps a name starting
# with `-` from being read as an option.
path_from_workdir() {
  local workdir="${1%/}" rel="$2" part up=""
  local -a parts
  if [[ "$workdir" == . || "$workdir" == /* ]]; then printf './%s\n' "$rel"; return; fi
  if [[ "$rel" == "$workdir/"* ]]; then printf './%s\n' "${rel#"$workdir/"}"; return; fi
  IFS=/ read -ra parts <<<"$workdir"
  for part in "${parts[@]}"; do up+="../"; done
  printf '%s%s\n' "$up" "$rel"
}

# True when a row's tool is not installed for its working directory: for `npx <tool>`, no node_modules/.bin/<tool> from
# there up to the root of the checkout; for any other command, a package.json with no node_modules.
#   dependencies_missing <root> <working directory> <command>
dependencies_missing() {
  local root="$1" dir="$2" cmd="$3" word tool=""
  local -a words
  read -ra words <<<"$cmd"
  if [[ "${words[0]}" == npx ]]; then
    for word in "${words[@]:1}"; do [[ "$word" == -* ]] || { tool="/.bin/$word"; break; }; done
  elif [[ ! -f "$root/$dir/package.json" ]]; then
    return 1
  fi
  dir="$root/$dir"
  while [[ "$dir" == "$root"* ]]; do
    [[ -e "$dir/node_modules$tool" ]] && return 1
    dir="${dir%/*}"
  done
  return 0
}

# Runs a row's command in its working directory: run_row <root> <working directory> <command> [<file>...]. The paths
# are data, never code: they reach the command as positional parameters, so `$(…)`, `;` or spaces in a file name stay
# inert.
run_row() {
  local dir="$1/$2" cmd="$3"
  shift 3
  cmd="${cmd//\{file\}/\"\$1\"}"
  cmd="${cmd//\{files\}/\"\$@\"}"
  (cd "$dir" && bash -c "$cmd" _ "$@" </dev/null 2>&1)
}

# Set by run_checks for callers that report failures: how many rows ran, and one
# "<exit status><TAB><command> (<working directory>)" entry per row that failed.
CHECKS_RUN=0
CHECKS_FAILED=()

# Which rows run_checks runs. Empty (check-files.sh): every row. "edit": the rows for an edit. "edit-and-project": those
# and the project checks, for an edit no commit check will follow; the file checks kept for the commit are left out,
# since the edit has its own.
CHECKS_WHEN=""

# "yes" (the edit hook) leaves out, without a word, a row whose tool is not installed, as in a git worktree: it would fail
# at every edit and say nothing about the code. Empty (check-files.sh) runs it, so the failure shows.
CHECKS_SKIP_MISSING=""

# The changed files whose type errors are shown, one per line, relative to the root (the edit hook sets the edited
# file, check-commit.sh the files of the commit): a whole-project tsc row then shows their errors in full and only
# counts the others, which in a multi-file change are often files not finished yet. Empty (check-files.sh) keeps
# every row's full output.
CHECKS_FOCUS=""

# True for a row that is one plain tsc command over the whole project (no {file}: it reports errors from any file),
# such as "npx tsc --noEmit". A compound or quoted command (another tool's output could be lost) and a row asking for
# pretty output (diagnostics of another shape) are left whole.
PLAIN_TSC='^(npx[[:space:]]+)?([A-Za-z0-9._/-]*/)?tsc([[:space:]]+[^][:space:];&|<>()`$"'\''\\*?{}!#~]+)*$'
is_project_typecheck() {
  [[ "$1" =~ $PLAIN_TSC ]] || return 1
  [[ "$1" != *--pretty* || "$1" == *"--pretty false"* ]]
}

# Reads tsc's plain output on stdin and prints it one tagged line at a time, failing when no line names a file:
#   error<TAB><line>           a diagnostic of a focus file (CHECKS_FOCUS)
#   more<TAB><line>            its continuation lines
#   text<TAB><line>            a line that belongs to no file
#   other<TAB><count><TAB><path>   at the end, the number of errors of each other file (path relative to the root)
# tsc prints "<path>(<line>,<col>): error TS…" with the path relative to its working directory, and indents a
# diagnostic's continuation lines. Paths reach awk through the environment, never -v, which would read backslashes in
# them as escapes.
split_typecheck() {
  FOCUS="$CHECKS_FOCUS" WORKDIR="$1" ROOT="$2" awk '
    # Resolves "." and ".." so "../../shared/x.ts" seen from "review/frontend" compares equal to "shared/x.ts". A ".."
    # that climbs above the root is kept, so a file outside the repository never matches one inside it.
    function normalise(path,   parts, n, i, out, depth, kept) {
      n = split(path, parts, "/"); depth = 0
      for (i = 1; i <= n; i++) {
        if (parts[i] == "" || parts[i] == ".") continue
        if (parts[i] == ".." && depth > 0 && kept[depth] != "..") { depth--; continue }
        kept[++depth] = parts[i]
      }
      out = ""
      for (i = 1; i <= depth; i++) out = out (i > 1 ? "/" : "") kept[i]
      return out
    }
    BEGIN {
      n = split(ENVIRON["FOCUS"], names, "\n")
      for (i = 1; i <= n; i++) focus[names[i]] = 1
      workdir = ENVIRON["WORKDIR"]; root = ENVIRON["ROOT"] "/"; mode = ""
    }
    # The path ends where the "(<line>,<col>): error TS" suffix starts: it may hold "(" itself, as Next.js route
    # groups such as app/(console)/page.tsx do.
    # tsc indents every continuation line, so only a line starting at column 0 can open a diagnostic: an indented
    # line quoting "x.ts(1,2): error TS…" stays part of the diagnostic above it.
    /^[^ \t]/ && match($0, /\([0-9]+,[0-9]+\): (error|warning) TS[0-9]+:/) && RSTART > 1 {
      path = substr($0, 1, RSTART - 1)
      if (index(path, root) == 1) path = substr(path, length(root) + 1)
      else if (path !~ /^\//) {
        path = normalise(workdir "/" path)
        # A row directory outside the repository is absolute: bring the result back to a root-relative path.
        if (workdir ~ /^\//) { path = "/" path; if (index(path, root) == 1) path = substr(path, length(root) + 1) }
      }
      parsed++
      if (path in focus) { mode = "show"; print "error\t" $0; next }
      mode = "other"
      if (!(path in errors)) order[++fileCount] = path
      errors[path]++
      next
    }
    /^[ \t]/ && mode != "" { if (mode == "show") print "more\t" $0; next }
    NF { mode = ""; print "text\t" $0 }
    END {
      for (i = 1; i <= fileCount; i++) printf "other\t%d\t%s\n", errors[order[i]], order[i]
      exit parsed ? 0 : 1
    }'
}

# The edit hook's form of split_typecheck: the focus file's diagnostics and the lines of no file in full, one count
# line for the errors of other files.
summarise_typecheck() {
  local split status
  split="$(split_typecheck "$1" "$2")"
  status=$?
  awk -F'\t' '
    NF < 2 { next }
    $1 == "other" { errors += $2; files++; next }
    { sub(/^[a-z]+\t/, ""); print }
    END { if (errors) printf "%d errors in %d other files (run the layer typecheck to see them)\n", errors, files }
  ' <<<"$split"
  return "$status"
}

# Prints a row's working directory as tsc sees it, relative to the root when inside it: tsc reports paths from its
# physical working directory, so a symlinked row directory is resolved first.
physical_workdir() {
  local physical
  physical="$(cd "$1/$2" && pwd -P)"
  printf '%s\n' "${physical#"$1/"}"
}

# Runs one row's command in its working directory on the given files, labelled like the edit hook's output, and records
# its status.
run_check() {
  local root="$1" workdir="$2" cmd="$3"
  shift 3
  local shown status output summary
  shown="${cmd//\{file\}/"$*"}"
  shown="${shown//\{files\}/"$*"} ($workdir)"
  if [[ -n "$CHECKS_FOCUS" ]] && is_project_typecheck "$cmd"; then
    output="$(run_row "$root" "$workdir" "$cmd")"
    status=$?
    CHECKS_RUN=$((CHECKS_RUN + 1))
    if (( status == 0 )); then
      echo "[hook] $shown: no errors"
      return 0
    fi
    CHECKS_FAILED+=("$status"$'\t'"$shown")
    echo "[hook] $shown"
    if summary="$(summarise_typecheck "$(physical_workdir "$root" "$workdir")" "$root" <<<"$output")"; then
      [[ -z "$summary" ]] || sed 's/^/[check] /' <<<"$summary"
      return 0
    fi
    # Diagnostics the summary cannot place (pretty, possibly coloured output from a tsconfig's "pretty": true;
    # project-level errors with no file) are shown whole rather than cut to their last lines.
    # No pipe into `grep -q`: under pipefail its early exit fails the pipe and would hide the diagnostics.
    if [[ "$(sed $'s/\033\\[[0-9;]*m//g' <<<"$output")" =~ error\ TS[0-9] ]]; then
      sed 's/^/[check] /' <<<"$output"
      return 0
    fi
    # A failing tsc with no diagnostic in its output (missing binary, crash, silence) is shown as it is, so a
    # broken tool never passes for a clean run.
    echo "[check] exit $status, no parseable errors; last lines:"
    if [[ -n "$output" ]]; then tail -n 20 <<<"$output" | sed 's/^/[check] /'; else echo "[check] no output"; fi
    return 0
  fi
  echo "[hook] $shown"
  run_row "$root" "$workdir" "$cmd" "$@" | sed 's/^/[check] /'
  status="${PIPESTATUS[0]}"
  CHECKS_RUN=$((CHECKS_RUN + 1))
  (( status == 0 )) || CHECKS_FAILED+=("$status"$'\t'"$shown")
  return 0
}

# A row with {file} runs once per surviving file under its prefix, one with {files} once for all of them; a row with
# neither (a whole-project typecheck) runs once per working directory and command when any entry, gone ones included,
# is under its prefix.
run_checks() {
  local root="$1"; shift
  local table="$root/.project/facts/checks.tsv" prefix workdir cmd when fresh moment entry rel key matched file seen=$'\n'
  local -a files
  [[ -f "$table" ]] || return 0
  # `fresh` is read only to keep it out of `when`.
  # shellcheck disable=SC2034
  while IFS=$'\t' read -r prefix workdir cmd when fresh; do
    [[ -z "$prefix" || "$prefix" == \#* ]] && continue
    [[ -d "$root/$workdir" ]] || continue
    matched=0 files=()
    for entry in "$@"; do
      rel="${entry:1}"
      is_typescript "$rel" && [[ "$rel" == "$prefix"* ]] || continue
      matched=1
      [[ "$entry" == +* ]] && files+=("$(path_from_workdir "$workdir" "$rel")")
    done
    (( matched )) || continue
    moment="$(row_moment "$cmd" "$when")" \
      || echo "[hook] checks.tsv: '$when' is not edit, commit, both or -; the row counts as $moment: $cmd ($workdir)"
    if [[ -n "$CHECKS_WHEN" && "$moment" == commit ]]; then
      [[ "$CHECKS_WHEN" == edit-and-project ]] && ! is_file_check "$cmd" || continue
    fi
    [[ "$CHECKS_SKIP_MISSING" == yes ]] && dependencies_missing "$root" "$workdir" "$cmd" && continue
    if is_file_check "$cmd"; then
      (( ${#files[@]} )) || continue
      if [[ "$cmd" == *"{files}"* ]]; then
        run_check "$root" "$workdir" "$cmd" "${files[@]}"
      else
        for file in "${files[@]}"; do run_check "$root" "$workdir" "$cmd" "$file"; done
      fi
      continue
    fi
    key="$workdir"$'\t'"$cmd"
    [[ "$seen" == *$'\n'"$key"$'\n'* ]] && continue
    seen+="$key"$'\n'
    run_check "$root" "$workdir" "$cmd"
  done < "$table"
}
