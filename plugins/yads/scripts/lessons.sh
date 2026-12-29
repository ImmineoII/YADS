#!/usr/bin/env bash
# Reads what a project has learned: the table of .project/memory/lessons.md, written by the `learn` skill.
#   lessons.sh for <area>...   the lessons in force for these areas (`db`, `backend`, ...), and those of the area `all`
#   lessons.sh list            all of them: waiting for an answer, in force (the most repeated first), and how many were
#                              declined or retired
#   lessons.sh check           the rows that cannot be read, one line each; exit 1 when there is one
#   lessons.sh --help
# A row is `| key | areas | lesson | where | seen | last |`. `where` starts with one of: here (the row is the rule),
# check, facts, contract, standards (the rule is enforced or written there), proposed, declined, retired. A lesson
# whose rule is in `check` is not printed by `for`: a machine watches it. A place followed by `, proposed: <place>` is
# in force, with a stronger one waiting for an answer.
# The file is the one of the current worktree. Exit codes: 0 done, also with no lesson   1 see check   2 wrong arguments
# Stays within bash 3.2 (a stock macOS shell).
set -uo pipefail

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }
wrong_usage() { echo "lessons: $1 (see --help)" >&2; exit 2; }

TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || TOP="${CLAUDE_PROJECT_DIR:-$PWD}"
FILE="$TOP/.project/memory/lessons.md"
OLD="$TOP/.project/memory/gotchas.md"

# Prints each row as tab-separated `key areas lesson where seen last`, and `!<tab>line<tab>reason` for a broken one.
rows() {
  [[ -f "$FILE" ]] || return 0
  awk '
    function trim(s) { gsub(/^[ \t]+|[ \t\r]+$/, "", s); return s }
    !/^[ \t]*\|/ { next }
    { line = $0; gsub(/\t/, " ", line); gsub(/\\\|/, "\001", line); n = split(line, c, "|")
      for (i = 1; i <= n; i++) { c[i] = trim(c[i]); gsub(/\001/, "|", c[i]) } }
    tolower(c[2]) == "key" || c[2] ~ /^:?-+:?$/ { next }
    {
      why = ""
      if (n != 8) why = "it has " (n - 2) " cells, not 6 (write a | in the text as \\|)"
      else if (c[2] !~ /^[a-z0-9][a-z0-9-]*$/) why = "the key is not lower-case letters, digits and -"
      else if (c[2] in seen) why = "the key " c[2] " is used twice"
      else if (c[3] == "" || c[4] == "") why = "the areas or the lesson are empty"
      else if (c[5] !~ /^(here|check|facts|contract|standards|proposed|declined|retired)([^a-z]|$)/) why = "unknown place: " c[5]
      else if (c[6] !~ /^[0-9]+$/) why = "seen is not a number"
      if (n == 8) seen[c[2]] = 1
      if (why != "") print "!\t" NR "\t" why
      else print c[2] "\t" tolower(c[3]) "\t" c[4] "\t" c[5] "\t" c[6] "\t" c[7]
    }' "$FILE"
}

# Says what the table does not show: broken rows, and the pitfalls file of an older version.
notes() {
  rows | awk -F'\t' '$1 == "!" { print "lessons: line " $2 " of lessons.md is not read: " $3 }' >&2
  if [[ -f "$OLD" ]] && grep -q '^[-*] ' "$OLD"; then
    echo "Older pitfalls are still in .project/memory/gotchas.md: read them too (\`learn consolidate\` moves them)."
  fi
}

lessons_for() {
  local wanted
  wanted="$(printf '%s ' "$@" | tr 'A-Z,' 'a-z ')"
  rows | awk -F'\t' -v wanted="$wanted" '
    BEGIN { n = split(wanted, w, " "); for (i = 1; i <= n; i++) want[w[i]] = 1; want["all"] = 1 }
    $1 == "!" || $4 ~ /^(check|proposed|declined|retired)/ { next }
    { hit = 0; m = split($2, a, /[ ,]+/); for (i = 1; i <= m; i++) if (a[i] in want) hit = 1 }
    hit { sub(/, proposed:.*/, "", $4)
      print "- " $3 ($4 ~ /^here/ ? "" : " (" $4 ")") ($5 > 1 ? " [seen " $5 " times]" : "") }'
  notes
}

list() {
  local all
  all="$(rows | grep -v '^!' | sort -t "$(printf '\t')" -k5,5nr -k6,6r -k1,1)"
  if [[ -z "$all" ]]; then echo "No lessons yet."; notes; return; fi
  printf '%s\n' "$all" | awk -F'\t' '
    function show(f) { return "- " f[1] " [" f[2] "] " f[3] " -> " f[4] ", seen " f[5] ", last " f[6] "\n" }
    { split($0, f, "\t") }
    $4 ~ /(^|, )proposed/ { waiting = waiting show(f); w++; if ($4 ~ /^proposed/) next }
    $4 ~ /^declined/ { declined++; next }
    $4 ~ /^retired/ { retired++; next }
    { force = force show(f); k++ }
    END {
      if (w) printf "Waiting for your answer (%d):\n%s", w, waiting
      if (k) printf "In force (%d):\n%s", k, force
      printf "Declined: %d. Retired: %d.\n", declined, retired
    }'
  notes
}

check() {
  local broken
  broken="$(rows | awk -F'\t' '$1 == "!" { print "line " $2 ": " $3 }')"
  [[ -n "$broken" ]] || return 0
  printf '%s\n' "$broken"
  return 1
}

case "${1:-}" in
  for) shift; [[ $# -gt 0 ]] || wrong_usage "for needs an area"; lessons_for "$@" ;;
  list) [[ $# -eq 1 ]] || wrong_usage "list takes no argument"; list ;;
  check) [[ $# -eq 1 ]] || wrong_usage "check takes no argument"; check ;;
  -h|--help) usage ;;
  *) wrong_usage "for, list or check" ;;
esac
