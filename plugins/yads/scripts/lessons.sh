#!/usr/bin/env bash
# Reads what a project has learned: the table of .project/memory/lessons.md, written by the `learn` skill.
#   lessons.sh for <area>...   the lessons in force for these areas (`db`, `backend`, ...), and those of the area `all`;
#                              then the files of fixes for these areas, one line each: open one when its symptom appears
#   lessons.sh find <text>...  what is known about a symptom: the fixes and lessons that hold every text given (any case)
#   lessons.sh list            all of them: waiting for an answer, in force (the most repeated first), and how many were
#                              declined or retired
#   lessons.sh check           the rows and files of fixes that cannot be read, one line each; exit 1 when there is one.
#                              Then the lessons that are too long, in one line that does not change the exit code
#   lessons.sh --help
# A row is `| key | areas | lesson | where | seen | last |`. `where` starts with one of: here (the row is the rule),
# check, facts, contract, standards, skill (the rule is enforced or written there), proposed, declined, retired. A lesson
# whose rule is in `check` is not printed by `for`: a machine watches it. A place followed by `, proposed: <place>` is
# in force, with a stronger one waiting for an answer.
# Fixes needed only when a symptom appears are in .project/memory/troubleshooting/<topic>.md: `description` and `areas`
# in the frontmatter, then one `## <symptom>` section each.
# The files are those of the current worktree. Exit codes: 0 done, also with no lesson   1 see check   2 wrong arguments
# Stays within bash 3.2 (a stock macOS shell).
set -uo pipefail

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }
wrong_usage() { echo "lessons: $1 (see --help)" >&2; exit 2; }

TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || TOP="${CLAUDE_PROJECT_DIR:-$PWD}"
FILE="$TOP/.project/memory/lessons.md"
FIXES="$TOP/.project/memory/troubleshooting"
MAX_WORDS=40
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
      else if (c[5] !~ /^(here|check|facts|contract|standards|skill|proposed|declined|retired)([^a-z]|$)/) why = "unknown place: " c[5]
      else if (c[6] !~ /^[0-9]+$/) why = "seen is not a number"
      if (n == 8) seen[c[2]] = 1
      if (why != "") print "!\t" NR "\t" why
      else print c[2] "\t" tolower(c[3]) "\t" c[4] "\t" c[5] "\t" c[6] "\t" c[7]
    }' "$FILE"
}

# Prints each file of fixes as tab-separated `name areas description sections`, and `!<tab>name<tab>reason` for one
# that `for` cannot show.
topics() {
  local file
  for file in "$FIXES"/*.md; do
    [[ -f "$file" ]] || continue
    awk -v name="${file##*/}" '
      { sub(/\r$/, ""); gsub(/\t/, " ") }
      NR == 1 && /^---$/ { front = 1; next }
      front && /^---$/ { front = 0; next }
      front && /^description: *[^ >|]/ { about = $0; sub(/^description: */, "", about) }
      front && /^areas: *[^ ]/ { areas = tolower($0); sub(/^areas: */, "", areas); gsub(/[][]/, "", areas) }
      front { next }
      /^ *```/ { code = !code }
      !code && /^## / { n++ }
      END {
        if (about == "" || areas == "") print "!\t" name "\tits frontmatter needs a description and areas, each on one line"
        else print name "\t" areas "\t" about "\t" n + 0
      }' "$file"
  done
}

# Says what the table does not show: broken rows, and the pitfalls file of an older version.
notes() {
  rows | awk -F'\t' '$1 == "!" { print "lessons: line " $2 " of lessons.md is not read: " $3 }' >&2
  topics | awk -F'\t' '$1 == "!" { print "lessons: troubleshooting/" $2 " is not shown: " $3 }' >&2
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
  topics | awk -F'\t' -v wanted="$wanted" '
    BEGIN { n = split(wanted, w, " "); for (i = 1; i <= n; i++) want[w[i]] = 1; want["all"] = 1 }
    $1 == "!" { next }
    { hit = 0; m = split($2, a, /[ ,]+/); for (i = 1; i <= m; i++) if (a[i] in want) hit = 1 }
    hit { if (!shown++) print "Known fixes, to open only when the symptom appears (or: lessons.sh find <error text>):"
      print "- .project/memory/troubleshooting/" $1 ": " $3 }'
  notes
}

# The texts reach awk through the environment, because -v would read a backslash in them as an escape.
find_text() {
  local text all="" out file nl=$'\n'
  for text in "$@"; do
    [[ -n "${text//[[:space:]]/}" ]] || wrong_usage "find needs a text"
    all+="${text//$nl/ }$nl"
  done
  out="$(
    for file in "$FIXES"/*.md; do
      [[ -f "$file" ]] || continue
      LESSONS_FIND="$all" awk -v name="${file##*/}" '
        function flush(  i, low) {
          if (body == "") return
          low = tolower(body)
          for (i = 1; i < n; i++) if (index(low, w[i]) == 0) { body = ""; return }
          sub(/\n+$/, "", body); print "F\t" name "\t" title; k = split(body, l, "\n")
          for (i = 2; i <= k; i++) print "B\t" l[i]
          body = ""
        }
        BEGIN { n = split(tolower(ENVIRON["LESSONS_FIND"]), w, "\n") }
        { sub(/\r$/, ""); gsub(/\t/, " ") }
        /^ *```/ { code = !code }
        !code && /^## / { flush(); title = substr($0, 4); body = $0 "\n"; next }
        body != "" { body = body $0 "\n" }
        END { flush() }' "$file"
    done
    rows | LESSONS_FIND="$all" awk -F'\t' '
      BEGIN { n = split(tolower(ENVIRON["LESSONS_FIND"]), w, "\n") }
      $1 == "!" || $4 ~ /^(declined|retired)/ { next }
      { low = tolower($1 " " $3); for (i = 1; i < n; i++) if (index(low, w[i]) == 0) next
        print "L\t" $1 "\t" $3 "\t" $4 }'
  )"
  if [[ -z "$out" ]]; then echo "Nothing known about it."; notes; return; fi
  # Up to 5 fixes in full; with more, only their titles.
  printf '%s\n' "$out" | awk -F'\t' -v many="$(grep -c '^F' <<<"$out")" '
    $1 == "F" { print (many > 5 ? "- " : "## ") $3 "  (.project/memory/troubleshooting/" $2 ")" }
    $1 == "B" && many <= 5 { print substr($0, 3) }
    $1 == "L" { if (!shown++) print "Lessons:"; print "- " $2 ": " $3 " -> " $4 }'
  notes
}

list() {
  local all
  all="$(rows | grep -v '^!' | sort -t "$(printf '\t')" -k5,5nr -k6,6r -k1,1)"
  if [[ -z "$all" ]]; then echo "No lessons yet."; else printf '%s\n' "$all" | awk -F'\t' '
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
  fi
  topics | awk -F'\t' '$1 != "!" { if (!shown++) print "Known fixes, by topic:"; print "- troubleshooting/" $1 " [" $2 "] " $4 ": " $3 }'
  notes
}

check() {
  local broken
  broken="$(rows | awk -F'\t' '$1 == "!" { print "line " $2 ": " $3 }'
    topics | awk -F'\t' '$1 == "!" { print "troubleshooting/" $2 ": " $3 }')"
  [[ -z "$broken" ]] || printf '%s\n' "$broken"
  rows | awk -F'\t' -v max="$MAX_WORDS" '
    $1 == "!" || $4 ~ /^(declined|retired)/ { next }
    { n = split($3, w, " "); if (n > max) { k++; long = long (k > 1 ? ", " : "") $1 " (" n ")" } }
    END { if (k) print "over " max " words: " long }'
  [[ -z "$broken" ]]
}

case "${1:-}" in
  for) shift; [[ $# -gt 0 ]] || wrong_usage "for needs an area"; lessons_for "$@" ;;
  find) shift; [[ $# -gt 0 ]] || wrong_usage "find needs a text"; find_text "$@" ;;
  list) [[ $# -eq 1 ]] || wrong_usage "list takes no argument"; list ;;
  check) [[ $# -eq 1 ]] || wrong_usage "check takes no argument"; check ;;
  -h|--help) usage ;;
  *) wrong_usage "for, find, list or check" ;;
esac
