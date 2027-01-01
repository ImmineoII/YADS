#!/usr/bin/env bash
# Reads the roadmap of a project, .project/features/roadmap.md, written by the `milestone` skill, and works out how far
# each item is from the backlog, so that no progress is written by hand.
#   roadmap.sh status [--roadmap <ref>]... [--features <ref>]...
#                     every milestone with its items, what comes next, and the features outside the roadmap
#   roadmap.sh check  [the same options]
#                     what cannot be read or does not fit together, one line each; exit 1 when there is one
#   roadmap.sh --help
# --roadmap: the git refs to read the roadmap from; the first that has the file is used.
# --features: the git refs to read the backlog and the specs from; for a feature in several, the first ref counts.
# A ref that does not exist is skipped. Without an option, the files of the current worktree are read.
# A milestone is `## M<n> — <title>`, and `## Later` holds what has no milestone yet. Under each: exit criteria,
# `- [ ] …`, and rows `| R<n> | what | feature or activity | open, blocked, done or dropped | features | note |`.
# `Go-live: M<n>` names the milestone after which the product is live. A feature belongs to an item when its spec has the
# line `- roadmap: R<n>`, or when the item's row names it.
# Exit codes: 0 done, also with no roadmap   1 see check   2 wrong arguments
# Stays within bash 3.2 (a stock macOS shell).
set -uo pipefail

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }
wrong_usage() { echo "roadmap: $1 (see --help)" >&2; exit 2; }

TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || TOP="${CLAUDE_PROJECT_DIR:-$PWD}"
DIR=.project/features

# An empty ref is the worktree.
read_file() {
  if [[ -z "$1" ]]; then cat "$TOP/$2" 2>/dev/null; else git -C "$TOP" show "$1:$2" 2>/dev/null; fi
}
has_ref() { git -C "$TOP" rev-parse -q --verify "$1^{commit}" >/dev/null 2>&1; }

# Prints the features of a ref: `F<tab>id<tab>status<tab>title` per backlog row, `L<tab>id<tab>items` per linked spec.
features() {
  local ref=$1
  { read_file "$ref" "$DIR/backlog-done.md"; echo; read_file "$ref" "$DIR/backlog.md"; } | awk '
    function trim(s) { gsub(/^[ \t]+|[ \t\r]+$/, "", s); return s }
    /^[ \t]*\|[ \t]*F[0-9]+[ \t]*\|/ {
      gsub(/\t/, " "); gsub(/\\\|/, "\001"); split($0, c, "|")
      for (i = 2; i <= 4; i++) { c[i] = trim(c[i]); gsub(/\001/, "|", c[i]) }
      print "F\t" c[2] "\t" tolower(c[4]) "\t" c[3]
    }'
  if [[ -z "$ref" ]]; then
    (cd "$TOP" 2>/dev/null && grep -rE '^- *roadmap:' "$DIR/active" "$DIR/done" --include=spec.md 2>/dev/null)
  else
    git -C "$TOP" grep -E '^- *roadmap:' "$ref" -- "$DIR/active/*/spec.md" "$DIR/done/*/spec.md" 2>/dev/null
  fi | awk '
    match($0, /\/F[0-9]+-[^\/]*\/spec\.md:/) {
      id = substr($0, RSTART + 1); sub(/-.*/, "", id)
      rest = substr($0, RSTART + RLENGTH); sub(/^- *roadmap:/, "", rest); sub(/\(.*/, "", rest)
      gsub(/[^A-Za-z0-9]+/, " ", rest); print "L\t" id "\t" rest
    }' | sort -t "$(printf '\t')" -k2.2,2n
}

# Reads the features, then the roadmap, and prints the report (mode status) or only the problems (mode check).
report() {
  awk -F'\t' -v mode="$1" '
    function trim(s) { gsub(/^[ \t]+|[ \t\r]+$/, "", s); return s }
    function problem(s) { problems[++np] = s }
    function link(item, id) { if (!((item, id) in linked)) { linked[item, id] = 1; of[item] = of[item] " " id; placed[id] = 1 } }
    # What a row says by itself, and what its features say about it.
    function progress(r,   n, a, i, s, closed, moving, stuck, names) {
      n = split(of[r], a, " ")
      for (i = 1; i <= n; i++) {
        s = status[a[i]]
        if (s == "done") closed++; else names = names (names ? ", " : "") a[i] " " s
        if (s == "in-progress") moving++
        if (s == "blocked") stuck++
      }
      if (state[r] == "done") return "done" (names ? ", but not finished: " names : "")
      if (state[r] == "blocked") return "blocked"
      if (type[r] == "activity") return "open"
      if (!n) return "no feature yet"
      if (closed == n) return "all features done: is the item complete?"
      return (stuck ? "blocked" : closed + moving ? "in progress" : "specified") ", " closed + 0 " of " n " features done (" names ")"
    }

    FNR == NR {
      if ($1 == "N") { ref++; next }
      if ($1 == "F" && !($2 in status)) { status[$2] = $3; title[$2] = $4; from[$2] = ref; order[++nf] = $2 }
      if ($1 == "L" && from[$2] == ref) { n = split($3, a, " "); for (i = 1; i <= n; i++) if (a[i] != "none") { wl[++nw] = $2; wi[nw] = toupper(a[i]) } }
      next
    }
    { sub(/\r$/, "") }
    /^Go-live:/ { golive = $0; sub(/^Go-live:[ \t]*/, "", golive); sub(/[^A-Za-z0-9].*/, "", golive); next }
    /^## / {
      cur = ""; head = trim(substr($0, 4))
      if (match(head, /^M[0-9]+/)) { cur = substr(head, 1, RLENGTH); name = substr(head, RLENGTH + 1); sub(/^[^A-Za-z0-9]*[ \t]+/, "", name) }
      else if (tolower(head) == "later") { cur = "Later"; name = "" }
      if (cur == "") next
      if (cur in mname) problem("line " FNR ": the milestone " cur " is there twice"); else ms[++nm] = cur
      mname[cur] = name; next
    }
    /^- \[[ xX]\]/ && cur != "" { exits[cur]++; if ($0 ~ /^- \[[xX]\]/) met[cur]++; else unmet[cur] = unmet[cur] "    exit: " trim(substr($0, 6)) "\n"; next }
    /^[ \t]*\|/ {
      line = $0; gsub(/\t/, " ", line); gsub(/\\\|/, "\001", line); n = split(line, c, "|")
      for (i = 1; i <= n; i++) { c[i] = trim(c[i]); gsub(/\001/, "|", c[i]) }
      if (tolower(c[2]) == "item" || c[2] ~ /^:?-+:?$/) next
      r = c[2]; c[4] = tolower(c[4]); c[5] = tolower(c[5]); why = ""
      if (n != 8) why = "it has " (n - 2) " cells, not 6 (write a | in the text as \\|)"
      else if (r !~ /^R[0-9]+$/) why = "the item id is not R and a number: " r
      else if (r in state) why = "the item " r " is there twice"
      else if (cur == "") why = "the item " r " is under no milestone"
      else if (c[3] == "") why = "the item " r " says nothing"
      else if (c[4] !~ /^(feature|activity)$/) why = "the type of " r " is not feature or activity: " c[4]
      else if (c[5] !~ /^(open|blocked|done|dropped)$/) why = "the state of " r " is not open, blocked, done or dropped: " c[5]
      if (why != "") { problem("line " FNR ": " why); next }
      what[r] = c[3]; type[r] = c[4]; state[r] = c[5]; note[r] = c[7]; items[cur] = items[cur] " " r
      gsub(/[^A-Za-z0-9]+/, " ", c[6]); k = split(c[6], a, " ")
      for (i = 1; i <= k; i++) if (a[i] in status) link(r, a[i]); else problem("the item " r " names the feature " a[i] ", which is not in the backlog")
    }
    END {
      for (i = 1; i <= nw; i++) if (wi[i] in state) link(wi[i], wl[i]); else problem("the spec of " wl[i] " names the item " wi[i] ", which is not in the roadmap")
      if (golive != "" && !(golive in mname)) problem("Go-live names " golive ", which is not a milestone")
      if (mode == "check") { for (i = 1; i <= np; i++) print problems[i]; exit (np > 0) }

      for (i = 1; i <= nm; i++) {
        m = ms[i]; n = split(items[m], a, " "); body = ""; total = closed = stuck = dropped = 0; first = ""; k = 0; confirm = ""
        for (j = 1; j <= n; j++) {
          r = a[j]; if (state[r] == "dropped") { dropped++; continue }
          total++; p = progress(r)
          if (state[r] == "done") closed++
          else if (p ~ /^blocked/) stuck++
          else if (k < 3) { k++; first = first "- " r " " what[r] " [" type[r] "]: " p "\n" }
          body = body "  - " r " " what[r] " [" type[r] "]: " p (note[r] != "" ? " (" note[r] ")" : "") "\n"
        }
        if (m == "Later") { if (total) later = "Later, in no milestone yet (" total "):\n" body; continue }
        reached = (total + exits[m] > 0 && closed == total && met[m] + 0 == exits[m] + 0)
        printf "%s %s%s: %s%d of %d items done", m, mname[m], (m == golive ? " [GO-LIVE]" : ""), (reached ? "REACHED, " : ""), closed, total
        if (stuck) printf ", %d blocked", stuck
        if (dropped) printf ", %d dropped", dropped
        if (exits[m]) printf ", %d of %d exit criteria met", met[m], exits[m]
        else printf ", no exit criteria"
        printf "\n%s%s", (reached && body !~ /not finished/ ? "" : body), unmet[m]
        if (!reached && next_ms == "") {
          next_ms = m
          if (first != "") next_up = first
          else if (stuck) next_up = "- every open item is blocked\n"
          else if (total) next_up = "- check its exit criteria\n"
          else next_up = "- it has no items yet\n"
        }
      }
      printf "%s", later
      if (next_ms != "") printf "Next, in %s:\n%s", next_ms, next_up
      else if (nm) print "Every milestone is reached."
      for (i = 1; i <= nf; i++) { id = order[i]; if (id in placed) continue
        if (status[id] == "done") finished++; else { out = out "- " id " " title[id] ": " status[id] "\n"; outside++ } }
      if (outside) printf "Outside the roadmap (%d):\n%s", outside, out
      if (finished) printf "Finished outside the roadmap: %d.\n", finished
      if (golive == "") print "No go-live milestone is named (`Go-live: M<n>`)."
      for (i = 1; i <= np; i++) print "Problem: " problems[i]
    }' "$TMP/features" "$TMP/roadmap"
}

MODE="${1:-}"
case "$MODE" in
  status|check) shift ;;
  -h|--help) usage; exit 0 ;;
  *) wrong_usage "status or check" ;;
esac

TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT
SOURCE=""; ROADMAP_REFS=0; FEATURE_REFS=0; FOUND_REF=0
: >"$TMP/features"
while [[ $# -gt 0 ]]; do
  [[ $# -ge 2 && -n "$2" ]] || wrong_usage "$1 needs a ref"
  case "$1" in
    --roadmap)
      ROADMAP_REFS=$((ROADMAP_REFS + 1))
      if has_ref "$2"; then
        FOUND_REF=1
        if [[ -z "$SOURCE" ]] && read_file "$2" "$DIR/roadmap.md" >"$TMP/roadmap"; then SOURCE=$2; fi
      fi ;;
    --features)
      if has_ref "$2"; then FEATURE_REFS=$((FEATURE_REFS + 1)); { printf 'N\n'; features "$2"; } >>"$TMP/features"
      else MISSING="${MISSING:-}${MISSING:+, }$2"; fi ;;
    *) wrong_usage "unknown option $1" ;;
  esac
  shift 2
done
if [[ "$ROADMAP_REFS" -gt 0 ]]; then
  [[ "$FOUND_REF" -eq 1 ]] || wrong_usage "none of the refs given with --roadmap exists"
elif read_file "" "$DIR/roadmap.md" >"$TMP/roadmap"; then SOURCE=worktree; fi
if [[ "$FEATURE_REFS" -eq 0 ]]; then
  [[ -z "${MISSING:-}" ]] || wrong_usage "none of the refs given with --features exists"
  { printf 'N\n'; features ""; } >>"$TMP/features"
fi

if [[ -z "$SOURCE" ]]; then [[ "$MODE" == check ]] || echo "No roadmap yet."; exit 0; fi
report "$MODE"
