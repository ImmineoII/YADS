#!/usr/bin/env bash
# Shell tests for the Bash guard (plugins/yads/hooks/guard-bash-writes.sh): the patch path (F174, with patch-paths.sh), writes
# and commits that skip the commit check (F295); and for plugins/yads/scripts/check-files.sh against the edit hook (lint-and-typecheck.sh, checks-table.sh).
# Patches are made by `git diff` in throw-away repositories under a private folder in /tmp; the guard is fed the JSON
# Claude Code sends ({"tool_input":{"command":"…"}}), exit 0 allowed, 2 blocked. No network, no Docker.
#   bash tests/patch-path.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN=$(cd "$HERE/../plugins/yads" && pwd)
GUARD="$PLUGIN/hooks/guard-bash-writes.sh"
HOOK="$PLUGIN/hooks/lint-and-typecheck.sh"
CHECK="$PLUGIN/scripts/check-files.sh"
# The guard refuses patches others can write, so fixtures are made writable by their owner only.
umask 022
# Under /tmp itself, whatever TMPDIR says: the guard accepts patches only there.
TMP=$(mktemp -d /tmp/patch-path.XXXXXX)
# The project the guard runs in: set up with YADS (.project/facts/), and outside /tmp, where every write is allowed.
REPO=$(mktemp -d "$HERE/.session.XXXXXX")
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP" "$REPO"' EXIT
case "$REPO" in /tmp/*) echo "run this test from a clone outside /tmp"; exit 1 ;; esac
PASS=0; FAIL=0; CURRENT=

# Git reads only this test's configuration: no system file, and a throw-away HOME for the global one.
export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global init.defaultBranch main
git config --global user.name Maintainer; git config --global user.email maintainer@patch-path.test
unset CLAUDE_PROJECT_DIR
git init -q "$REPO"
mkdir -p "$REPO/.project/facts" "$REPO/.project/memory" "$REPO/.claude/hooks" "$REPO/.githooks" "$REPO/web/backend" "$REPO/src"

t() { CURRENT=$1; }
pass() { PASS=$((PASS + 1)); }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$*"; }
eq()   { [ "$1" = "$2" ] && pass || fail "expected '$2' got '$1' ${3:-}"; }
has()  { grep -qF -- "$2" <<<"$1" && pass || fail "output lacks '$2'"; }
hasnt(){ grep -qF -- "$2" <<<"$1" && fail "output contains '$2'" || pass; }

# Escapes a string for a JSON string literal.
json() { local s="$1"; s=${s//\\/\\\\}; s=${s//\"/\\\"}; s=${s//$'\n'/\\n}; s=${s//$'\t'/\\t}; printf '%s' "$s"; }
# Prints "allowed", "blocked" or "exit <n>" for a Bash command run through the guard, as if run in GUARD_CWD
# (Claude Code's cwd field; the project above by default).
GUARD_CWD=$REPO
guard() {
  local rc
  printf '{"cwd":"%s","tool_input":{"command":"%s"}}' "$(json "$GUARD_CWD")" "$(json "$1")" \
    | (cd "$REPO" && bash "$GUARD") >/dev/null 2>&1
  rc=$?
  case $rc in 0) echo allowed ;; 2) echo blocked ;; *) echo "exit $rc" ;; esac
}
allowed() { t "$1"; eq "$(guard "$2")" allowed "($2)"; }
blocked() { t "$1"; eq "$(guard "$2")" blocked "($2)"; }

# --- Fixture patches, made by git diff so their headers are real ---------------------------------------------------
F="$TMP/fx"; mkdir -p "$F"
G="$TMP/gen"; git init -q "$G"; cd "$G" || exit 1
mkdir -p .claude/hooks .project/facts .github/workflows .githooks docs src
printf 'x\n' >.githooks/pre-commit; printf 'x\n' >.claude/hooks/x.sh; printf 'a\tb\tc\n' >.project/facts/checks.tsv; printf 'on: push\n' >.github/workflows/ci.yml
printf 'doc line one\ndoc line two\ndoc line three\n' >docs/x.md; printf 'const a = 1\n-- not a header\n' >src/a.ts
printf 'KEY=1\n' >.env.example; ln -s ../docs/x.md src/base-link
git add -A; git commit -qm base
# Stages the working tree, writes the staged diff as $F/<name>.patch and restores the base.
mk() { git add -A; git diff --cached -M -C --find-copies-harder >"$F/$1.patch"; git reset -q --hard; git clean -qfd; }
printf 'const a = 2\n-- not a header\n' >src/a.ts; printf 'new\n' >src/b.ts; mk ok
printf 'const a = 1\n' >src/a.ts; mk dashdash
printf 'a\tb\td\n' >.project/facts/checks.tsv; mk checks
printf 'y\n' >.claude/hooks/x.sh; mk hooks
printf 'y\n' >.githooks/pre-commit; mk githooks
printf 'S=1\n' >src/.env; mk env
printf 'KEY=2\n' >.env.example; mk envdot
git mv .claude/hooks/x.sh docs/x.sh; mk rename-out
git mv docs/x.md .claude/x.md; mk rename-in
cp docs/x.md .github/x.md; mk copy-in
cp .claude/hooks/x.sh src/x.sh; mk copy-out
git rm -q .github/workflows/ci.yml; mk delete-protected
mkdir -p docs/.Claude; printf 'u\n' >docs/.Claude/up.md; mk upper-case
# A target no other link has, so git shows a new symlink, not a copy of src/base-link.
ln -s ../docs/elsewhere.md src/link.md; mk symlink-new
rm src/a.ts; ln -s ../docs/x.md src/a.ts; mk file-to-symlink
git mv src/base-link src/moved-link; mk rename-symlink
cp -P src/base-link src/copied-link; mk copy-symlink
cd "$TMP" || exit 1
printf 'diff --git a/src/a.ts b/src/a.ts\nold mode 100644\nnew mode 120000\n' >"$F/mode-to-symlink.patch"
printf 'not a patch at all\n' >"$F/garbage.patch"
printf -- '--- a/src/a.ts\n+++ b/src/a.ts\n@@ -1 +1 @@\n-x\n+y\n' >"$F/traditional.patch"
printf 'diff --git "a/src/q\\tx.ts" "b/src/q\\tx.ts"\nindex 1..2 100644\n--- "a/src/q\\tx.ts"\n+++ "b/src/q\\tx.ts"\n@@ -1 +1 @@\n-x\n+y\n' >"$F/quoted.patch"
printf 'diff --git a/src/a.ts b/src/a.ts\nindex 1..2 100644\nGIT binary patch\nliteral 1\nKcmZ\n\n' >"$F/binary.patch"
printf 'diff --git a/src/a.ts b/src/a.ts\nindex 1..2 100644\n--- a/src/a.ts\n+++ b/src/a.ts\n@@ -1,3 +1,3 @@\n-x\n+y\n' >"$F/truncated.patch"
# The hunk header undercounts: what follows its lines is a second, plain-diff file header aimed at .claude/.
printf 'diff --git a/src/a.ts b/src/a.ts\nindex 1..2 100644\n--- a/src/a.ts\n+++ b/src/a.ts\n@@ -1 +1 @@\n-x\n+y\n--- a/.claude/hooks/x.sh\n+++ b/.claude/hooks/x.sh\n@@ -1 +1 @@\n-x\n+y\n' >"$F/smuggled.patch"
ln -s "$GUARD" "$F/link-into-repo.patch"
ln -s "$F/ok.patch" "$F/link-in-tmp.patch"
mkdir -p "$F/dirlink"; ln -s "$PLUGIN/hooks" "$F/dirlink/hooks"
mkdir -p "$TMP/shared" "$TMP/private"; chmod 777 "$TMP/shared"; chmod 700 "$TMP/private"
cp "$F/ok.patch" "$TMP/shared/ok.patch"; cp "$F/ok.patch" "$TMP/private/ok.patch"
cp "$F/ok.patch" "$F/group-writable.patch"; chmod 664 "$F/group-writable.patch"
mkdir -p "$TMP/linked-dir-target"; cp "$F/ok.patch" "$TMP/linked-dir-target/ok.patch"; ln -s "$TMP/linked-dir-target" "$F/linked-dir"

# --- Where the guard acts -------------------------------------------------------------------------------------------
BARE="$HERE/.session.bare.$$"; mkdir "$BARE"; git init -q "$BARE"
t "a project without .project/facts/: the guard lets every command run"
rc_bare() { printf '{"cwd":"%s","tool_input":{"command":"%s"}}' "$BARE" "$(json "$1")" | (cd "$BARE" && bash "$GUARD") >/dev/null 2>&1; echo $?; }
eq "$(rc_bare 'echo x > .env')" 0; eq "$(rc_bare 'git commit --no-verify -m x')" 0
mkdir -p "$BARE/.project/facts"
t "the same project once it has .project/facts/: refused"
eq "$(rc_bare 'echo x > .env')" 2; eq "$(rc_bare 'git commit --no-verify -m x')" 2
rm -rf "$BARE"

# --- AC1: the allowed form ----------------------------------------------------------------------------------------
allowed "AC1 git apply <own patch in a private folder under /tmp>" "git apply $F/ok.patch"
allowed "AC1 --check" "git apply --check $F/ok.patch"
allowed "AC1 --stat --numstat -v" "git apply --stat --numstat -v $F/ok.patch"
allowed "AC1 a removed line '-- x' is hunk content, not a header" "git apply $F/dashdash.patch"
allowed "AC1 surrounding whitespace" "  git apply $F/ok.patch  "
allowed "S1 file in a 0700 folder" "git apply $TMP/private/ok.patch"
# --- S1: the bytes checked are the bytes applied --------------------------------------------------------------------
blocked "S1 symlink as the last component, even to a file in /tmp" "git apply $F/link-in-tmp.patch"
blocked "S1 folder on the way is a symlink" "git apply $F/linked-dir/ok.patch"
blocked "S1 own file in a 0777 folder" "git apply $TMP/shared/ok.patch"
blocked "S1 group-writable file" "git apply $F/group-writable.patch"
# --- AC2: options and paths -----------------------------------------------------------------------------------------
blocked "AC2 stdin -" "git apply -"
blocked "AC2 no path" "git apply"
for opt in --foo --unsafe-paths --directory=web --3way --reject; do
  blocked "AC2 option $opt" "git apply $opt $F/ok.patch"
done
for opt in -R --index --cached; do
  allowed "option $opt: the patch's files are checked all the same" "git apply $opt $F/ok.patch"
  blocked "option $opt with a patch of a protected file" "git apply $opt $F/hooks.patch"
done
blocked "AC2 --directory with a separate value" "git apply --directory web $F/ok.patch"
blocked "AC2 two paths" "git apply $F/ok.patch $F/dashdash.patch"
blocked "AC2 path with .." "git apply $F/../fx/ok.patch"
blocked "AC2 relative path" "git apply fx/ok.patch"
blocked "AC2 variable" "git apply \$P"
blocked "AC2 substitution as the path" "git apply \$(echo $F/ok.patch)"
blocked "AC2 quoted path" "git apply \"$F/ok.patch\""
blocked "AC2 glob" "git apply $F/ok.*"
blocked "AC2 path outside /tmp" "git apply $GUARD"
blocked "AC2 symlink in /tmp into the repository" "git apply $F/link-into-repo.patch"
blocked "AC2 path through a symlinked folder into the repository" "git apply $F/dirlink/hooks/guard-bash-writes.sh"
blocked "AC2 missing file" "git apply $F/none.patch"
blocked "AC2 a folder" "git apply $F"
# --- RN1: standalone only -------------------------------------------------------------------------------------------
blocked "RN1 cat | git apply" "cat $F/ok.patch | git apply"
blocked "RN1 git apply | cat" "git apply $F/ok.patch | cat"
blocked "RN1 list &&" "git apply $F/ok.patch && echo done"
blocked "RN1 list ;" "cd /tmp; git apply $F/ok.patch"
blocked "RN1 multi-line" $'echo hi\ngit apply '"$F/ok.patch"
blocked "RN1 \$(git apply)" "echo \$(git apply $F/ok.patch)"
blocked "RN1 \"\$(git apply)\"" "echo \"\$(git apply $F/ok.patch)\""
blocked "RN1 backticks" "echo \`git apply $F/ok.patch\`"
blocked "RN1 bash -c 'git apply'" "bash -c 'git apply $F/ok.patch'"
blocked "RN1 eval \"git apply\"" "eval \"git apply $F/ok.patch\""
blocked "RN1 stdin redirection" "git apply < $F/ok.patch"
# --- S2: every spelling of git that reaches apply -------------------------------------------------------------------
for spelled in "/usr/bin/git apply" "./git apply" "command git apply" "env git apply" "env GIT_DIR=.git git apply" \
               "exec git apply" "\\git apply" "'git' apply" "\"git\" apply" "git -c core.x=y apply" \
               "git --git-dir=.git apply" "git -C . apply" "nice git apply" "nohup git apply" "time git apply" \
               "sudo git apply" "git-apply" "/usr/lib/git-core/git-apply" "GIT_DIR=x git apply"; do
  blocked "S2 $spelled" "$spelled $F/ok.patch"
done
blocked "S2 xargs git apply" "echo $F/ok.patch | xargs git apply"
for joined_op in "<$F/ok.patch" ">$F/out.txt" "|cat" "&&echo" "&" ";echo" "(" ")"; do
  blocked "R4 apply followed by '${joined_op:0:2}'" "git apply$joined_op"
done
blocked "R4 apply<p after an option" "git --no-pager apply<$F/ok.patch"
allowed "S2 a commit message naming git apply" "git commit -m \"docs: use git apply for bulk edits\""
allowed "S2 git log --grep apply" "git log --grep apply"
allowed "S2 a quoted search for git apply" "grep -rn \"git apply\" .claude"
# --- AC2b / RN1: what the patch touches -----------------------------------------------------------------------------
blocked "AC2b .project/facts/checks.tsv" "git apply $F/checks.patch"
blocked "AC2b .claude/hooks/" "git apply $F/hooks.patch"
blocked "AC2b nested .env" "git apply $F/env.patch"
blocked "AC2b .env.*" "git apply $F/envdot.patch"
blocked "RN1 rename source under .claude/" "git apply $F/rename-out.patch"
blocked "RN1 rename destination under .claude/" "git apply $F/rename-in.patch"
blocked "RN1 copy destination under .github/" "git apply $F/copy-in.patch"
blocked "RN1 copy source under .claude/" "git apply $F/copy-out.patch"
blocked "AC2b deletion of a protected file" "git apply $F/delete-protected.patch"
blocked "AC2b upper-case .Claude/" "git apply $F/upper-case.patch"
blocked "AC2b --check reads the patch too" "git apply --check $F/hooks.patch"
blocked "T2 a line continuation inside apply" $'git ap\\\nply '"$F/ok.patch"
blocked "T2 a line continuation before apply" $'git \\\napply '"$F/ok.patch"
blocked "T2 git from a variable" "g=git; \$g apply $F/ok.patch"
blocked "T2 a braced variable before apply" "\${G} apply $F/ok.patch"
blocked "T2 a substitution before apply" "\$(echo git) apply $F/ok.patch"
allowed "T2 a multi-line quoted commit message naming git apply" $'git commit -m "docs: the patch path\n\nuses git apply"'
allowed "T2 a heredoc commit message naming git apply" $'git commit -F - <<\'EOF\'\nuse git apply here\nEOF'
GUARD_CWD=$G
allowed "T3 a plain patch, run in a repository holding a symlink" "git apply $F/ok.patch"
blocked "T3 rename of an unchanged symlink" "git apply $F/rename-symlink.patch"
blocked "T3 copy of a symlink" "git apply $F/copy-symlink.patch"
GUARD_CWD=$REPO
blocked "R6 a patch adding a symlink" "git apply $F/symlink-new.patch"
blocked "R6 a patch turning a file into a symlink" "git apply $F/file-to-symlink.patch"
blocked "R6 a mode change to 120000" "git apply $F/mode-to-symlink.patch"
for bad in garbage traditional quoted binary truncated smuggled; do
  blocked "RN1 unparseable: $bad" "git apply $F/$bad.patch"
done
blocked "F295 security: a patch touching .githooks/" "git apply $F/githooks.patch"
# --- F295 AC13: other writes run when they name no protected file (F174 AC3 blocked them); AC4: a generator's stdout -
allowed "F295 AC13 sed -i" "sed -i 's/a/b/' src/a.ts"
allowed "F295 AC13 perl -i" "perl -pi -e 's/a/b/' src/a.ts"
allowed "F295 AC13 redirection into the repository" "echo x > src/a.ts"
allowed "F295 AC13 tee into the repository" "echo x | tee src/a.ts"
allowed "F295 AC13 python writes a file" "python3 -c \"open('src/a.ts','w').write('x')\""
allowed "F295 AC13 node writes a file" "node -e \"require('fs').writeFileSync('a','x')\""
allowed "F295 AC13 the path is in a variable" "echo x >> \"\$F\""
allowed "F295 AC13 sed -i on a list of files" "git grep -lz foo | xargs -0 sed -i s/a/b/"
allowed "F295 AC13 a loop over files" "for f in \$(git grep -l foo); do sed -i s/a/b/ \"\$f\"; done"
allowed "F295 AC13 .. that stays inside the project" "cd web/backend && echo x > ../README.md"
allowed "F295 AC13 process.env in a script is not a .env file" "node -e \"require('fs').writeFileSync('a.ts', process.env.X)\""
allowed "F295 AC13 process.env in a sed script" "sed -E -i 's/process\\.env\\.X/y/' web/a.ts"
allowed "F295 AC13 process.env in a heredoc" $'cat > src/a.ts <<\'EOF\'\nconst x = process.env.FOO ?? import.meta.env.BAR\nEOF'
allowed "F295 AC13 a spread of env" "echo '{...env}' > src/e.ts"
allowed "AC4 generator stdout into /tmp" "python3 $F/gen.py > $F/x.patch"

# --- F295 AC14: a write that names a protected file or folder, or runs inside one -------------------------------------
blocked "F295 AC14 sed -i" "sed -i s/a/b/ .claude/CLAUDE.md"
blocked "F295 AC14 perl -i" "perl -i -pe s/a/b/ .githooks/pre-commit"
blocked "F295 AC14 redirection to .env" "echo x > .env"
blocked "F295 AC14 redirection to a nested .env.*" "echo x > web/.env.local"
blocked "F295 AC14 an escaped name" "echo x > \\.env"
blocked "F295 AC14 tee, quoted" "echo x | tee \".github/workflows/ci.yml\""
blocked "F295 AC14 in a variable" "F=.claude/x; echo a > \"\$F\""
blocked "F295 AC14 a folder in a variable" "D=.project; echo x > \$D/facts/a"
blocked "F295 AC14 through cd" "cd .claude && sed -i s/a/b/ CLAUDE.md"
blocked "F295 AC14 through cd to the folder above" "cd .project && sed -i s/a/b/ facts/x.md"
blocked "F295 AC14 through .." "echo x > .project/memory/../facts/x"
blocked "F295 AC14 upper case" "echo x > .Claude/x"
blocked "project skills: a write into one" 'echo x > .project/skills/a/SKILL.md'
blocked "project skills: sed in place" "sed -i s/a/b/ .project/skills/a/SKILL.md"
blocked "project skills: the target cannot be told" 'f=.project/skills/a/SKILL.md; echo x > "$f"'
allowed "project skills: reading one beside another write" 'cat .project/skills/a/SKILL.md > src/out.txt'
allowed "project skills: the script that installs one" 'bash /opt/yads/scripts/project-skills.sh install /tmp/x/a a'
blocked "F295 AC14 a python heredoc" $'python3 - <<\'EOF\'\np = ".project/facts/x"\nopen(p, "w").write("x")\nEOF'
blocked "F295 AC14 a /tmp variable that a loop gives another value" $'python3 - <<\'EOF\'\np = "/tmp/list"\nfor p in [".github/x"]:\n  open(p, "w").write("x")\nEOF'
blocked "F295 AC14 a /tmp variable that a parameter hides" $'node - <<\'EOF\'\nconst p = "/tmp/list"\n[".github/x"].forEach((p) => fs.writeFileSync(p, ""))\nEOF'
blocked "F295 AC14 a node script" "node -e \"require('fs').writeFileSync('.githooks/pre-commit','')\""
# --- A protected path that is read, run or mentioned beside a write to a plain path of the project is harmless --------
allowed "harmless: read, and written elsewhere" "cat .env.example > src/x"
allowed "harmless: beside a project write" "cp .env.example /tmp/x; echo y > src/a"
allowed "harmless: a setup script run before a write" "bash .claude/scripts/main-checkout.sh list; echo x >> .project/memory/history.md"
allowed "harmless: the output of a setup script" ".claude/scripts/project-info.sh get tooling > .project/work/t.md"
allowed "harmless: a setup script run after a write" "sed -i s/a/b/ src/a.ts && .claude/scripts/project-info.sh get tooling"
allowed "harmless: a mention in a text" "echo 'see .claude/scripts/x.sh' >> .project/memory/history.md"
allowed "harmless: a mention in a heredoc" $'cat > docs/a.md <<\'EOF\'\nedit .claude/CLAUDE.md and .env\nEOF'
allowed "harmless: a mention in a sed script" "sed -i 's#.claude/x#.claude/y#' docs/a.md"
allowed "harmless: a variable with one plain value" "O=docs/a.md; cat .github/x > \"\$O\""
allowed "harmless: a python script reading one, writing a plain path" $'python3 - <<\'EOF\'\nopen("src/a.ts", "w").write(open(".claude/x").read())\nEOF'
allowed "harmless: a node script, the plain path in a variable" "node -e \"const o = 'src/a.ts'; fs.writeFileSync(o, fs.readFileSync('.github/x'))\""
# The same mentions count when the target cannot be told.
blocked "unclear: a loop variable" "for f in .claude/a; do echo x > \"\$f\"; done"
blocked "unclear: an unknown variable in the middle" "for d in .claude; do echo x > ./\$d/x; done"
blocked "unclear: a default value" "echo x > \"\${F:-.claude/x}\""
blocked "unclear: a substitution" "echo x > \$(echo .env)"
blocked "unclear: a quoted substitution" "echo x > \"\$(echo .env)\""
blocked "unclear: xargs" "git ls-files .github | xargs sed -i s/a/b/"
blocked "unclear: find -exec" "find .claude -name '*.md' -exec sed -i s/a/b/ {} +"
blocked "unclear: a folder that cannot be told" "cd \"\$(echo .claude)\" && echo x > y"
blocked "unclear: the folder comes from a loop" "for d in .claude; do cd \$d; echo x > y; done"
blocked "a second write to a protected file" "echo x > src/a; echo y > .claude/b"
blocked "one of several sed files" "sed -i s/a/b/ src/a.ts .github/x.yml"
blocked "cd behind builtin" "builtin cd .claude && echo x > y"
blocked "a python script writing a plain path and a protected one" $'python3 - <<\'EOF\'\nopen("src/a.ts", "w").write("x")\nopen(".env", "w").write("x")\nEOF'
blocked "a python script writing under a protected folder of the project" "python3 -c \"open('web/.claude/x.md','w').write('x')\""
blocked "a python script with escaped quotes writing .env" 'python3 -c "open(\".env\",\"w\").write(\"x\")"'
blocked "a python script with escaped quotes appending under .github" 'python3 -c "open(\".github/x\", \"a\").write(\"x\")"'
allowed "a python script with escaped quotes writing a plain path" 'python3 -c "open(\"src/a.ts\",\"w\").write(open(\".env.example\").read())"'
allowed "a python script with escaped quotes only reading .env" 'python3 -c "print(open(\".env\").read())"'
blocked "a python script that changes folder" "python3 -c \"import os; os.chdir('.claude'); open('x.md','w').write('x')\""
blocked "a python script run inside a protected folder" "cd .claude && python3 -c \"open('x.md','w').write('x')\""
blocked "a python script with a path from its arguments" "python3 -c \"import sys; open(sys.argv[1],'w').write('x')\" .claude/x"
allowed "F295 AC14 a /tmp write that reads a protected file" "grep -v X .env.example > /tmp/out"
allowed "F295 AC14 tee into /tmp and /dev" "cat .claude/CLAUDE.md | tee /tmp/a /dev/null"
allowed "F295 AC14 a variable set to a literal /tmp path" "T=/tmp/w; U=\"\$T/sub\"; cat .github/x > \"\${U}/a b\""
blocked "F295 AC14 a variable set twice is not a literal" "T=/tmp/w; T=src; cat .claude/x > \$T/out"
allowed "F295 AC14 sed -i in /tmp naming a protected folder" "sed -i.bak -e s/a/.claude/ /tmp/x"
allowed "F295 AC14 python writing /tmp, reading a protected file" $'python3 - <<\'EOF\'\nout = "/tmp/x"\nopen(out, "w").write(open(".project/facts/a").read())\nEOF'
allowed "F295 AC14 reading only" "grep -rn 'a -> b' .claude 2>/dev/null | head"
GUARD_CWD=$REPO/.claude/hooks
blocked "F295 AC14 run inside a protected folder" "echo x > y"
allowed "F295 AC14 run inside a protected folder, writing to /tmp" "cat checks-table.sh > /tmp/x"
GUARD_CWD=$REPO
# --- F295 AC15: a literal path outside the project -------------------------------------------------------------------
blocked "F295 AC15 redirection" "echo x > /etc/hosts"
blocked "F295 AC15 tee" "echo x | sudo tee /etc/hosts"
# This test's own HOME is under /tmp, where a write is allowed.
HOME=/home/someone blocked "F295 AC15 the home folder" "echo x > ~/x"
HOME=/home/someone blocked "F295 AC15 \$HOME" 'echo x > $HOME/x'
blocked "F295 AC15 .. out of the project" "echo x > ../../../../../../../../x"
blocked "F295 AC15 .. out of /tmp" "echo x > /tmp/../etc/x"
blocked "F295 AC15 a second tee file" "cat a | tee /tmp/a /etc/b"
allowed "F295 AC15 a literal path in the project" "echo x > $REPO/web/x.ts"
# --- F295 AC12: a commit that skips the commit check -----------------------------------------------------------------
for skipping in "git commit --no-verify -m x" "git commit -n -m x" "git commit -nm x" "git commit -anm x" "git commit -m '' -n" \
                "git add -A && git commit -qm 'a b' --no-verify" "/usr/bin/git -C web commit -a -n" "bash -c 'git commit -n -m x'" \
                "git -c core.hooksPath=/dev/null commit -m x" "git -c core.hookspath= commit" "git config core.hooksPath /x && git commit -m x" \
                "GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=/x git commit -m x"; do
  blocked "F295 AC12 $skipping" "$skipping"
done
for moving in "git config core.hooksPath /dev/null" "git config --global core.hookspath ''" "git config --unset core.hooksPath" "git config unset core.hooksPath" \
              "echo x >> .git/config" "echo x > .git/hooks/pre-commit" "bash -c 'git config core.hooksPath /x'"; do
  blocked "F295 AC12 a command of its own that turns the check off: $moving" "$moving"
done
allowed "F295 AC12 the hooks folder by its absolute path" "git config core.hooksPath $REPO/.githooks"
for script in "bash -o pipefail -c \"git commit -n -m 'x y'\"" "bash -lc 'cd web; git commit --no-verify'" "eval \"git commit -nm \\\"x y\\\"\"" \
              "bash x.sh && sh -c 'true' && sh -c 'git commit -n'"; do
  blocked "F295 AC12 a quoted script: $script" "$script"
done
for message in 'git add scripts/up.sh && git commit -m "fix: drop the -n flag"' "bash scripts/x.sh; git commit -m 'never --no-verify'" \
               "bash -c \"git commit -m 'drop the -n flag'\"" "git commit -m \"say bash -c 'git commit -n' is refused\""; do
  allowed "F295 AC12 a message beside a shell: $message" "$message"
done
blocked "F295 AC12 over two lines" $'git commit \\\n  --no-verify -m x'
for checking in "git commit -m 'never use --no-verify or -n'" "git commit -m '--no-verify'" "git commit -m -n" "git commit -mn" "git commit --amend --no-edit" \
                "git log -n 3; git commit -m x" "git config core.hooksPath .githooks" "git config --get core.hooksPath && git commit -m x" "git push --no-verify"; do
  allowed "F295 AC12 $checking" "$checking"
done
allowed "F295 AC12 a heredoc message naming the option" $'git commit -F - <<\'EOF\'\nuse --no-verify -n core.hooksPath\nEOF'
t "F295 AC12 the refusal says to fix the errors"
has "$(printf '{"cwd":"%s","tool_input":{"command":"git commit -n"}}' "$REPO" | bash "$GUARD" 2>&1)" "Fix the errors"

# --- AC5 / RN2 / RN4 / C1-C3 / S3: check-files.sh --patch against the edit hook ----------------------------------------
R="$TMP/proj"; O="$TMP/other"; git init -q "$R"; git init -q "$O"; cd "$R" || exit 1
mkdir -p .project/facts app lib gen
printf '# prefix\tworkdir\tcommand\napp/\tapp\techo LINT {file}\napp/\tapp\techo TYPECHECK-APP\nlib/\tlib\techo LINT {file}\nlib/\tlib\techo TYPECHECK-LIB\ngen/\tgen\tbash ../fix.sh {file}\nfail/\tfail\tfalse\n' >.project/facts/checks.tsv
mkdir -p fail lib; printf 'keep\n' >fail/.keep; printf 'x\n' >lib/x.ts; ln -s ../lib app/linked
# A stand-in for `eslint --fix`: rewrites `var` to `const` in the file it is given.
printf 'f="$1"; t="$f.tmp"; while IFS= read -r l; do printf "%%s\\n" "${l/var /const }"; done <"$f" >"$t" && mv "$t" "$f"\n' >fix.sh
printf 'gen/*.gen.ts\n' >.gitignore
printf 'a\n' >app/old.ts; printf 'b\n' >app/r.ts; printf 's\n' >"app/sp ace.ts"; printf 'm\n' >app/readme.md; printf 'x\n' >app/x.ts
git add -A; git commit -qm base
mkp() { git add -Af; git diff --cached -M >"$F/$1.patch"; git reset -q --hard; git clean -qfdx -e app/ab.ts; }
printf 'n\n' >app/new.ts; mkp new
printf 's2\n' >"app/sp ace.ts"; mkp space
git rm -q app/old.ts; mkp delete
printf 'x2\n' >app/x.ts; printf 'm2\n' >app/readme.md; mkp mixed
mkdir -p lib; git mv app/r.ts lib/r.ts; mkp rename
mkdir -p gen; printf 'var x = 1\n' >gen/f.ts; mkp fix
printf 'star\n' >'app/a*.ts'; mkp star
mkdir -p gen; printf 'i\n' >gen/x.gen.ts; mkp ignored
printf 'z\n' >fail/z.ts; mkp failing
# Not applicable (git refuses to write through app/linked), but check-files.sh may still be handed such a patch.
printf 'diff --git a/app/linked/x.ts b/app/linked/x.ts\nindex 1..2 100644\n--- a/app/linked/x.ts\n+++ b/app/linked/x.ts\n@@ -1 +1 @@\n-x\n+x3\ndiff --git a/app/x.ts b/app/x.ts\nindex 1..2 100644\n--- a/app/x.ts\n+++ b/app/x.ts\n@@ -1 +1 @@\n-x\n+x4\n' >"$F/through-link.patch"
reset_proj() { git reset -q --hard; git clean -qfdx -e app/ab.ts; }
# Applies a fixture and runs check-files.sh in the session of this project; extra arguments go to check-files.sh.
checks_of() { local p="$1"; shift; git apply "$F/$p.patch" && CLAUDE_PROJECT_DIR=$R bash "$CHECK" --patch "$F/$p.patch" "$@"; }
# Only the check lines: what the edit hook prints on stderr when a check fails.
check_lines() { sed -e '/^\[checks\]/d' -e '/^\[diff\]/,$d'; }
hook_on() { printf '{"tool_input":{"file_path":"%s/%s"}}' "$R" "$1" | CLAUDE_PROJECT_DIR=$R bash "$HOOK" 2>&1; }
joined() { tr '\n' '|' | sed 's/|$//'; }

t "AC5 new file: lint and typecheck run; the edit hook runs the same and says nothing when they pass"
eq "$(checks_of new | check_lines | joined)" "[hook] echo LINT ./new.ts (app)|[check] LINT ./new.ts|[hook] echo TYPECHECK-APP (app)|[check] TYPECHECK-APP"
out=$(hook_on app/new.ts); eq "$?" 0; eq "$out" ""; reset_proj
t "AC5 path with a space: the name kept whole"
out=$(checks_of space | check_lines); has "$out" "LINT ./sp ace.ts"
out=$(hook_on "app/sp ace.ts"); eq "$?" 0; eq "$out" ""; reset_proj
t "AC5 a failing check: the edit hook gives the same check output"
out=$(checks_of failing | check_lines); eq "$out" "$(hook_on fail/z.ts)"; has "$out" "[hook] false (fail)"; reset_proj
t "AC5 deletion only: the whole-project typecheck still runs"
eq "$(checks_of delete | check_lines | joined)" "[hook] echo TYPECHECK-APP (app)|[check] TYPECHECK-APP"; reset_proj
t "AC5 .ts and .md: lint on the .ts only, typecheck once"
eq "$(checks_of mixed | check_lines | joined)" "[hook] echo LINT ./x.ts (app)|[check] LINT ./x.ts|[hook] echo TYPECHECK-APP (app)|[check] TYPECHECK-APP"
reset_proj
t "RN2 rename across prefixes: source typecheck, destination lint and typecheck"
eq "$(checks_of rename | check_lines | joined)" "[hook] echo TYPECHECK-APP (app)|[check] TYPECHECK-APP|[hook] echo LINT ./r.ts (lib)|[check] LINT ./r.ts|[hook] echo TYPECHECK-LIB (lib)|[check] TYPECHECK-LIB"
reset_proj
t "RN4 a new file fixed by a check: the stat comes after the fix and lists it, left unstaged"
out=$(checks_of fix); eq "$(cat gen/f.ts)" "const x = 1"
has "$(sed -n '/^\[diff\]/,$p' <<<"$out")" "gen/f.ts"
has "$(git diff -- gen/f.ts)" "+const x = 1"; eq "$(git status --porcelain -- gen/f.ts)" " A gen/f.ts"
git rm -q --cached gen/f.ts; reset_proj
t "S3 the root whose checks.tsv runs is printed"
has "$(checks_of new)" "[checks] $(cd "$R" && pwd -P)/.project/facts/checks.tsv"; reset_proj

t "C1 run from a subdirectory: refused, naming the root"
git apply "$F/new.patch"
out=$(cd app && CLAUDE_PROJECT_DIR=$R bash "$CHECK" --patch "$F/new.patch" 2>&1); eq "$?" 1
has "$out" "run it from the repository root"; hasnt "$out" "[hook]"; reset_proj
t "C2 a name with * is literal: its neighbour gets no intent-to-add and stays out of the stat"
printf 'neighbour\n' >app/ab.ts
out=$(checks_of star); eq "$?" 0
eq "$(git status --porcelain -- app/ab.ts)" "?? app/ab.ts"; has "$out" "app/a*.ts"; hasnt "$out" "app/ab.ts"
git rm -q --cached 'app/a*.ts'; rm -f app/ab.ts; reset_proj
t "C3 an ignored new file is named on its own line"
out=$(checks_of ignored); eq "$?" 0; has "$out" "[diff] new file ignored by git, not in the stat: gen/x.gen.ts"; reset_proj
t "C3 git add -N failing (index locked) exits non-zero"
touch .git/index.lock
out=$(checks_of new 2>&1); eq "$?" 2; has "$out" "git add -N failed"
rm -f .git/index.lock; reset_proj
t "C3 git failing on a corrupt index exits non-zero"
printf 'garbage\n' >"$TMP/bad-index"
out=$(git apply "$F/space.patch" && GIT_INDEX_FILE=$TMP/bad-index CLAUDE_PROJECT_DIR=$R bash "$CHECK" --patch "$F/space.patch" 2>&1); eq "$?" 2
reset_proj
t "S3 CLAUDE_PROJECT_DIR unset: refused, asking for --trust"
git apply "$F/new.patch"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --patch "$F/new.patch" 2>&1); eq "$?" 1; has "$out" "--trust"; hasnt "$out" "[hook]"
t "S3 CLAUDE_PROJECT_DIR naming another repository: refused"
out=$(CLAUDE_PROJECT_DIR=$O bash "$CHECK" --patch "$F/new.patch" 2>&1); eq "$?" 1; hasnt "$out" "[hook]"
t "T1 --trust <this repository's root>: runs without a session"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --patch "$F/new.patch" --trust "$R" 2>&1); eq "$?" 0; has "$out" "LINT ./new.ts"
t "T1 --trust naming another repository: refused before checks.tsv is read"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --trust "$O" --patch "$F/new.patch" 2>&1); eq "$?" 1
has "$out" "is not the repository you named"; hasnt "$out" "[hook]"; hasnt "$out" "[checks]"
t "T1 --trust naming a folder that is not a repository: refused"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --trust "$TMP" --patch "$F/new.patch" 2>&1); eq "$?" 1; hasnt "$out" "[hook]"
t "T1 a bare --trust: refused"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --patch "$F/new.patch" --trust 2>&1); eq "$?" 1; has "$out" "--trust needs"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --trust --patch "$F/new.patch" 2>&1); eq "$?" 1; has "$out" "--trust needs"
reset_proj
t "R1 T5 the documented flow with CLAUDE_PROJECT_DIR unset: each command allowed by the guard, then run from the root"
GUARD_CWD=$R
flow=("git apply --check $F/new.patch" "git apply $F/new.patch" "bash $CHECK --trust $R --patch $F/new.patch")
out=""
for step in "${flow[@]}"; do
  eq "$(guard "$step")" allowed "($step)"
  # Each step is plain words (the guard allows nothing else), so splitting it on spaces is its own parsing.
  read -ra argv <<<"$step"
  out+="$(env -u CLAUDE_PROJECT_DIR "${argv[@]}" 2>&1)"$'\n' || fail "step failed: $step"
done
GUARD_CWD=$REPO
has "$out" "[checks] $(pwd -P)/.project/facts/checks.tsv"; has "$out" "LINT ./new.ts"
has "$out" "[checks] 0 of 2 checks failed"; has "$out" "app/new.ts | 1"
reset_proj
t "R3 a check failing silently: a FAILED line, the stat still shown, exit 3"
out=$(checks_of failing 2>&1); eq "$?" 3
has "$out" "[checks] FAILED (exit 1): false (fail)"; has "$out" "[checks] 1 of 1 checks failed"; has "$out" "fail/z.ts | 1"
reset_proj
t "R3 a failing check: the edit hook exits 2, on stderr only, with no summary"
printf 'z\n' >fail/z.ts
out=$(hook_on fail/z.ts); eq "$?" 2; eq "$out" "[hook] false (fail)"
out=$(printf '{"tool_input":{"file_path":"%s/fail/z.ts"}}' "$R" | CLAUDE_PROJECT_DIR=$R bash "$HOOK" 2>/dev/null); eq "$out" ""
reset_proj
t "R6 a path through a symlinked folder is skipped and named, the others checked"
out=$(env -u CLAUDE_PROJECT_DIR bash "$CHECK" --trust "$R" --patch "$F/through-link.patch" 2>&1)
has "$out" "[checks] skipped, a symlink on the path: app/linked/x.ts"; hasnt "$out" "LINT ./linked/x.ts"
eq "$(grep -c 'LINT ./x.ts' <<<"$out")" 2
reset_proj

# --- F173: the edit hook's whole-project tsc row shows only the edited file's errors ----------------------------------
# A stand-in tsc in bin/ prints $TSC_OUT and exits $TSC_EXIT; rows run it from web/, so diagnostics of shared/ read
# ../shared/…, as the real shared/ row does from web/frontend.
P="$TMP/focus"; git init -q "$P"; cd "$P" || exit 1
mkdir -p .project/facts bin web/app/'(console)' shared
printf '# prefix\tworkdir\tcommand\nweb/\tweb\t../bin/tsc --noEmit\nshared/\tweb\t../bin/tsc --noEmit\n' >.project/facts/checks.tsv
printf '#!/usr/bin/env bash\nprintf "%%s" "$TSC_OUT"\nexit "${TSC_EXIT:-0}"\n' >bin/tsc; chmod +x bin/tsc
printf 'x\n' >web/app/a.ts; printf 'x\n' >'web/app/(console)/page.tsx'; printf 'x\n' >shared/s.ts
focus_on() { printf '{"tool_input":{"file_path":"%s/%s"}}' "$P" "$1" | CLAUDE_PROJECT_DIR=$P bash "$HOOK" 2>&1; }
MIXED="app/a.ts(1,1): error TS2322: bad a.
  continued a.
app/(console)/page.tsx(2,2): error TS2304: bad page.
  continued page.
app/b.ts(3,3): error TS2304: bad b.
../shared/s.ts(4,4): error TS1005: bad shared.
"

t "F173 AC4 a clean typecheck is silent, and one line beside a check that fails"
out=$(TSC_EXIT=0 TSC_OUT= focus_on web/app/a.ts); eq "$?" 0; eq "$out" ""
cp .project/facts/checks.tsv "$TMP/focus.tsv"; printf 'web/\tweb\tfalse\n' >>.project/facts/checks.tsv
out=$(TSC_EXIT=0 TSC_OUT= focus_on web/app/a.ts); eq "$?" 2
eq "$out" "[hook] ../bin/tsc --noEmit (web): no errors"$'\n'"[hook] false (web)"
t "a check whose tool is not installed is left out of the edit hook, as in a worktree"
printf 'web/\tweb\tnpx no-such-linter {file}\n' >.project/facts/checks.tsv
out=$(focus_on web/app/a.ts); eq "$?" 0; eq "$out" ""
cp "$TMP/focus.tsv" .project/facts/checks.tsv
t "F173 AC3 the edited file's errors in full, the others counted"
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on web/app/a.ts)
has "$out" "[check] app/a.ts(1,1): error TS2322: bad a."; has "$out" "[check]   continued a."
has "$out" "[check] 3 errors in 3 other files (run the layer typecheck to see them)"
hasnt "$out" "bad page"; hasnt "$out" "continued page"; hasnt "$out" "bad shared"
t "F173 AC3 a path holding a parenthesis (a Next.js route group) is matched"
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on 'web/app/(console)/page.tsx')
has "$out" "[check] app/(console)/page.tsx(2,2): error TS2304: bad page."; has "$out" "[check]   continued page."
has "$out" "[check] 3 errors in 3 other files"; hasnt "$out" "bad a."
t "F173 AC3 errors only in route-group files are counted, not dumped"
out=$(TSC_EXIT=2 TSC_OUT="app/(console)/page.tsx(2,2): error TS2304: bad page.
" focus_on web/app/a.ts)
eq "$out" "[hook] ../bin/tsc --noEmit (web)"$'\n'"[check] 1 errors in 1 other files (run the layer typecheck to see them)"
t "F173 AC6 a diagnostic path is resolved from the row's working directory"
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on shared/s.ts)
has "$out" "[check] ../shared/s.ts(4,4): error TS1005: bad shared."; has "$out" "[check] 3 errors in 3 other files"
t "F173 AC6 a path climbing above the repository never matches a file inside it"
out=$(TSC_EXIT=2 TSC_OUT="../../../shared/s.ts(1,1): error TS1005: outside.
" focus_on shared/s.ts)
hasnt "$out" "outside."; has "$out" "[check] 1 errors in 1 other files"
t "F173 a row asking for pretty output keeps its full output"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\t../bin/tsc --noEmit --pretty true\n' >.project/facts/checks.tsv
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on web/app/a.ts)
has "$out" "bad page"; has "$out" "bad shared"; hasnt "$out" "other files"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\t../bin/tsc --noEmit\nshared/\tweb\t../bin/tsc --noEmit\n' >.project/facts/checks.tsv
t "F173 an indented line quoting a location stays part of the diagnostic above it"
out=$(TSC_EXIT=2 TSC_OUT="app/a.ts(1,1): error TS2322: bad a.
  Type '\"x.ts(1,2): error TS1: quoted\"' is not assignable.
" focus_on web/app/a.ts)
has "$out" "quoted"; hasnt "$out" "other files"
t "F173 a symlinked row directory is resolved before matching"
ln -s web webl
printf '# prefix\tworkdir\tcommand\nweb/\twebl\t../bin/tsc --noEmit\n' >.project/facts/checks.tsv
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on web/app/a.ts)
has "$out" "[check] app/a.ts(1,1): error TS2322: bad a."; has "$out" "[check] 3 errors in 3 other files"
rm webl
t "F173 a row directory outside the repository maps diagnostics back to the edited file"
mkdir -p "$TMP/ext"; ln -s "$TMP/ext" webx
printf '# prefix\tworkdir\tcommand\nweb/\twebx\t%s/bin/tsc --noEmit\n' "$P" >.project/facts/checks.tsv
out=$(TSC_EXIT=2 TSC_OUT="../focus/web/app/a.ts(1,1): error TS2322: external a.
" focus_on web/app/a.ts)
has "$out" "external a."; hasnt "$out" "other files"
rm webx
t "F173 a compound row with no spaces around the separator keeps its full output"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\techo FIRST;../bin/tsc --noEmit\n' >.project/facts/checks.tsv
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on web/app/a.ts)
has "$out" "[check] FIRST"; has "$out" "bad page"; hasnt "$out" "other files"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\t../bin/tsc --noEmit\nshared/\tweb\t../bin/tsc --noEmit\n' >.project/facts/checks.tsv
t "F173 pretty output larger than a pipe buffer is still shown whole"
out=$(TSC_EXIT=2 TSC_OUT="app/a.ts:1:1 - error TS2322: big first.
$(printf 'padding line %s with some text to fill the pipe buffer\n' $(seq 1 1500))" focus_on web/app/a.ts)
has "$out" "big first."; hasnt "$out" "last lines"
t "F173 a compound row keeps its full output"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\techo LINT-RAN && ../bin/tsc --noEmit\n' >.project/facts/checks.tsv
out=$(TSC_EXIT=2 TSC_OUT=$MIXED focus_on web/app/a.ts)
has "$out" "[check] LINT-RAN"; has "$out" "bad page"; hasnt "$out" "other files"
printf '# prefix\tworkdir\tcommand\nweb/\tweb\t../bin/tsc --noEmit\nshared/\tweb\t../bin/tsc --noEmit\n' >.project/facts/checks.tsv
t "F173 pretty output from a tsconfig is shown whole, not cut to its last lines"
out=$(TSC_EXIT=2 TSC_OUT="app/a.ts:1:1 - error TS2322: first pretty.
$(printf 'line %s\n' $(seq 1 25))" focus_on web/app/a.ts)
has "$out" "[check] app/a.ts:1:1 - error TS2322: first pretty."; has "$out" "[check] line 25"
hasnt "$out" "last lines"
t "F173 coloured pretty output is shown whole"
out=$(TSC_EXIT=2 TSC_OUT="app/a.ts:1:1 - "$'\033[91m'"error"$'\033[0m'" "$'\033[90m'"TS2322:"$'\033[0m'" coloured.
$(printf 'line %s\n' $(seq 1 25))" focus_on web/app/a.ts)
has "$out" "coloured."; has "$out" "[check] line 25"; hasnt "$out" "last lines"
t "F173 project-level errors with no file are shown whole"
out=$(TSC_EXIT=2 TSC_OUT="error TS2688: Cannot find type definition file for 'first'.
$(printf 'error TS2688: Cannot find type definition file for %s.\n' $(seq 1 25))" focus_on web/app/a.ts)
has "$out" "'first'"; has "$out" "for 25."; hasnt "$out" "last lines"
t "F173 AC5 a silent failure is never reported as clean"
out=$(TSC_EXIT=1 TSC_OUT= focus_on web/app/a.ts)
has "$out" "[check] exit 1, no parseable errors; last lines:"; has "$out" "[check] no output"
t "F173 AC5 a failure with no diagnostic shows its last 20 lines"
out=$(TSC_EXIT=127 TSC_OUT="$(printf 'line %s\n' $(seq 1 25))" focus_on web/app/a.ts)
has "$out" "[check] exit 127, no parseable errors; last lines:"; has "$out" "[check] line 25"; has "$out" "[check] line 6"
hasnt "$out" "[check] line 5"
t "F173 check-files.sh keeps the full typecheck output"
printf 'y\n' >web/app/a.ts; git add -A; git diff --cached >"$F/focus.patch"
out=$(TSC_EXIT=2 TSC_OUT=$MIXED CLAUDE_PROJECT_DIR=$P bash "$CHECK" --patch "$F/focus.patch" 2>&1); eq "$?" 3
has "$out" "bad page"; has "$out" "bad shared"; hasnt "$out" "other files"
has "$out" "[checks] FAILED (exit 2): ../bin/tsc --noEmit (web)"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
