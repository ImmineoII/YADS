#!/usr/bin/env bash
# Shell tests for plugins/yads/scripts/main-checkout.sh: borrowing and putting back, who may do it, the claims and the
# services of checkout.tsv. Each run builds a throw-away repository. No network, no Docker. Also runs on bash 3.2.
#   bash tests/main-checkout.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT="$HERE/../plugins/yads/scripts/main-checkout.sh"
TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=
export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1 MAIN_CHECKOUT_TRIES=1 MAIN_CHECKOUT_WAIT=0
mkdir -p "$HOME"
git config --global init.defaultBranch devel
git config --global user.name Maintainer; git config --global user.email maintainer@plugins.test

t() { CURRENT=$1; }
eq() { if [ "$1" = "$2" ]; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); printf "FAIL  %s: expected '%s' got '%s'\n" "$CURRENT" "$2" "$1"; fi; }
has() { if grep -qF -- "$2" <<<"$1"; then PASS=$((PASS + 1)); else FAIL=$((FAIL + 1)); printf "FAIL  %s: '%s' lacks '%s'\n" "$CURRENT" "$1" "$2"; fi; }

R="$TMP/re po"; LOG="$TMP/log"
mkdir -p "$R/.project/facts" "$R/api" "$R/web"; cd "$R" || exit 1
git init -q
printf '.project/worktrees/\n' >.gitignore; echo 1 >api/a; echo 1 >web/w; echo 1 >other
{
  printf '# kind\tname\tvalue\nrun\trunning\ttest ! -e "%s/down-{service}"\n' "$TMP"
  printf 'run\tsync\techo sync-{service} >>"%s"\nrun\trecreate\techo recreate-{service} >>"%s"\n' "$LOG" "$LOG"
  printf 'health\tapi\ttest ! -e "%s/sick-api"\nhealth\tweb-1\ttrue\npath\tapi/\tapi\npath\tweb/w\tweb-1 api\n' "$TMP"
} >.project/facts/checkout.tsv
commit() { git add -A; git commit -qm "$1"; git rev-parse HEAD; }
A=$(commit one); echo 2 >api/a; B=$(commit api); echo 2 >web/w; C=$(commit web); echo 2 >other; TIP=$(commit other)

# Runs the script; its output is in OUT and its exit code in RC.
m() { OUT=$(bash "$SCRIPT" "$@" 2>&1); RC=$?; }
# The commands run for the services since the last call.
ran() { [ -f "$LOG" ] && tr '\n' ' ' <"$LOG"; rm -f "$LOG"; }
where() { echo "$(git symbolic-ref --quiet --short HEAD || echo none) $(git rev-parse HEAD)"; }

t "borrow puts the main checkout on the commit, detached"
m borrow "$C" F1; eq "$RC $(ran)" "0 "; eq "$(where)" "none $C"
m status; has "$OUT" "borrow: BORROWED"; has "$OUT" "feature: F1"

t "another run can neither borrow nor put back a borrow"
m borrow "$B" fix-login; eq "$RC" 1; has "$OUT" "already borrowed for F1"
m return fix-login; eq "$RC" 1; has "$OUT" "borrowed for F1"; eq "$(where)" "none $C"
m return; eq "$RC" 2; has "$OUT" "the name it was borrowed with"; eq "$(where)" "none $C"

t "the services a change concerns are recreated, each once and in order"
m borrow "$B" F1; eq "$RC $(ran)" "0 sync-web-1 recreate-web-1 sync-api recreate-api "
m borrow "$A" F1; eq "$RC $(ran)" "0 sync-api recreate-api "

t "a service that does not answer: exit 3, and the same borrow recreates it"
touch "$TMP/sick-api"; m borrow "$B" F1; eq "$RC $(ran)" "3 sync-api recreate-api "; has "$OUT" "DOES NOT ANSWER"
rm "$TMP/sick-api"; m borrow "$B" F1; eq "$RC $(ran)" "0 sync-api recreate-api "

t "the implement claim is kept while the main checkout is borrowed"
m claim implement "F1 in .project/worktrees/F1-x"; eq "$RC" 0
m claim implement "F2 in .project/worktrees/F2-x"; eq "$RC" 1; has "$OUT" "on: F1 in"
m release implement; eq "$RC" 1

t "return refuses to lose a file, then puts the branch back"
echo x >new; m return F1; eq "$RC" 1; has "$OUT" "uncommitted or untracked"; rm new
m return F1; eq "$RC" 0; eq "$(where)" "devel $TIP"; eq "$(ran)" "sync-web-1 recreate-web-1 sync-api recreate-api "
m status; has "$OUT" "borrow: none"; m release implement; eq "$RC" 0
m return F1; eq "$RC" 0; has "$OUT" "not borrowed"

t "a name of several ids is one name"
m borrow "$C" "F1 F2"; eq "$RC" 0; m return F1; eq "$RC" 1; m return "F1 F2"; eq "$RC" 0; ran >/dev/null

t "a main checkout with changes is not borrowed"
echo 3 >other; m borrow "$C" F1; eq "$RC" 1; eq "$(cat other)" 3; git checkout -q other

t "checkout.tsv naming a service without a health row is refused"
printf 'path\tx\tnope\n' >>.project/facts/checkout.tsv; TIP=$(commit bad)
m borrow "$C" F1; eq "$RC" 1; has "$OUT" "no health row for the service 'nope'"; eq "$(where)" "devel $TIP"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
