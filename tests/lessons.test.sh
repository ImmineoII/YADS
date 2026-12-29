#!/usr/bin/env bash
# Shell tests for plugins/yads/scripts/lessons.sh: which lessons a task reads, the list, and the rows it refuses.
# No network, no Docker. Also runs on bash 3.2.
#   bash tests/lessons.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN="$HERE/../plugins/yads"; SCRIPT="$PLUGIN/scripts/lessons.sh"
TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=
unset CLAUDE_PROJECT_DIR
t() { CURRENT=$1; }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$1"; }
eq() { if [ "$1" = "$2" ]; then PASS=$((PASS + 1)); else fail "expected '$2' got '$1'"; fi; }
has() { if grep -qF -- "$2" <<<"$1"; then PASS=$((PASS + 1)); else fail "'$1' lacks '$2'"; fi; }
hasnt() { if grep -qF -- "$2" <<<"$1"; then fail "'$1' has '$2'"; else PASS=$((PASS + 1)); fi; }

mkdir -p "$TMP/re po/.project/memory" "$TMP/re po/api"; cd "$TMP/re po" || exit 1; git init -q
F=.project/memory/lessons.md
l() { OUT=$(bash "$SCRIPT" "$@" 2>"$TMP/err"); RC=$?; ERR=$(cat "$TMP/err"); }

t "no file: nothing to read, no error"
l for db; eq "$RC$OUT$ERR" 0; l list; eq "$RC $OUT" "0 No lessons yet."; l check; eq "$RC$OUT" 0

t "the template is an empty, valid table"
cp "$PLUGIN/skills/project-init/templates/memory/lessons.md" $F; l check; eq "$RC$OUT" 0; l list; eq "$OUT" "No lessons yet."

cat >>$F <<'ROWS'
| null-order | db, backend | Sort with NULLS LAST, because empty dates came first. | here | 3 | 2026-12-20 |
| pipe-text | docker | Use `a \| b` with pipefail, because a failure was hidden. | facts: tooling#Containers | 1 | 2026-12-21 |
| no-any | backend | No `any` in routes, because a shape changed unseen. | check: eslint no-explicit-any | 2 | 2026-12-22 |
| ask-first | all | Ask before a new dependency, because one was refused. | contract: Branch and commits | 1 | 2026-12-23 |
| new-one | db | Wait for the owner. | proposed: here | 1 | 2026-12-24 |
| not-this | db | Refused rule. | declined | 1 | 2026-12-10 |
| gone-tool | db | Old tool rule. | retired | 1 | 2026-12-01 |
ROWS

t "a task reads the lessons of its areas and of all, and only those in force"
l for db; eq "$RC" 0; has "$OUT" "- Sort with NULLS LAST, because empty dates came first. [seen 3 times]"
has "$OUT" "- Ask before a new dependency, because one was refused. (contract: Branch and commits)"
eq "$(wc -l <<<"$OUT" | tr -d ' ')" 2
l for backend; hasnt "$OUT" "No \`any\`"; has "$OUT" "NULLS LAST"
l for DOCKER,e2e; has "$OUT" 'Use `a | b` with pipefail'; hasnt "$OUT" NULLS
l for back; hasnt "$OUT" NULLS
(cd api && bash "$SCRIPT" for db) | grep -q NULLS && PASS=$((PASS + 1)) || fail "not found from a subfolder"

t "the list: what waits first, then the most repeated, and the rest counted"
l list; eq "$(head -1 <<<"$OUT")" "Waiting for your answer (1):"; has "$OUT" "In force (4):"
eq "$(sed -n 4p <<<"$OUT" | cut -c1-12)" "- null-order"; has "$OUT" "Declined: 1. Retired: 1."; hasnt "$OUT" "Refused rule"

t "a lesson that came back stays in force while its check waits for an answer"
cp $F "$TMP/good"
printf '| back-again | e2e | Wait for the row, because it flaked. | facts: tooling#End-to-end, proposed: check: no fixed waits | 2 | 2026-12-25 |\n' >>$F
l check; eq "$RC$OUT" 0; l for e2e; has "$OUT" "it flaked. (facts: tooling#End-to-end) [seen 2 times]"
l list; has "$OUT" "Waiting for your answer (2):"; has "$OUT" "In force (5):"; eq "$(grep -c back-again <<<"$OUT")" 2; cp "$TMP/good" $F

t "a row that cannot be read is reported, never left out in silence"
cp $F "$TMP/good"
printf '| a-b | db | one | two | here | 1 | 2026-12-01 |\n| null-order | db | again | here | 1 | 2026-12-01 |\n| place | db | x | somewhere | 1 | 2026-12-01 |\n| count | db | x | here | often | 2026-12-01 |\n' >>$F
l check; eq "$RC" 1; eq "$(wc -l <<<"$OUT" | tr -d ' ')" 4
has "$OUT" "7 cells"; has "$OUT" "null-order is used twice"; has "$OUT" "unknown place: somewhere"; has "$OUT" "seen is not a number"
l for db; eq "$RC" 0; has "$ERR" "is not read"; has "$OUT" "NULLS LAST"; cp "$TMP/good" $F

t "the pitfalls of an older setup are still named"
printf '# Gotchas\n' >.project/memory/gotchas.md; l for db; hasnt "$OUT" gotchas.md
printf -- '- **Old pitfall.**\n' >>.project/memory/gotchas.md; l for db; has "$OUT" ".project/memory/gotchas.md"; rm .project/memory/gotchas.md

t "wrong arguments"
l; eq "$RC" 2; l for; eq "$RC" 2; l list x; eq "$RC" 2; l --help; eq "$RC" 0

t "the skills that write code are told to read them"
has "$(sed -n '/^## Finding and changing code/,/^## /p' "$PLUGIN/contract/layer-skill-contract.md")" 'scripts/lessons.sh" for'
for f in implements debug learn; do has "$(cat "$PLUGIN/skills/$f/SKILL.md")" 'scripts/lessons.sh"'; done

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
