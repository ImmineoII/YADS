#!/usr/bin/env bash
# Prints project facts for skills from .project/facts/, or proposes them for a new repository.
#   project-info.sh get <file>[.<key>]   fact value, or the whole file when no key
#   project-info.sh get <file>#<words>   only the sections whose heading contains a word (comma-separated, case-insensitive)
#   project-info.sh sections <file>      the headings of a fact file
#   project-info.sh capability [<key>]   the value of one capability, or every `key: value` when no key
#   project-info.sh list                 files and keys available
#   project-info.sh detect [--write]     draft facts from the repository; --write creates only missing files
#   project-info.sh requirements [--all] [--setup-root <dir>]
#                                        every fact, section and .project file the skills read, and whether it exists
#                                        (missing ones only unless --all, which also prints those turned off by a
#                                        capability as `off`; exit 1 when something is missing or a capability is
#                                        invalid); the skills, agents and hooks scanned are those of <dir> (an installed
#                                        plugin's root), else of the folder above this script
# A fact whose capability is off reads as `disabled (<capability>: <value>)`, whether or not it exists; a whole file
# read leaves out its disabled keys and sections.
# The repository is the git top level of the current directory, else $CLAUDE_PROJECT_DIR, else two folders above
# this script when it sits in a .claude/scripts/ folder: a copy in another repository reads that repository's facts.
# One file is not the project's: `layer-skill-contract` holds the setup's own rules and is read from the contract/ folder of
# the setup beside this script, else of the installed plugin ($YADS_PLUGIN_ROOT, exported by its session-start hook). A
# copy in .project/facts/, which older versions made, is read only when neither is there. The optional
# .project/facts/project-contract.md extends it: a section there is printed after the contract's section of that heading.
# Stays within bash 3.2: the plugin install also runs on a stock macOS shell.
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

die() { echo "project-info: $*" >&2; exit 1; }

# The capabilities and their choices; the first choice is the default and today's behaviour.
# Adding a capability = one line here, its rows in disabled_table and its line in the capabilities.md template.
capability_table() {
  cat <<'EOF'
branching two-branch trunk
docs hosted markdown none
design artifacts none
ci github-actions none
unit-tests on off
integration-tests on off
e2e ci local off
e2e-local-runs build merge
containers on off
env manifest example
seed on off
release on off
EOF
}

# The facts each capability value turns off: "<capability> <value|value> <fact>". A fact is a whole file (`seed`), a
# key or key prefix (`tooling.e2e-*`) or a section heading word (`tooling#Versions`).
disabled_table() {
  cat <<'EOF'
docs none docs-map
docs none tooling#Docs impact
docs markdown|none integrations.docs-registry
docs markdown|none integrations.docs-root-id
docs hosted|none integrations.docs-dir
design none design
design none integrations.design-*
ci none git-flow.ci-gate-check
ci none tooling.ci-gate-check
ci none tooling.ci-workflow
ci none integrations.ci-docs
ci none tooling#GitHub Actions
ci none tooling#CI failure
ci none tooling#Versions
e2e off tooling.e2e-*
e2e off tooling.test-email-domain
e2e off tooling#End-to-end stack
e2e local tooling.e2e-ci-gate
e2e local tooling.e2e-full-label
e2e local tooling.e2e-report-artifacts
e2e local tooling.e2e-never-local
e2e ci tooling.e2e-local-command
containers off tooling#Containers
env example tooling.env-manifest
seed off seed
release off release
EOF
}

# The one section of a turned-off file that stays readable: api-contract and contract-reviewer read it in any project.
ALWAYS_READ_FILE=release
ALWAYS_READ_WORD="api contract check"

# Prints the repository root, or fails naming why none was found.
find_root() {
  local top
  if top="$(git rev-parse --show-toplevel 2>/dev/null)" && [[ -n "$top" ]]; then printf '%s\n' "$top"; return; fi
  if [[ -n "${CLAUDE_PROJECT_DIR:-}" && -d "$CLAUDE_PROJECT_DIR" ]]; then printf '%s\n' "$CLAUDE_PROJECT_DIR"; return; fi
  if [[ "$HERE" == */.claude/scripts ]]; then printf '%s\n' "${HERE%/.claude/scripts}"; return; fi
  die "no repository root: not in a git repository, CLAUDE_PROJECT_DIR is not set and this script is not in a .claude/scripts/ folder"
}

ROOT="$(find_root)" || exit 1
DIR="$ROOT/.project/facts"
SETUP_ROOT="$(dirname "$HERE")"
CONTRACT=layer-skill-contract
EXTENSION=project-contract

# Prints the path of a fact file, whether or not it exists.
fact_path() {
  local root
  if [[ "$1" == "$CONTRACT" ]]; then
    for root in "$SETUP_ROOT" "${YADS_PLUGIN_ROOT:-}"; do
      if [[ -n "$root" && -f "$root/contract/$CONTRACT.md" ]]; then printf '%s\n' "$root/contract/$CONTRACT.md"; return; fi
    done
  fi
  printf '%s\n' "$DIR/$1.md"
}

# Prints the project's own rules for the contract, if any: the sections matching the words $1, or all of them without $1.
contract_extension() {
  local path="$DIR/$EXTENSION.md" text
  [[ -f "$path" ]] || return 0
  if [[ -n "${1:-}" ]]; then text="$(print_sections "$path" "$1")"; else text="$(sed '/^# /d' "$path")"; fi
  [[ -z "${text//[[:space:]]/}" ]] || printf '\n**Rules of this project** (they add to the rules above, and win where the two differ):\n\n%s\n' "$text"
}

# Prints the headings of the extension that the contract does not have: no skill ever asks for them.
unread_extension_headings() {
  [[ -f "$DIR/$EXTENSION.md" && -f "$(fact_path "$CONTRACT")" ]] || return 0
  grep -E '^##+ ' "$DIR/$EXTENSION.md" | tr -d '\r' | sed -E 's/[[:space:]]+$//' \
    | grep -vxF -- "$(grep -E '^##+ ' "$(fact_path "$CONTRACT")")" | sed -E 's/^#+ //'
}

# Fails naming what to do when a fact file is not there.
no_fact_file() {
  [[ "$1" != "$CONTRACT" ]] || die "the layer-skill contract was not found: it comes with the yads plugin, so start a new session with the plugin enabled"
  die "no fact file '$1' in .project/facts/ (run: project-info.sh list)"
}

# Prints the sections of $1 whose heading contains any of the comma-separated words in $2.
# The file's `# ` title never matches: it would select the whole file.
# Awk rule shared by the section readers: `# comment` in a code fence is not a heading, so `!fence_len` guards the
# heading rule. As in CommonMark, a marker may be indented up to 3 spaces, a backtick fence has no backtick after its
# marker (that is inline code), and a fence closes only on the marker that opened it, at least as long and alone on its
# line, which keeps a nested fence inside a longer one from flipping the state.
TRACK_FENCE='
  /^ ? ? ?(```|~~~)/ {
    fence_line = $0; sub(/^ +/, "", fence_line)
    match(fence_line, /^(`+|~+)/)
    marker_len = RLENGTH; marker_char = substr(fence_line, 1, 1); after_marker = substr(fence_line, marker_len + 1)
    if (!fence_len) {
      if (marker_char != "`" || after_marker !~ /`/) { fence_len = marker_len; fence_char = marker_char }
    } else if (marker_char == fence_char && marker_len >= fence_len && after_marker ~ /^[[:space:]]*$/) fence_len = 0
  }
'

print_sections() {
  awk -v words="$2" "$TRACK_FENCE"'
    BEGIN { n = split(tolower(words), w, ",") }
    !fence_len && /^#+ / {
      match($0, /^#+/); lvl = RLENGTH
      if (on && lvl <= onlvl) on = 0
      if (!on && lvl > 1) {
        h = tolower($0)
        for (i = 1; i <= n; i++) if (w[i] != "" && index(h, w[i])) { on = 1; onlvl = lvl; break }
      }
    }
    on { print }
  ' "$1"
}

cmd_sections() {
  local file="${1:-}"
  [[ -n "$file" ]] || die "usage: sections <file>"
  local path; path="$(fact_path "$file")"
  [[ -f "$path" ]] || die "no fact file '$file' in .project/facts/"
  grep -E '^#+ ' "$path"
}

lowercase() { printf '%s' "$1" | tr '[:upper:]' '[:lower:]'; }

# Prints the value of a `key: value` line of a fact file with no capability applied, CR removed; empty when absent.
raw_fact() {
  local path="$DIR/$1.md"
  [[ -f "$path" ]] || return 0
  grep -m1 -E "^${2//./\\.}:[[:space:]]" "$path" | sed -E 's/^[^:]*:[[:space:]]*//' | tr -d '\r'
}

# The first word of a fact, in lower case: `none (no runners)` reads as `none`.
first_word() {
  local word="${1%%[[:space:]]*}"
  lowercase "${word%%(*}"
}

# A branch name from a fact, case kept: `main (trunk)` and `main(trunk)` read as `main`.
branch_name() {
  local name="${1%%[[:space:]]*}"
  printf '%s' "${name%%(*}"
}

# Prints the capability as written in capabilities.md, without its annotation; empty when not written.
written_capability() {
  local value
  value="$(raw_fact capabilities "$1")"
  value="${value%%[[:space:]]*}"
  printf '%s' "${value%%(*}"
}

# Prints the choices of a capability separated by spaces; fails on an unknown key.
capability_choices() {
  local key choices
  while read -r key choices; do
    [[ "$key" == "$1" ]] && { printf '%s' "$choices"; return 0; }
  done < <(capability_table)
  return 1
}

is_choice() {
  case " $(capability_choices "$1") " in *" $2 "*) return 0 ;; esac
  return 1
}

# The value of a capability no file states, from the facts of a repository set up before capabilities existed.
default_capability() {
  local fact
  case "$1" in
    docs)
      fact="$(raw_fact integrations docs-tool)"
      case "$(lowercase "$fact")" in
        '') echo hosted ;;
        none|none[[:space:]]*|none\(*) echo none ;;
        *markdown*) echo markdown ;;
        *) echo hosted ;;
      esac ;;
    design)
      fact="$(raw_fact integrations design-tool)"
      if [[ "$(first_word "$fact")" == none ]]; then echo none; else echo artifacts; fi ;;
    ci)
      fact="$(raw_fact git-flow ci-gate-check)"
      if [[ "$(first_word "$fact")" == none ]]; then echo none; else echo github-actions; fi ;;
    branching)
      fact="$(branch_name "$(raw_fact git-flow protected-branch)")"
      if [[ -n "$fact" && "$fact" == "$(branch_name "$(raw_fact git-flow integration-branch)")" ]]; then echo trunk; else echo two-branch; fi ;;
    e2e)
      if [[ "$(effective_capability ci)" == none ]]; then echo off; else echo ci; fi ;;
    *)
      local choices
      choices="$(capability_choices "$1")"
      echo "${choices%% *}" ;;
  esac
}

# Prints the value in force: as written when it is one of the choices, otherwise the default. Used where an invalid
# value must not stop a read; `capability` and `requirements` are the commands that report it.
effective_capability() {
  local written
  written="$(written_capability "$1")"
  if [[ -n "$written" ]] && is_choice "$1" "$written"; then printf '%s\n' "$written"; else default_capability "$1"; fi
}

cmd_capability() {
  local key="${1:-}" written line
  if [[ -z "$key" ]]; then
    while read -r line _; do
      cmd_capability "$line" | sed "s/^/$line: /" || exit 1
    done < <(capability_table)
    return
  fi
  capability_choices "$key" >/dev/null \
    || die "unknown capability '$key' (choose: $(capability_table | awk '{ printf "%s%s", sep, $1; sep = ", " }'))"
  written="$(written_capability "$key")"
  if [[ -n "$written" ]] && ! is_choice "$key" "$written"; then
    die "invalid value '$written' for capability '$key' (choose: $(capability_choices "$key" | sed 's/ /, /g'))"
  fi
  effective_capability "$key"
}

# Rows of disabled_table in force, as "<reason><TAB><fact>", computed once per run.
DISABLED_ROWS=()
DISABLED_LOADED=""
load_disabled() {
  [[ -n "$DISABLED_LOADED" ]] && return
  DISABLED_LOADED=1
  local cap values fact value seen="" pair
  while read -r cap values fact; do
    case " $seen " in
      *" $cap="*) pair="${seen##*" $cap="}"; value="${pair%% *}" ;;
      *) value="$(effective_capability "$cap")"; seen="$seen $cap=$value" ;;
    esac
    case "|$values|" in
      *"|$value|"*) DISABLED_ROWS+=("$cap: $value"$'\t'"$fact") ;;
    esac
  done < <(disabled_table)
  # layers#Tests has three owners, so it is not a row of the table: it goes only when no test level is left.
  if [[ "$(effective_capability unit-tests)" == off && "$(effective_capability integration-tests)" == off \
        && "$(effective_capability e2e)" == off ]]; then
    DISABLED_ROWS+=("unit-tests, integration-tests, e2e: off"$'\t'"layers#Tests")
  fi
}

# Prints why a fact reference is turned off and succeeds; fails when it is readable.
disabled_reason() {
  local spec="$1" file="${1%%[.#]*}" word="" row reason fact table_file table_word
  [[ "$spec" == *#* ]] && word="$(lowercase "${spec#*#}")"
  load_disabled
  for row in ${DISABLED_ROWS[@]+"${DISABLED_ROWS[@]}"}; do
    reason="${row%%$'\t'*}"; fact="${row#*$'\t'}"
    case "$fact" in
      *#*)
        table_file="${fact%%#*}"; table_word="$(lowercase "${fact#*#}")"
        [[ "$table_file" == "$file" && -n "$word" ]] || continue
        # Either side may be the longer one: `Versions` asks for that heading, `ci` for a part of `CI failure`.
        if [[ "$word" == *"$table_word"* || "$table_word" == *"$word"* ]]; then printf '%s\n' "$reason"; return 0; fi ;;
      *.*)
        # shellcheck disable=SC2053  # the table's right side is a glob on purpose (tooling.e2e-*)
        if [[ "$spec" == $fact ]]; then printf '%s\n' "$reason"; return 0; fi ;;
      *)
        [[ "$fact" == "$file" ]] || continue
        if [[ "$file" == "$ALWAYS_READ_FILE" && -n "$word" && ( "$word" == *"$ALWAYS_READ_WORD"* || "$ALWAYS_READ_WORD" == *"$word"* ) ]]; then
          continue
        fi
        printf '%s\n' "$reason"; return 0 ;;
    esac
  done
  return 1
}

# Copies a fact file's text from stdin, dropping the keys and sections of file $1 that are turned off.
drop_disabled() {
  local file="$1" row fact keys="" words=""
  load_disabled
  for row in ${DISABLED_ROWS[@]+"${DISABLED_ROWS[@]}"}; do
    fact="${row#*$'\t'}"
    case "$fact" in
      "$file#"*) words="$words${words:+,}${fact#*#}" ;;
      "$file."*) keys="$keys${keys:+,}${fact#*.}" ;;
    esac
  done
  if [[ -z "$keys$words" ]]; then cat; return; fi
  KEYS="$keys" WORDS="$words" awk "$TRACK_FENCE"'
    BEGIN {
      nk = split(ENVIRON["KEYS"], k, ",")
      nw = split(tolower(ENVIRON["WORDS"]), w, ",")
    }
    function key_off(name, i, p) {
      for (i = 1; i <= nk; i++) {
        p = k[i]
        if (p ~ /\*$/) { sub(/\*$/, "", p); if (index(name, p) == 1) return 1 }
        else if (name == p) return 1
      }
      return 0
    }
    !fence_len && /^#+ / {
      match($0, /^#+/); lvl = RLENGTH
      if (off && lvl <= offlvl) off = 0
      if (!off && lvl > 1) {
        h = tolower($0)
        for (i = 1; i <= nw; i++) if (w[i] != "" && index(h, w[i])) { off = 1; offlvl = lvl; break }
      }
    }
    off { next }
    /^[A-Za-z0-9_.-]+:[[:space:]]/ { name = $0; sub(/:.*/, "", name); if (key_off(name)) next }
    { print }
  '
}

# Reads `get <file>#<words>`: each word resolves on its own, a turned-off word prints its reason after the sections.
get_sections() {
  local spec="$1" file="${1%%#*}" words="${1#*#}" word reason enabled="" notices="" out="" rest
  rest="$words,"
  load_disabled  # here, not in the subshells below, which would each compute it again
  while [[ -n "$rest" ]]; do
    word="${rest%%,*}"; rest="${rest#*,}"
    if reason="$(disabled_reason "$file#$word")"; then notices="${notices}disabled ($reason)"$'\n'
    else enabled="$enabled${enabled:+,}$word"; fi
  done
  if [[ -n "$enabled" ]]; then
    local path; path="$(fact_path "$file")"
    if [[ -f "$path" ]]; then out="$(print_sections "$path" "$enabled" | drop_disabled "$file")"
    elif [[ -z "$notices" ]]; then no_fact_file "$file"; fi
    if [[ -z "$out" && -z "$notices" ]]; then die "no section matching '$enabled' in $file.md (run: project-info.sh sections $file)"; fi
  fi
  [[ -n "$out" ]] && printf '%s\n' "$out"
  [[ "$file" != "$CONTRACT" || -z "$enabled" ]] || contract_extension "$enabled"
  [[ -n "$notices" ]] && printf '%s' "$notices"
  return 0
}

cmd_get() {
  local spec="${1:-}"
  [[ -n "$spec" ]] || die "usage: get <file>[.<key>|#<words>]"
  if [[ "$spec" == *#* ]]; then get_sections "$spec"; return; fi
  local reason
  if reason="$(disabled_reason "$spec")"; then
    printf 'disabled (%s)\n' "$reason"
    # A whole-file read of the file with an always-readable section keeps that section.
    if [[ "$spec" == "$ALWAYS_READ_FILE" && -f "$DIR/$spec.md" ]]; then print_sections "$DIR/$spec.md" "$ALWAYS_READ_WORD"; fi
    return
  fi
  local file="${spec%%.*}" key=""
  [[ "$spec" == *.* ]] && key="${spec#*.}"
  local path; path="$(fact_path "$file")"
  [[ -f "$path" ]] || path="$DIR/$file"
  [[ -f "$path" ]] || no_fact_file "$file"
  if [[ -z "$key" ]]; then
    drop_disabled "$file" <"$path"
    [[ "$file" != "$CONTRACT" ]] || contract_extension
    return
  fi
  local value
  value="$(grep -m1 -E "^${key//./\\.}:[[:space:]]" "$path" | sed -E 's/^[^:]*:[[:space:]]*//')"
  [[ -n "$value" ]] || die "key '$key' not found in $(basename "$path")"
  printf '%s\n' "$value"
}

cmd_list() {
  [[ -d "$DIR" ]] || die ".project/facts/ does not exist (run: project-info.sh detect)"
  local f
  for f in "$DIR"/*; do
    echo "$(basename "${f%.md}"):"
    grep -E '^[A-Za-z0-9_.-]+:[[:space:]]' "$f" | sed -E 's/^([^:]*):.*/  \1/'
  done
}

detect_layers() {
  local m dir
  while IFS= read -r m; do
    dir="$(dirname "$m")"; dir="${dir#./}"
    echo "- ${dir:-.}: $(basename "$m")"
  done < <(cd "$ROOT" && find . -maxdepth 3 -not -path '*/node_modules/*' -not -path './.git/*' \
    \( -name package.json -o -name pyproject.toml -o -name go.mod -o -name Cargo.toml -o -name pom.xml -o -name Gemfile -o -name composer.json \) | sort)
}

detect_draft() {
  local name; name="$(basename "$ROOT")"
  echo "## overview.md"
  echo "name: $name"
  echo "purpose: (fill in)"
  echo "default-branch: $(git -C "$ROOT" symbolic-ref --short refs/remotes/origin/HEAD 2>/dev/null | sed 's#origin/##' || true)"
  echo
  echo "## layers.md (manifests found)"
  detect_layers
  echo
  echo "## schema / ORM files"
  (cd "$ROOT" && find . -maxdepth 5 -not -path '*/node_modules/*' \( -name schema.prisma -o -name alembic.ini -o -name 'models.py' -o -name '*.sql' \) | head -10 | sed 's/^/- /')
  echo
  echo "## compose / CI"
  (cd "$ROOT" && ls docker-compose*.y*ml compose*.y*ml 2>/dev/null | sed 's/^/- /'; ls .github/workflows 2>/dev/null | sed 's#^#- .github/workflows/#')
  echo
  echo "## test / lint scripts (package.json)"
  (cd "$ROOT" && find . -maxdepth 3 -name package.json -not -path '*/node_modules/*' | sort | while read -r p; do
    echo "- $p: $(grep -oE '"(test|lint|typecheck|build)":[[:space:]]*"[^"]*"' "$p" | tr '\n' ' ')"
  done)
  echo
  echo "## git-flow.md (remote branches)"
  git -C "$ROOT" branch -r 2>/dev/null | sed 's/^ */- /' | head -20
}

cmd_detect() {
  if [[ "${1:-}" != "--write" ]]; then detect_draft; return; fi
  mkdir -p "$DIR"
  local f created=0
  for f in overview layers conventions git-flow integrations docs-map; do
    [[ -f "$DIR/$f.md" ]] && continue
    printf '# %s\n\nRead by skills through `.claude/scripts/project-info.sh get %s[.<key>]`. Facts are `key: value` lines.\n\n' "$f" "$f" > "$DIR/$f.md"
    if [[ "$f" == overview ]]; then
      printf 'name: %s\npurpose: (fill in)\n\n' "$(basename "$ROOT")" >> "$DIR/$f.md"
      detect_layers >> "$DIR/$f.md"
    fi
    created=$((created + 1)); echo "created .project/facts/$f.md"
  done
  if [[ ! -f "$DIR/checks.tsv" ]]; then
    printf '# path-prefix\tworking-directory\tcommand ({file} = one path relative to the working directory, {files} = all of them)\twhen (edit, commit, both or -)\tfresh (<generated folder>:<source>:<command>)\n' > "$DIR/checks.tsv"
    created=$((created + 1)); echo "created .project/facts/checks.tsv"
  fi
  echo "$created file(s) created; existing files were left untouched. Review and fill in the facts."
}

# The files whose `get` calls define what the project must provide: every skill, agent and hook of the setup, and the
# repository's two CLAUDE.md. Prints "<base dir><TAB><path below it>".
requirement_sources() {
  local f
  while IFS= read -r f; do printf '%s\t%s\n' "$SETUP_ROOT" "$f"; done \
    < <(cd "$SETUP_ROOT" && find skills agents hooks contract -type f \( -name '*.md' -o -name '*.sh' \) -not -path '*/node_modules/*' 2>/dev/null)
  while IFS= read -r f; do printf '%s\t%s\n' "$ROOT" "$f"; done < <(cd "$ROOT" && ls .claude/CLAUDE.md CLAUDE.md 2>/dev/null)
}

# Prints "<ref><TAB><source file>" for each fact reference: file.key, file#word (one per heading word) and whole files.
requirement_refs() {
  local base f path
  while IFS=$'\t' read -r base f; do
    path="$base/$f"
    grep -oE 'get [a-z][a-z-]*\.[A-Za-z0-9_-]*[A-Za-z0-9_]' "$path" | sed -E 's/^get //' | sed "s|$|	$f|"
    grep -oE 'get "[a-z][a-z-]*#[^"<]+"' "$path" | sed -E 's/^get "//; s/"$//' \
      | awk -F'#' -v src="$f" '{ n = split($2, w, ","); for (i = 1; i <= n; i++) { gsub(/^ +| +$/, "", w[i]); print $1 "#" w[i] "\t" src } }'
    grep -oE '(project-info\.sh get [a-z][a-z-]*[`[:space:]),]|`get [a-z][a-z-]*`)' "$path" \
      | sed -E 's/^`?(project-info\.sh )?get //; s/[`[:space:]),]+$//' | sed "s|$|	$f|"
  done < <(requirement_sources)
  printf '%s\t%s\n' memory/current-state.md fixed memory/history.md fixed memory/decisions.md fixed \
    memory/lessons.md fixed memory/pending.md fixed features/backlog.md fixed features/backlog-done.md fixed \
    ./README.md fixed facts/checks.tsv fixed \
    facts/capabilities.md fixed
}

# Prints an `invalid` line per configuration error and a `warning` line per doubtful combination. A rule between two
# capabilities needs its first one written in the file; the other may follow the facts (see default_capability).
# Succeeds when nothing is invalid.
check_capabilities() {
  local key choices written bad=0
  while read -r key choices; do
    written="$(written_capability "$key")"
    if [[ -n "$written" ]] && ! is_choice "$key" "$written"; then
      printf "invalid  %s: '%s' is not one of: %s\n" "$key" "$written" "${choices// /, }"; bad=1
    fi
  done < <(capability_table)
  if [[ "$(written_capability e2e)" == ci && "$(effective_capability ci)" == none ]]; then
    echo "invalid  e2e: ci needs CI, but ci: none (choose e2e: local or off, or a CI)"; bad=1
  fi
  local branching protected integration
  branching="$(written_capability branching)"
  protected="$(branch_name "$(raw_fact git-flow protected-branch)")"
  integration="$(branch_name "$(raw_fact git-flow integration-branch)")"
  if [[ -n "$protected" && -n "$integration" ]]; then
    if [[ "$branching" == trunk && "$protected" != "$integration" ]]; then
      printf 'invalid  branching: trunk, but protected-branch (%s) differs from integration-branch (%s)\n' "$protected" "$integration"; bad=1
    elif [[ "$branching" == two-branch && "$protected" == "$integration" ]]; then
      printf 'invalid  branching: two-branch, but protected-branch and integration-branch are both %s\n' "$protected"; bad=1
    fi
  fi
  if [[ "$(effective_capability e2e)" != off ]]; then
    [[ "$(effective_capability seed)" == off ]] && echo "warning  e2e is on with seed: off: journeys build their own data"
    [[ "$(effective_capability containers)" == off ]] && echo "warning  e2e is on with containers: off: the e2e stack runs without containers"
  fi
  return "$bad"
}

# Succeeds when one reference resolves: a key, a heading word, a whole fact file, or a fixed .project path.
requirement_met() {
  local ref="$1"
  case "$ref" in
    */*) [[ -e "$ROOT/.project/$ref" ]] ;;
    *#*) [[ -f "$(fact_path "${ref%%#*}")" && -n "$(print_sections "$(fact_path "${ref%%#*}")" "${ref#*#}")" ]] ;;
    *.*) (cmd_get "$ref") >/dev/null 2>&1 ;;  # a subshell: cmd_get exits through die on a missing key
    *)   [[ -f "$(fact_path "$ref")" || -f "$DIR/$ref" ]] ;;
  esac
}

cmd_requirements() {
  local all="" ref users missing=0 invalid=0 reason
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --all) all="--all" ;;
      --setup-root)
        [[ -d "${2:-}" ]] || die "--setup-root needs an existing folder (got '${2:-}')"
        SETUP_ROOT="$(cd "$2" && pwd)"; shift ;;
      *) die "usage: requirements [--all] [--setup-root <dir>]" ;;
    esac
    shift
  done
  # A copy in a repository that installed the setup as a plugin has no skills beside it: scanning nothing would
  # report a false "0 missing".
  [[ -d "$SETUP_ROOT/skills" ]] || die "no skills/ folder in $SETUP_ROOT: pass --setup-root <the setup's or plugin's root>"
  check_capabilities || invalid=1
  if [[ -f "$DIR/$CONTRACT.md" && "$(fact_path "$CONTRACT")" != "$DIR/$CONTRACT.md" ]]; then
    echo "warning  .project/facts/$CONTRACT.md is not used any more: the contract comes with the setup"
  fi
  load_disabled  # here, not in the subshells below, which would each compute it again
  while IFS= read -r ref; do
    [[ -z "$ref" ]] || echo "warning  .project/facts/$EXTENSION.md: '$ref' is not a section of the contract, so no skill reads it"
  done < <(unread_extension_headings)
  while IFS=$'\t' read -r ref users; do
    if reason="$(disabled_reason "$ref")"; then
      [[ "$all" == "--all" ]] && printf 'off      %-45s %s (%s)\n' "$ref" "$users" "$reason"
    elif requirement_met "$ref"; then
      [[ "$all" == "--all" ]] && printf 'ok       %-45s %s\n' "$ref" "$users"
    else
      printf 'missing  %-45s %s\n' "$ref" "$users"; missing=$((missing + 1))
    fi
  done < <(requirement_refs | awk -F'\t' '{ sub(/^(\.claude\/)?(skills|agents|hooks)\//, "", $2); sub(/\/SKILL\.md$|\.md$|\.sh$/, "", $2)
                                            if (!seen[$1 FS $2]++) u[$1] = ($1 in u) ? u[$1] ", " $2 : $2 }
                                          END { for (r in u) print r "\t" u[r] }' | sort)
  echo "$missing missing"
  [[ $missing -eq 0 && $invalid -eq 0 ]]
}

case "${1:-}" in
  get) shift; cmd_get "$@" ;;
  capability) shift; cmd_capability "$@" ;;
  requirements) shift; cmd_requirements "$@" ;;
  sections) shift; cmd_sections "$@" ;;
  list) cmd_list ;;
  detect) shift; cmd_detect "$@" ;;
  *) die "usage: project-info.sh get <file>[.<key>|#<words>] | sections <file> | capability [<key>] | list | detect [--write] | requirements [--all] [--setup-root <dir>]" ;;
esac
