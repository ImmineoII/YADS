#!/usr/bin/env bash
# Shell tests for plugins/yads/scripts/roadmap.sh: progress worked out from the backlog, what comes next, and the
# roadmaps it refuses. No network, no Docker. Also runs on bash 3.2.
#   bash tests/roadmap.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN="$HERE/../plugins/yads"; SCRIPT="$PLUGIN/scripts/roadmap.sh"
TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=
unset CLAUDE_PROJECT_DIR
t() { CURRENT=$1; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$1"; }
eq() { if [ "$1" = "$2" ]; then PASS=$((PASS + 1)); else fail "expected '$2' got '$1'"; fi; }
has() { if grep -qF -- "$2" <<<"$1"; then PASS=$((PASS + 1)); else fail "'$1' lacks '$2'"; fi; }
hasnt() { if grep -qF -- "$2" <<<"$1"; then fail "'$1' has '$2'"; else PASS=$((PASS + 1)); fi; }
r() { OUT=$(bash "$SCRIPT" "$@" 2>"$TMP/err"); RC=$?; ERR=$(cat "$TMP/err"); }
commit() { git add -A && git -c user.name=t -c user.email=t@t commit -qm "$1"; }
row() { printf '| %s | %s | %s | | web | x |\n' "$1" "$2" "$3"; }
spec() { mkdir -p "$D/$1"; printf '# spec\n- project: web\n%s\n' "$2" >"$D/$1/spec.md"; }

mkdir -p "$TMP/re po/sub"; cd "$TMP/re po" || exit 1; git init -q -b main
D=.project/features; F=$D/roadmap.md; mkdir -p $D
cp "$PLUGIN"/skills/project-init/templates/features/*.md $D/

t "no roadmap is no error"
r status; eq "$RC $OUT$ERR" "0 No roadmap yet."; r check; eq "$RC$OUT$ERR" 0

t "the example of the format reference is valid, apart from the features a new project does not have"
awk '/^```markdown/ { on = 1; next } /^```/ { on = 0 } on' "$PLUGIN/skills/milestone/reference/roadmap-format.md" >$F
row F1 "Sign-up" done >>$D/backlog-done.md; row F2 "Profile" done >>$D/backlog-done.md
r check; eq "$RC$OUT$ERR" 0
r status; has "$OUT" "M2 A customer can pay [GO-LIVE]: 0 of 2 items done, 1 blocked, 0 of 1 exit criteria met"
has "$OUT" "M1 A shop can publish its catalogue: 2 of 3 items done, 1 of 2 exit criteria met"
has "$OUT" "exit: The public page opens"; has "$OUT" "Later, in no milestone yet (1):"; hasnt "$OUT" "Finished outside"

t "progress comes from the features whose spec names the item"
spec active/F3-list "- roadmap: R2"; spec active/F4-photos "- roadmap: R2 (the photos)"; spec active/F5-other "- roadmap: none"
row F3 "List" todo >>$D/backlog.md; row F4 "Photos" todo >>$D/backlog.md; row F5 "Other \\| thing" todo >>$D/backlog.md
r status; has "$OUT" "R2 Product list with photos [feature]: specified, 0 of 2 features done (F3 todo, F4 todo)"
has "$OUT" "Outside the roadmap (1):"; has "$OUT" "- F5 Other | thing: todo"; has "$OUT" "R4 Checkout [feature]: no feature yet"
sed -i.bak 's/| F3 | List | todo/| F3 | List | in-progress/' $D/backlog.md; r status; has "$OUT" "R2 Product list with photos [feature]: in progress, 0 of 2"
sed -i.bak 's/| F3 | List | in-progress/| F3 | List | blocked/' $D/backlog.md; r status; has "$OUT" "blocked, 0 of 2 features done (F3 blocked, F4 todo)"

t "an item with all its features done waits for the user, and is not closed"
sed -i.bak '/| F[34] /d' $D/backlog.md; row F3 List done >>$D/backlog-done.md; row F4 Photos done >>$D/backlog-done.md
mkdir -p $D/done; mv $D/active/F3-list $D/active/F4-photos $D/done/
r status; has "$OUT" "R2 Product list with photos [feature]: all features done: is the item complete?"; has "$OUT" "M1 A shop can publish its catalogue: 2 of 3"
has "$(sed -n '/^Next/,$p' <<<"$OUT")" "Next, in M1:"

t "a milestone is reached with every item closed and every criterion met, and then is one line"
cp $F "$TMP/good"; sed -i.bak 's/^| R2 \(.*\)| open |/| R2 \1| done |/' $F
r status; has "$OUT" "- check its exit criteria"; hasnt "$OUT" REACHED
sed -i.bak 's/^- \[ \] The public/- [x] The public/' $F
r status; has "$OUT" "M1 A shop can publish its catalogue: REACHED, 3 of 3"; hasnt "$OUT" "R3 Domain"; has "$OUT" "Next, in M2:"
has "$(sed -n '/^Next/,$p' <<<"$OUT")" "- R4 Checkout"; hasnt "$(sed -n '/^Next/,$p' <<<"$OUT")" "R5"

t "an item closed too early says so; a dropped one does not count"
sed -i.bak 's/^| R4 \(.*\)| open |  *|/| R4 \1| done | F5 |/' $F; sed -i.bak 's/| blocked |/| dropped |/' $F
r status; has "$OUT" "R4 Checkout [feature]: done, but not finished: F5 todo"; has "$OUT" "1 of 1 items done, 1 dropped"; hasnt "$OUT" "Outside the roadmap"

t "every milestone reached"
sed -i.bak 's/^- \[ \]/- [x]/' $F; r status; has "$OUT" "Every milestone is reached."; cp "$TMP/good" $F

t "what does not fit is reported"
cat >>$F <<'ROWS'
| R7 | five cells | feature | open | |
| R1 | twice | feature | open | | |
| X8 | bad id | feature | open | | |
| R9 | bad type | task | open | | |
| R10 | bad state | feature | doing | | |
| R11 | unknown feature | feature | open | F99 | |
## M1 — Again
ROWS
sed -i.bak 's/^Go-live: M2/Go-live: M9/' $F; spec active/F5-other "- roadmap: R77"
r check; eq "$RC" 1; eq "$(wc -l <<<"$OUT" | tr -d ' ')" 9
for p in "it has 5 cells, not 6" "the item R1 is there twice" "not R and a number: X8" "the type of R9" "the state of R10" "names the feature F99" "the milestone M1 is there twice" "the spec of F5 names the item R77" "Go-live names M9"; do has "$OUT" "$p"; done
r status; eq "$RC" 0; has "$OUT" "Problem: "; cp "$TMP/good" $F; spec active/F5-other "- roadmap: none"
printf '| R1 | x | feature | open | | |\n' >$F; r check; has "$OUT" "under no milestone"; cp "$TMP/good" $F; rm -f $D/*.bak

t "refs: the first roadmap found, and a finished feature wins over its old row on the spec branch"
commit base; git branch spec; git branch chore/roadmap
git checkout -q chore/roadmap; sed -i.bak 's/Checkout/Checkout v2/' $F; rm -f $D/*.bak; commit plan
git checkout -q spec; sed -i.bak '/| F3 /d' $D/backlog-done.md; rm -f $D/*.bak; row F3 List todo >>$D/backlog.md; row F6 Cart todo >>$D/backlog.md
spec active/F6-cart "- roadmap: R4"; commit spec; git checkout -q main
r status --roadmap chore/roadmap --roadmap main --features main --features spec --features gone; eq "$RC$ERR" 0
has "$OUT" "R4 Checkout v2 [feature]: specified, 0 of 1 features done (F6 todo)"; has "$OUT" "R2 Product list with photos [feature]: all features done"
r status --roadmap gone --roadmap main; has "$OUT" "R4 Checkout [feature]: no feature yet"
r status --roadmap gone; eq "$RC" 2; has "$ERR" "none of the refs"; r status --features gone; eq "$RC" 2
(cd sub && bash "$SCRIPT" status) | grep -q "M1 A shop" && PASS=$((PASS + 1)) || fail "not found from a subfolder"

t "wrong arguments"
r; eq "$RC" 2; r nope; eq "$RC" 2; r status --roadmap; eq "$RC" 2; r status extra x; eq "$RC" 2; r --help; eq "$RC" 0; has "$OUT" "roadmap.sh status"

t "the skills read it, and the spec template carries the link"
for f in milestone feature; do has "$(cat "$PLUGIN/skills/$f/SKILL.md")" 'scripts/roadmap.sh" status'; done
has "$(cat "$PLUGIN/skills/feature/reference/spec-template.md")" "- roadmap: R4"

echo; echo "$PASS passed, $FAIL failed"; [ "$FAIL" -eq 0 ]
