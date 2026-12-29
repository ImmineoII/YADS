#!/usr/bin/env bash
# Shell tests for the commit check (F295): the pre-commit template of project-init, scripts/check-commit.sh and the edit hook that
# leaves the project checks to it (lint-and-typecheck.sh, checks-table.sh). Every case is a real `git commit`, or an
# edit fed to the hook as Claude Code does, in a throw-away repository with stand-in `eslint` and `tsc` in the
# node_modules of two apps. They log each run to $LOG. No Docker; the npm registry is an address nothing listens on.
#   bash tests/check-commit.test.sh
# Needs npx. The guard's cases (AC12 to AC16) are in patch-path.test.sh.
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN=$(cd "$HERE/../plugins/yads" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=

export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1 npm_config_registry=http://127.0.0.1:9 npm_config_update_notifier=false
mkdir -p "$HOME"
git config --global init.defaultBranch main
git config --global user.name Maintainer; git config --global user.email maintainer@check-commit.test
unset CLAUDE_PROJECT_DIR
export LOG="$TMP/log"

t() { CURRENT=$1; }
pass() { PASS=$((PASS + 1)); }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$*"; }
eq()   { [ "$1" = "$2" ] && pass || fail "expected '$2' got '$1' ${3:-}"; }
has()  { grep -qF -- "$2" <<<"$1" && pass || fail "output lacks '$2'"; }
hasnt(){ grep -qF -- "$2" <<<"$1" && fail "output contains '$2'" || pass; }

command -v npx >/dev/null 2>&1 || { echo "npx is required"; exit 1; }

# --- The stand-in tools ---------------------------------------------------------------------------------------------
mkdir -p "$TMP/bin"
# eslint: an error in the format of ESLint for a file holding LINTERR, a crash for one holding LINTCRASH.
cat >"$TMP/bin/eslint" <<'EOF'
#!/usr/bin/env bash
status=0
for file in "$@"; do
  [[ "$file" == --* ]] && continue
  printf 'eslint %s [%s] %s\n' "$(basename "$PWD")" "$file" "$1" >>"$LOG"
  [[ "$1" == --fix ]] && grep -q FIXME "$file" && echo fixed >"$file"
  if grep -q LINTCRASH "$file"; then for i in $(seq 30); do echo "    at boom (/x/y.js:$i:5)"; done; exit 2; fi
  if grep -q LINTERR "$file"; then
    status=1
    if [[ -n "${FORCE_COLOR:-}" ]]; then printf '\n\033[4m%s\033[24m\n  \033[2m1:5\033[22m  \033[31merror\033[39m  bad lint\n' "$PWD/${file#./}"
    else printf '\n%s\n  1:5  error  bad lint  no-bad\n' "$PWD/${file#./}"; fi
  fi
done
exit $status
EOF
# tsc: an error for every .ts file of the app and of shared/ holding TYPEERR, and for one that imports a missing copy.
cat >"$TMP/bin/tsc" <<'EOF'
#!/usr/bin/env bash
printf 'tsc %s %s GIT_DIR=%s INDEX=%s\n' "$(basename "$PWD")" "$*" "${GIT_DIR:-}" "${GIT_INDEX_FILE:-}" >>"$LOG"
if [[ -n "${TSC_SLEEP:-}" ]]; then
  touch "$LOG.run.$$"; ls "$LOG".run.* | wc -l >>"$LOG.parallel"; sleep "$TSC_SLEEP"; rm "$LOG.run.$$"
fi
[[ -z "${TSC_CRASH:-}" ]] || { seq -f 'crash line %g' 1 30; exit 139; }
status=0
while IFS= read -r -d '' file; do
  if grep -q TYPEERR "$file"; then printf '%s(1,1): error TS2322: bad type.\n  more about it\n' "${file#./}"; status=2; fi
  if grep -q NEWCOPY "$file"; then
    printf "%s(1,1): error TS2307: Cannot find module '../src/shared-data/new.js' or its types.\n" "${file#./}"; status=2
  fi
done < <(find . ../shared -name '*.ts' -not -path '*/node_modules/*' -print0)
exit $status
EOF
chmod +x "$TMP/bin/eslint" "$TMP/bin/tsc"

# Puts the stand-in tools in an app, as an install would.
install_tools() { mkdir -p "$1/node_modules/.bin"; cp "$TMP/bin/eslint" "$TMP/bin/tsc" "$1/node_modules/.bin/"; }

# A repository with the commit check on and one commit: apps a and b (installed), c (not installed) and shared/.
fresh() {
  R=$(mktemp -d "$TMP/repo.XXXX"); cd "$R" || exit 1
  git init -q
  mkdir -p .claude/scripts .claude/hooks .githooks .project/facts a/src b/src c/src shared docs
  cp "$PLUGIN/scripts/check-commit.sh" .claude/scripts/; cp "$PLUGIN/hooks/"*.sh .claude/hooks/
  cp "$PLUGIN/skills/project-init/templates/pre-commit" .githooks/
  printf '%s\n' node_modules/ .next/ gen/ a/src/shared-data/ >.gitignore
  printf '# prefix\tdir\tcommand\twhen\tfresh\n' >.project/facts/checks.tsv
  row a/ a 'npx eslint --fix {file}' edit; row a/ a 'npx eslint {files}' commit; row a/ a 'npx tsc --noEmit' commit
  # Without `when`: the defaults give the same moments.
  row b/ b 'npx eslint --fix {file}'; row b/ b 'npx eslint {files}'; row b/ b 'npx tsc --noEmit'
  row shared/ b 'npx tsc --noEmit'; row c/ c 'npx eslint {files}' commit; row c/ c 'npx tsc --noEmit' commit
  for app in a b c; do echo '{}' >$app/package.json; echo ok >$app/src/base.ts; done
  echo ok >shared/x.ts; echo doc >docs/d.md
  install_tools a; install_tools b
  git add -A; git commit -qm base
  git config core.hooksPath "$R/.githooks"
  : >"$LOG"
}
# Adds a row to checks.tsv.
row() { local IFS=$'\t'; printf '%s\n' "$*" >>.project/facts/checks.tsv; }
# Commits with the given arguments, setting OUT, RC and the log's RUNS.
commit() { : >"$LOG"; OUT=$(git commit -q "$@" 2>&1); RC=$?; RUNS=$(sort "$LOG"); }
commit_all() { git add -A; commit -m "${1:-change}"; }
# Runs the edit hook on a file of the repository.
edit() { : >"$LOG"; OUT=$(printf '{"tool_input":{"file_path":"%s/%s"}}' "$R" "$1" | CLAUDE_PROJECT_DIR=$R bash "$R/.claude/hooks/lint-and-typecheck.sh" 2>&1); RC=$?; RUNS=$(cat "$LOG"); }
state() { git status --porcelain; git ls-files -s; }

# --- AC1, AC2: after an edit ----------------------------------------------------------------------------------------
fresh
t "AC1 commit check active: an edit runs the file check with --fix and no project check"
echo FIXME >a/src/base.ts; edit a/src/base.ts
eq "$RC" 0; eq "$RUNS" "eslint a [./src/base.ts] --fix"; eq "$(cat a/src/base.ts)" fixed
t "AC1 a new .tsx file, and a row without the when column"
echo ok >b/src/new.tsx; edit b/src/new.tsx; eq "$RUNS" "eslint b [./src/new.tsx] --fix"
t "AC1 a relative core.hooksPath starts at the root of the checkout"
git config core.hooksPath .githooks; edit a/src/base.ts; hasnt "$RUNS" "tsc"
t "AC1 a pre-commit of another tool that calls the script counts"
mkdir "$TMP/husky"; printf '#!/bin/sh\nnpm run other\nbash .claude/scripts/check-commit.sh\n' >"$TMP/husky/pre-commit"; chmod +x "$TMP/husky/pre-commit"
git config core.hooksPath "$TMP/husky"; edit a/src/base.ts; hasnt "$RUNS" "tsc"
t "AC2 no core.hooksPath: file and project checks both run, the commit's lint does not repeat"
git config --unset core.hooksPath; edit a/src/base.ts
eq "$(cut -d' ' -f1-3 <<<"$RUNS")" $'eslint a [./src/base.ts]\ntsc a --noEmit'
t "AC2 a pre-commit that is not executable, or only names the script in a comment, does not count"
git config core.hooksPath "$R/.githooks"; chmod -x .githooks/pre-commit; edit a/src/base.ts; has "$RUNS" "tsc a"
printf '#!/bin/sh\n# .claude/scripts/check-commit.sh\nexit 0\n' >"$TMP/husky/pre-commit"; git config core.hooksPath "$TMP/husky"; edit a/src/base.ts; has "$RUNS" "tsc a"
t "AC2 a checkout without check-commit.sh"
fresh; git rm -q .claude/scripts/check-commit.sh; edit a/src/base.ts; has "$RUNS" "tsc a"
t "AC2 a table of three columns with the check active runs its lint at the edit and its type check at the commit"
fresh; printf 'a/\ta\tnpx eslint --fix {file}\na/\ta\tnpx tsc --noEmit\n' >.project/facts/checks.tsv
edit a/src/base.ts; eq "$RUNS" "eslint a [./src/base.ts] --fix"
echo two >a/src/base.ts; commit_all; eq "$(cut -d' ' -f1-3 <<<"$RUNS")" "tsc a --noEmit"

# --- AC3: what a commit runs ----------------------------------------------------------------------------------------
fresh
t "AC3 one lint run per app on its own files without --fix, each project check once, nothing changed"
echo FIXME >a/src/one.ts; echo ok >a/src/two.tsx; echo ok >b/src/three.ts; git add -A; before=$(state); disk=$(cat a/src/one.ts)
commit -m three; eq "$RC" 0
eq "$(grep -c '^eslint a' <<<"$RUNS")" 2; has "$RUNS" "eslint a [./src/one.ts] ./src/one.ts"; hasnt "$RUNS" "--fix"
eq "$(grep -c '^\[commit\] a: npx eslint' <<<"$OUT")" 1; has "$OUT" "[commit] a: npx eslint <2 files>: passed"
eq "$(grep -c '^tsc a' <<<"$RUNS")" 1; eq "$(grep -c '^tsc b' <<<"$RUNS")" 1
eq "$(cat a/src/one.ts)" "$disk"; eq "$(git ls-files -s)" "$(grep -v '^[AMD ][AMD ] ' <<<"$before")"
t "AC3 the checks see no GIT_DIR and no GIT_INDEX_FILE"
hasnt "$(grep -v 'GIT_DIR= INDEX=$' <<<"$(grep '^tsc' <<<"$RUNS")")" "tsc"
t "AC3 git commit -a"
echo LINTERR >a/src/one.ts; commit -am all; eq "$RC" 1; has "$RUNS" "eslint a [./src/one.ts]"
t "AC3 git commit <path>: only that file, not what else is staged"
echo ok >b/src/three.ts; echo changed >>b/src/three.ts; git add a; commit -m path b/src/three.ts
eq "$RC" 0; has "$RUNS" "eslint b [./src/three.ts]"; hasnt "$RUNS" "eslint a"
git reset -q --hard
t "AC3 git commit --amend checks what is added to the commit"
echo LINTERR >a/src/am.ts; git add -A; commit --amend --no-edit; eq "$RC" 1
echo ok >a/src/am.ts; git add -A; commit --amend --no-edit; eq "$RC" 0; has "$RUNS" "eslint a [./src/am.ts]"
t "AC3 a deletion starts the project check only"
git rm -q a/src/am.ts; commit -m del; eq "$RC" 0; eq "$(cut -d' ' -f1,2 <<<"$RUNS")" "tsc a"
t "AC3 a rename from one app to another: project check of both, lint of the new one"
git mv a/src/two.tsx b/src/two.tsx; commit -m rename; eq "$RC" 0
eq "$(cut -d' ' -f1-3 <<<"$RUNS")" $'eslint b [./src/two.tsx]\ntsc a --noEmit\ntsc b --noEmit'
t "AC3 a prefix outside the working directory: the project check of the row's app"
echo two >shared/x.ts; commit_all; eq "$(cut -d' ' -f1-2 <<<"$RUNS")" "tsc b"
t "AC3 names with spaces, \$(…), a leading dash and an ampersand are data"
echo ok >'a/src/sp ace.ts'; echo LINTERR >'a/src/$(touch pwned);x.ts'; echo ok >'a/src/-n&.ts'; commit_all
eq "$RC" 1; has "$RUNS" '[./src/sp ace.ts]'; has "$RUNS" '[./src/$(touch pwned);x.ts]'; has "$RUNS" '[./src/-n&.ts]'
has "$OUT" '$(touch pwned);x.ts'; eq "$(find . -name pwned)" ""
git reset -q --hard
t "AC3 the first commit of a repository"
fresh; rm -rf .git; git init -q; git config core.hooksPath "$R/.githooks"; echo TYPEERR >a/src/base.ts; git add -A; commit -m first
eq "$RC" 1; has "$OUT" "src/base.ts(1,1): error TS2322"
echo ok >a/src/base.ts; git add -A; commit -m first; eq "$RC" 0; has "$RUNS" "eslint b [./src/base.ts]"
t "AC3 a linked worktree on another branch: its own files and its own checks.tsv, through the main checkout's hook"
fresh; W="$TMP/wt.$RANDOM"; git worktree add -q -b other "$W"; install_tools "$W/a"
(cd "$W" && printf 'a/\ta\tnpx eslint --from-worktree {files}\n' >.project/facts/checks.tsv; echo LINTERR >"$W/a/src/w.ts")
cd "$W" || exit 1; commit_all; eq "$RC" 1; eq "$RUNS" "eslint a [./src/w.ts] --from-worktree"; has "$OUT" "$W/a/src/w.ts"
t "AC3 a branch without check-commit.sh commits without the check"
git rm -qf .claude/scripts/check-commit.sh; commit_all; eq "$RC" 0; eq "$RUNS$OUT" ""
cd "$R" || exit 1
t "AC3 a file reached through a symlink is skipped and named"
ln -s ../../docs/d.md a/src/link.ts; commit_all; eq "$RC" 0; has "$OUT" "skipped, a symlink on the path: a/src/link.ts"; eq "$RUNS" ""

# --- AC4, AC5, AC6: errors ------------------------------------------------------------------------------------------
fresh
t "AC4 a type error in an own file refuses the commit, with file, line and message"
echo TYPEERR >a/src/bad.ts; commit_all; eq "$RC" 1
has "$OUT" "src/bad.ts(1,1): error TS2322: bad type."; has "$OUT" "  more about it"; has "$OUT" "[commit] REFUSED"
eq "$(git log --format=%s)" base
t "AC4 a lint error in an own file refuses the commit, with file, line and message"
echo LINTERR >a/src/bad.ts; commit_all; eq "$RC" 1
has "$OUT" "a/src/bad.ts"; has "$OUT" "1:5  error  bad lint"; has "$OUT" "FAILED, 1 error"
t "AC4 a lint error refuses the commit when the environment forces colours"
export FORCE_COLOR=1; commit_all; unset FORCE_COLOR; eq "$RC" 1; has "$OUT" "FAILED, 1 error"
t "AC4 an own file no row covers still counts as own"
git reset -q --hard; echo ok >b/src/base2.ts; echo TYPEERR >shared/x.ts
printf 'b/\tb\tnpx tsc --noEmit\n' >.project/facts/checks.tsv; commit_all; eq "$RC" 1; has "$OUT" "../shared/x.ts(1,1)"
t "AC4 a tsconfig that asks for pretty output is overruled"
has "$RUNS" "tsc b --noEmit --pretty false"
t "AC5 errors only in other files: one line with the counts and the command, the commit goes through"
fresh; echo TYPEERR >b/src/left1.ts; echo TYPEERR >b/src/left2.ts; echo ok >b/src/mine.ts; git add b/src/mine.ts; commit -m mine
eq "$RC" 0; has "$OUT" "[commit] b: 2 errors in 2 other files, not refused; list them with: (cd b && npx tsc --noEmit)"
hasnt "$OUT" "left1.ts"; eq "$(grep -c 'other file' <<<"$OUT")" 1
t "AC5 errors in files git ignores are not counted"
rm b/src/left1.ts b/src/left2.ts; mkdir b/.next; echo TYPEERR >b/.next/types.ts; echo two >b/src/mine.ts; git add b/src/mine.ts; commit -m ignored
eq "$RC" 0; hasnt "$OUT" "other file"; has "$OUT" "no errors in the commit's files"
t "AC6 no file under a prefix: nothing run, nothing printed, under 0.5 seconds"
fresh; echo two >docs/d.md; echo x >a/notes.md; echo x >docs/loose.ts; git add -A
start=$(date +%s%N); OUT=$(bash .githooks/pre-commit 2>&1); RC=$?; ms=$(( ($(date +%s%N) - start) / 1000000 ))
eq "$RC$OUT" 0; [ "$ms" -lt 500 ] && pass || fail "took $ms ms"
commit -m docs; eq "$RC" 0; eq "$RUNS$OUT" ""
t "AC6 a repository without checks.tsv"
git rm -q .project/facts/checks.tsv; echo LINTERR >a/src/base.ts; commit_all; eq "$RC" 0; eq "$RUNS$OUT" ""

# --- AC7, AC8, AC9: checks that cannot answer -----------------------------------------------------------------------
fresh
t "AC7 dependencies not installed: one line naming the app, the others checked, nothing downloaded"
echo LINTERR >c/src/base.ts; echo ok >a/src/x.ts; commit_all; eq "$RC" 0
eq "$(grep -c '^\[commit\] c: ' <<<"$OUT")" 1; has "$OUT" "[commit] c: not checked, its dependencies are not installed"
has "$RUNS" "eslint a"; eq "$(find c -name node_modules)" ""; eq "$(find "$HOME" -name _npx)" ""
t "AC7 a tool installed at the root of the checkout serves its apps"
install_tools .; echo LINTERR 2 >c/src/base.ts; commit_all; eq "$RC" 1; has "$RUNS" "eslint c"

# App a with two generated clients and a copy of shared/, all current.
fresh_generated() {
  fresh
  printf 'a/\ta\tnpx eslint {files}\tcommit\n' >.project/facts/checks.tsv
  row a/ a 'npx tsc --noEmit' "${1-commit}" 'gen/main:schema.main:npm run gen;gen/admin:schema.admin:npm run gen; src/shared-data:../shared:node sync.mjs'
  echo m >a/schema.main; echo m >a/schema.admin; mkdir -p a/gen/main a/gen/admin a/src/shared-data
  git add -A; git commit -qnm generated
  touch -d '1 minute ago' a/schema.main a/schema.admin; echo g >a/gen/main/client.ts; echo g >a/gen/admin/client.ts; cp shared/x.ts a/src/shared-data/
}
fresh_generated
t "AC8 generated files current: a type error refuses"
echo TYPEERR >a/src/s.ts; commit_all; eq "$RC" 1; hasnt "$OUT" "generate them"
t "AC8 one of two clients missing: type errors shown, not refused, one line with the command"
rm -r a/gen/admin; commit -m stale; eq "$RC" 0
has "$OUT" "src/s.ts(1,1): error TS2322"; has "$OUT" "[commit] a: generated files are missing or outdated; generate them with: (cd a && npm run gen)"
eq "$(grep -c 'generate them' <<<"$OUT")" 1
t "AC8 lint errors still refuse"
echo LINTERR TYPEERR >a/src/s.ts; commit_all; eq "$RC" 1; has "$OUT" "bad lint"; has "$OUT" "NOT REFUSED"
t "AC8 a client older than its schema"
fresh_generated; touch -d '1 minute' a/schema.main; echo TYPEERR >a/src/s.ts; commit_all; eq "$RC" 0; has "$OUT" "npm run gen)"
t "AC8 a when of - is the default, with fresh in its own column"
fresh_generated -; rm -r a/gen/main; echo TYPEERR >a/src/s.ts; commit_all; eq "$RC" 0; has "$OUT" "npm run gen)"
t "AC8 an empty when shifts fresh into its place: said, and the row keeps its default moment"
fresh_generated ""; echo TYPEERR >a/src/s.ts; commit_all; eq "$RC" 1; has "$OUT" "is not edit, commit, both or -"
t "AC8 an outdated copy of shared/ is told by content, whatever the dates"
fresh_generated; touch -d '1 minute' shared/x.ts; echo TYPEERR >a/src/s.ts; commit_all; eq "$RC" 1
echo changed >shared/x.ts; commit_all; eq "$RC" 0; has "$OUT" "(cd a && node sync.mjs)"
t "AC8 a source file whose copy is missing"
fresh_generated; echo n >shared/new.ts; echo NEWCOPY >a/src/s.ts; commit_all; eq "$RC" 0; has "$OUT" "(cd a && node sync.mjs)"
rm shared/new.ts; echo NEWCOPY 2 >a/src/s.ts; commit_all; eq "$RC" 1
t "AC9 a check that crashes: its last 20 lines, not refused, never called clean"
fresh; echo LINTCRASH >a/src/cr.ts; git add -A; export TSC_CRASH=1; commit -m crash; unset TSC_CRASH; eq "$RC" 0
has "$OUT" "npx eslint ./src/cr.ts: NO ANSWER (exit 2"; has "$OUT" "y.js:11:5"; hasnt "$OUT" "y.js:10:5"
has "$OUT" "npx tsc --noEmit: NO ANSWER (exit 139"; has "$OUT" "crash line 11"; hasnt "$OUT" "crash line 10"; hasnt "$OUT" "passed"

# --- AC10, AC11, AC12 -----------------------------------------------------------------------------------------------
fresh
t "AC10 an own file with changes left out: the file on disk is checked, one line says so"
echo ok >a/src/part.ts; echo ok >b/src/part.ts; git add -A; echo LINTERR >a/src/part.ts; echo two >b/src/part.ts; commit -m part; eq "$RC" 1
eq "$(grep -c 'left out of the commit' <<<"$OUT")" 1; has "$OUT" "a/src/part.ts, b/src/part.ts"
t "AC10 an own file deleted on disk only is not passed to the lint"
rm a/src/part.ts; commit -m part; eq "$RC" 0; hasnt "$RUNS" "eslint a"; has "$OUT" "a/src/part.ts"
t "AC11 at most 3 checks at once, their reports one after the other in the order of the table"
fresh; printf '' >.project/facts/checks.tsv
for n in 1 2 3 4 5; do row a/ a "npx tsc --noEmit --n $n"; done
echo TYPEERR >a/src/p.ts; git add -A; rm -f "$LOG.parallel"; TSC_SLEEP=1; export TSC_SLEEP; commit -m pool; unset TSC_SLEEP
eq "$(sort -n "$LOG.parallel" | tail -1)" 3
eq "$(sed -nE 's/^\[commit\] a: npx tsc --noEmit --n ([0-9]).*/\1/p; s/^\[check\] src.*/x/p' <<<"$OUT" | tr -d '\n')" 1x2x3x4x5x
t "AC12 the owner's --no-verify runs nothing"
commit -nm skipped; eq "$RC" 0; eq "$RUNS$OUT" ""
t "Out of scope: a merge with conflicts finished by git commit is not checked"
fresh; git switch -qc side; echo one >a/src/m.ts; commit_all; git switch -q main; echo two >a/src/m.ts; commit_all
git merge side >/dev/null 2>&1; echo LINTERR TYPEERR >a/src/m.ts; git add -A; commit -m merged; eq "$RC" 0; eq "$RUNS$OUT" ""
eq "$(git log -1 --format=%s)" merged

t "AC18 the files project-init installs are recorded as executable"
# The mode git records, not the one on disk: with core.fileMode=false a `chmod +x` never reaches the other checkouts.
for file in skills/project-init/templates/pre-commit scripts/check-commit.sh; do
  eq "$(git -C "$PLUGIN" ls-files -s -- "$file" | cut -d' ' -f1)" 100755 "$file"
done

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
