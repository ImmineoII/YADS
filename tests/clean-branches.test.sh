#!/usr/bin/env bash
# Shell tests for plugins/yads/scripts/clean-branches.sh: what it removes after a merge and, above all, what it keeps.
# Each run builds a throw-away repository and its remote. No network, no Docker. Also runs on bash 3.2.
#   bash tests/clean-branches.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
SCRIPT="$HERE/../plugins/yads/scripts/clean-branches.sh"
TMP=$(cd "$(mktemp -d)" && pwd -P)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=
export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global init.defaultBranch devel
git config --global user.name Maintainer; git config --global user.email maintainer@plugins.test

t() { CURRENT=$1; }
pass() { PASS=$((PASS + 1)); }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$1"; }
eq() { if [ "$1" = "$2" ]; then pass; else fail "expected '$2' got '$1'"; fi; }
has() { if grep -qF -- "$2" <<<"$1"; then pass; else fail "'$1' lacks '$2'"; fi; }
gone() { if git show-ref --verify --quiet "refs/heads/$1"; then fail "$1 is still there"; else pass; fi; }
there() { if git show-ref --verify --quiet "refs/heads/$1"; then pass; else fail "$1 was removed"; fi; }

R="$TMP/re po"
git init -q --bare "$TMP/origin.git"; git init -q "$R"; cd "$R" || exit 1
mkdir -p .project/facts
printf 'protected-branch: main\nintegration-branch: devel\nbranch-spec: specs\n' >.project/facts/git-flow.md
printf '.project/worktrees/\n' >.gitignore; echo 0 >base
git add -A; git commit -qm base; git branch main; git remote add origin "$TMP/origin.git"; git push -q origin devel main

W=.project/worktrees
# Makes a branch with two commits, pushed; in a worktree when $2 is given.
branch() {
  local dir="$TMP/build"
  [ -z "${2:-}" ] || dir="$R/$W/$2"
  git worktree add -q --no-track -b "$1" "$dir" origin/devel
  (cd "$dir" && for n in 1 2; do echo "$1 $n" >"${1//\//-}-$n"; git add -A; git commit -qm "$1 $n"; done; git push -q -u origin "$1")
  [ -n "${2:-}" ] || git worktree remove "$dir"
}
# Merges it on the remote as GitHub does: rebase (new hashes) or squash. Then deletes it there, unless $3 is "stay".
merge() {
  git worktree add -q --detach "$TMP/m" origin/devel
  (cd "$TMP/m" && echo "$RANDOM$1" >"other-${1//\//-}" && git add -A && git commit -qm "other before $1"
   if [ "$2" = squash ]; then git merge -q --squash "$1" >/dev/null; git commit -qm "$1 squashed"
   else git cherry-pick "origin/devel..$1" >/dev/null; fi
   git push -q origin HEAD:devel)
  git worktree remove --force "$TMP/m"; git fetch -q origin
  [ "${3:-}" = stay ] || git push -q origin --delete "$1"
}
c() { OUT=$(bash "$SCRIPT" "$@" 2>&1); RC=$?; }

t "a rebased branch and its worktree are removed, and the integration branch is updated"
branch feat/a F1-a; merge feat/a rebase; c feat/a
eq "$RC" 0; gone feat/a; [ ! -d "$W/F1-a" ] && pass || fail "worktree left"
eq "$(git rev-parse HEAD)" "$(git rev-parse origin/devel)"

t "a squashed branch counts as merged"
branch feat/b; merge feat/b squash; c feat/b; eq "$RC" 0; gone feat/b

t "a dry run changes nothing"
branch feat/c F3-c; merge feat/c rebase; c --dry-run feat/c
eq "$RC" 0; has "$OUT" "would remove feat/c"; there feat/c; [ -d "$W/F3-c" ] && pass || fail "worktree removed"

t "a worktree with a file that is not committed is kept, with the file named"
echo x >"$W/F3-c/notes"; c feat/c; eq "$RC" 1; there feat/c; has "$OUT" "?? notes"; [ -f "$W/F3-c/notes" ] && pass || fail "file lost"
rm "$W/F3-c/notes"

t "run from the branch's own worktree: kept"
OUT=$(cd "$W/F3-c" && bash "$SCRIPT" feat/c 2>&1); eq "$?" 1; has "$OUT" "this runs from its worktree"; there feat/c

t "a commit made after the merge keeps the branch"
(cd "$W/F3-c" && echo late >late && git add -A && git commit -qm late); c feat/c
eq "$RC" 1; has "$OUT" "does not hold all its changes"; there feat/c

t "a branch that was never merged is kept"
branch feat/d; c feat/d; eq "$RC" 1; there feat/d

t "a merge commit with a change of its own is not taken for merged"
git worktree add -q --no-track -b feat/e "$TMP/e" origin/devel
(cd "$TMP/e" && echo e >e && git add -A && git commit -qm e && git checkout -q --detach HEAD~1 && echo s >side && git add -A && git commit -qm side \
  && git push -q origin HEAD:refs/heads/side && git checkout -q feat/e && git merge -q --no-commit origin/side >/dev/null 2>&1; echo own >own; git add -A; git commit -qm merge)
git worktree remove "$TMP/e"; git worktree add -q --detach "$TMP/m" origin/devel
(cd "$TMP/m" && git cherry-pick "$(git log --format=%h --grep='^e$' -1 feat/e)" origin/side >/dev/null; git push -q origin HEAD:devel); git worktree remove "$TMP/m"
c feat/e; eq "$RC" 1; there feat/e

t "a merged branch still on the remote: the command is printed, nothing is pushed"
branch feat/f; merge feat/f rebase stay; c feat/f
eq "$RC" 0; gone feat/f; has "$OUT" "git push origin --delete feat/f"; git ls-remote --exit-code origin refs/heads/feat/f >/dev/null && pass || fail "deleted on the remote"

t "protected, integration, spec and draft branches are never removed"
git branch -q --no-track specs origin/devel; git branch -q --no-track specs-draft-x origin/devel
for b in main devel specs specs-draft-x; do c "$b"; eq "$RC" 1; there "$b"; done

t "the branch checked out in the main checkout is kept"
branch feat/g; merge feat/g rebase; git switch -q feat/g; c feat/g; eq "$RC" 1; has "$OUT" "switch off it first"; there feat/g; git switch -q devel

t "the features of a batch go with it, only at the commit where they were joined"
git branch feat/p1 feat/d; git branch feat/p2 feat/d; P=$(git rev-parse feat/d)
branch feat/batch; c feat/batch "feat/p1=$P"; eq "$RC" 1; there feat/p1; has "$OUT" "kept feat/p1: a branch named with it is not there or not merged"
merge feat/batch rebase; c feat/batch "feat/p1=$P" "feat/p2=$(git rev-parse origin/devel)"
eq "$RC" 1; gone feat/batch; gone feat/p1; there feat/p2
c "feat/p2=$P"; eq "$RC" 2; there feat/p2
c feat/batch "feat/p2=$P"; eq "$RC" 1; there feat/p2; c feat/typo "feat/p2=$P"; eq "$RC" 1; there feat/p2

t "with no name: only merged branches whose remote is gone and that nobody uses"
branch feat/h; merge feat/h rebase; branch feat/i F9-i; merge feat/i rebase; branch feat/j; merge feat/j rebase
printf 'branch: feat/j\n' >"$W/batch-F9.md"; c
eq "$RC" 1; gone feat/h; there feat/i; has "$OUT" "name it to remove it"; there feat/j; has "$OUT" "a record in .project/worktrees/ names it"; there feat/d

t "a note or backticks after a branch name in the facts do not lift its protection"
sed -i.bak 's/^protected-branch: main$/protected-branch: `main` (production)/' .project/facts/git-flow.md; c main; eq "$RC" 1; there main
mv .project/facts/git-flow.md.bak .project/facts/git-flow.md

t "wrong arguments"
c --force feat/d; eq "$RC" 2; c 'feat/d=xyz'; eq "$RC" 2; there feat/d

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
