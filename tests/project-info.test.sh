#!/usr/bin/env bash
# Shell tests for the capabilities of plugins/yads/scripts/project-info.sh, and for the wording every skill and agent must
# carry about them. Each case builds a throw-away repository with made-up facts. No network, no Docker.
#   bash tests/project-info.test.sh
set -uo pipefail

HERE=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
PLUGIN=$(cd "$HERE/../plugins/yads" && pwd)
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT
PASS=0; FAIL=0; CURRENT=

export HOME="$TMP/home" GIT_CONFIG_NOSYSTEM=1
mkdir -p "$HOME"
git config --global init.defaultBranch main
git config --global user.name Maintainer; git config --global user.email maintainer@plugins.test
unset CLAUDE_PROJECT_DIR

t() { CURRENT=$1; }
pass() { PASS=$((PASS + 1)); }
fail() { FAIL=$((FAIL + 1)); printf 'FAIL  %s: %s\n' "$CURRENT" "$*"; }
eq()   { [ "$1" = "$2" ] && pass || fail "expected '$2' got '$1' ${3:-}"; }
has()  { grep -qF -- "$2" <<<"$1" && pass || fail "output lacks '$2'"; }
hasnt(){ grep -qF -- "$2" <<<"$1" && fail "output contains '$2'" || pass; }

# A repository with this setup's script, one made-up skill naming the references under test, and a small set of facts.
fresh() {
  local d; d=$(mktemp -d "$TMP/repo.XXXX")
  git -C "$d" init -q
  mkdir -p "$d/.claude/scripts" "$d/.claude/skills/reader" "$d/.project/facts" "$d/.project/memory" "$d/.project/features"
  cp "$PLUGIN/scripts/project-info.sh" "$d/.claude/scripts/"
  cat >"$d/.claude/skills/reader/SKILL.md" <<'EOF'
get tooling.e2e-dir, get tooling.e2e-ci-gate, get tooling.e2e-local-command, get tooling.ci-workflow
get integrations.docs-registry, get integrations.docs-dir, get git-flow.protected-branch
get "tooling#End-to-end stack,Containers"
get "release#API contract check", `get release`
get "layers#Tests"
`get docs-map`
EOF
  printf 'protected-branch: main\nintegration-branch: devel\nci-gate-check: Gate\n' >"$d/.project/facts/git-flow.md"
  printf 'docs-tool: Notion\ndesign-tool: Claude artifacts\ndesign-system-url: https://example.invalid/d\ndocs-registry: pages.md\n' >"$d/.project/facts/integrations.md"
  printf '# Tooling\n\ne2e-dir: e2e\nci-workflow: ci.yml\n\n## Tools\n\n### GitHub Actions\n\nworkflows\n\n### Containers\n\ncompose\n\n### End-to-end stack\n\nstack\n\n## Shared tool rules\n\nkeep\n' >"$d/.project/facts/tooling.md"
  printf '# Release\n\nversion-file: VERSION\n\n## Rollback\n\nundo\n\n## API contract check\n\nshapes\n' >"$d/.project/facts/release.md"
  printf '# Layers\n\n## Layers and commands\n\nx\n\n### Tests — shared\n\ny\n' >"$d/.project/facts/layers.md"
  printf '# Docs map\n\nmap\n' >"$d/.project/facts/docs-map.md"
  printf '%s' "$d"
}
pi() { (cd "$R" && .claude/scripts/project-info.sh "$@" 2>&1); }
rc() { (cd "$R" && .claude/scripts/project-info.sh "$@" >/dev/null 2>&1); echo $?; }
caps() { printf '%s\n' "$@" >"$R/.project/facts/capabilities.md"; }
all_caps() { caps "branching: ${1:-two-branch}" 'docs: hosted' 'design: artifacts' 'ci: github-actions' 'unit-tests: on' 'integration-tests: on' 'e2e: ci' 'e2e-local-runs: build' 'containers: on' 'env: manifest' 'seed: on' 'release: on'; }

R=$(fresh)

t "AC1 read a value, ignoring an annotation and CRLF"
caps 'ci: none (no runners)' 'docs: markdown' 'seed: off'$'\r'
eq "$(pi capability ci)" none; eq "$(rc capability ci)" 0
eq "$(pi capability docs)" markdown; eq "$(pi capability seed)" off

t "AC1 an unknown key or a value outside the table fails naming the choices"
out=$(pi capability nope); eq "$(rc capability nope)" 1; has "$out" "branching, docs, design"
caps 'e2e: maybe'
out=$(pi capability e2e); eq "$(rc capability e2e)" 1; has "$out" "ci, local, off"

t "AC1 no key prints every capability"
rm "$R/.project/facts/capabilities.md"
out=$(pi capability); eq "$(wc -l <<<"$out" | tr -d ' ')" 12; has "$out" "e2e-local-runs: build"

t "AC2 no file: the value follows the facts, else the table's default"
eq "$(pi capability docs)" hosted; eq "$(pi capability design)" artifacts; eq "$(pi capability ci)" github-actions
eq "$(pi capability branching)" two-branch; eq "$(pi capability e2e)" ci; eq "$(pi capability release)" on
N=$(mktemp -d "$TMP/empty.XXXX"); git -C "$N" init -q; mkdir -p "$N/.claude/scripts"; cp "$PLUGIN/scripts/project-info.sh" "$N/.claude/scripts/"
eq "$(cd "$N" && .claude/scripts/project-info.sh capability docs)" hosted "(no facts at all)"
eq "$(cd "$N" && .claude/scripts/project-info.sh capability branching)" two-branch "(no facts at all)"

t "AC2 old facts choose the value when the file lacks it"
R=$(fresh)
printf 'protected-branch: main\nintegration-branch: main\nci-gate-check: none (no runners)\n' >"$R/.project/facts/git-flow.md"
printf 'docs-tool: repository Markdown under docs/\ndesign-tool: none\n' >"$R/.project/facts/integrations.md"
eq "$(pi capability branching)" trunk; eq "$(pi capability ci)" none; eq "$(pi capability e2e)" off
eq "$(pi capability docs)" markdown; eq "$(pi capability design)" none
printf 'docs-tool: none\n' >"$R/.project/facts/integrations.md"; eq "$(pi capability docs)" none
caps 'ci: github-actions'; eq "$(pi capability e2e)" ci "(the effective ci decides)"

t "AC3 a disabled file, key and section read as disabled, whatever the file holds"
R=$(fresh); caps 'docs: none' 'e2e: off' 'ci: none' 'containers: off'
eq "$(pi get docs-map)" "disabled (docs: none)"; eq "$(rc get docs-map)" 0
eq "$(pi get tooling.e2e-dir)" "disabled (e2e: off)"
eq "$(pi get tooling.e2e-absent)" "disabled (e2e: off)" "(a key the file does not hold)"
eq "$(pi get git-flow.ci-gate-check)" "disabled (ci: none)"
eq "$(pi get 'tooling#GitHub Actions')" "disabled (ci: none)"
rm "$R/.project/facts/docs-map.md"; eq "$(pi get docs-map)" "disabled (docs: none)" "(no file)"

t "AC3 in a comma list each word resolves on its own; an enabled section loses its disabled subsections"
out=$(pi get 'tooling#Containers,Shared tool rules')
has "$out" "disabled (containers: off)"; has "$out" "keep"; hasnt "$out" "compose"
out=$(pi get 'tooling#Tools'); hasnt "$out" "workflows"; hasnt "$out" "compose"; hasnt "$out" "stack"

t "AC3 a whole file leaves out its disabled keys and sections"
out=$(pi get tooling); hasnt "$out" "e2e-dir"; hasnt "$out" "ci-workflow"; hasnt "$out" "workflows"; has "$out" "keep"

t "AC3 a missing fact that no capability covers still fails"
eq "$(rc get tooling.nothing)" 1; eq "$(rc get 'tooling#Nothing')" 1; eq "$(rc get nofile)" 1

t "AC3 release off keeps its API contract section"
caps 'release: off'
eq "$(pi get release.version-file)" "disabled (release: off)"
out=$(pi get 'release#API contract check'); has "$out" "shapes"; hasnt "$out" disabled
out=$(pi get release); has "$out" "disabled (release: off)"; has "$out" "shapes"; hasnt "$out" "undo"

t "AC3 layers#Tests goes only when no test level is left"
caps 'unit-tests: off' 'integration-tests: off' 'e2e: ci'
has "$(pi get 'layers#Tests')" "y"
caps 'unit-tests: off' 'integration-tests: off' 'e2e: off'
has "$(pi get 'layers#Tests')" "disabled"; has "$(pi get 'layers#Layers and commands')" "x"

t "AC34 the wording of the fallback for an older script is in the contract"
has "$(cat "$PLUGIN/contract/layer-skill-contract.md")" "Older facts script"

t "AC4 requirements follow the choice"
R=$(fresh); all_caps
grep -v '^e2e-dir' "$R/.project/facts/tooling.md" >"$TMP/t"; cp "$TMP/t" "$R/.project/facts/tooling.md"
out=$(pi requirements); has "$out" "tooling.e2e-dir"; has "$out" "tooling.e2e-ci-gate"; hasnt "$out" "e2e-local-command"
caps 'e2e: off'
out=$(pi requirements); hasnt "$out" "e2e-dir"; hasnt "$out" "e2e-ci-gate"; hasnt "$out" "End-to-end"
out=$(pi requirements --all); has "$out" "off      tooling.e2e-dir"; has "$out" "(e2e: off)"
caps 'e2e: local'
out=$(pi requirements); has "$out" "e2e-local-command"; has "$out" "e2e-dir"; hasnt "$out" "e2e-ci-gate"
caps 'docs: markdown'
out=$(pi requirements); has "$out" "integrations.docs-dir"; hasnt "$out" "docs-registry"

t "the contract is read from the plugin, not from a copy in the project"
K=$(fresh); PLUG="$TMP/plug in"; mkdir -p "$PLUG/contract"; printf '# C\n\n## Logging\n\nnew rule\n' >"$PLUG/contract/layer-skill-contract.md"
ki() { (cd "$K" && .claude/scripts/project-info.sh "$@" 2>&1); }
out=$(ki get "layer-skill-contract#Logging"); has "$out" "comes with the yads plugin"
printf '# C\n\n## Logging\n\nold rule\n' >"$K/.project/facts/layer-skill-contract.md"
out=$(ki get "layer-skill-contract#Logging"); has "$out" "old rule"
export YADS_PLUGIN_ROOT="$PLUG"
out=$(ki get "layer-skill-contract#Logging"); has "$out" "new rule"; hasnt "$out" "old rule"
has "$(ki get layer-skill-contract)" "new rule"; has "$(ki sections layer-skill-contract)" "Logging"
has "$(ki requirements)" "layer-skill-contract.md is not used any more"
X="$K/.project/facts/project-contract.md"
printf '# Ours\n\n## Logging\n\nour rule\n\n## Loging typo\n\nlost\n' >"$X"
out=$(ki get "layer-skill-contract#Logging"); has "$out" "new rule"; has "$out" "our rule"; has "$out" "Rules of this project"; hasnt "$out" "lost"
eq "$(grep -nE 'new rule|our rule' <<<"$out" | cut -d: -f2 | tr '\n' ' ')" "new rule our rule "
has "$(ki get layer-skill-contract)" "our rule"; has "$(ki requirements)" "'Loging typo' is not a section of the contract"
hasnt "$(ki get "layers#Tests")" "Rules of this project"
printf '# Ours\n\n## Worktrees\n\nother\n' >"$X"; hasnt "$(ki get "layer-skill-contract#Logging")" "Rules of this project"
rm "$X"; hasnt "$(ki get "layer-skill-contract#Logging")" "Rules of this project"
rm "$K/.project/facts/layer-skill-contract.md"; hasnt "$(ki requirements)" "not used any more"
has "$(ki get "layers#Tests")" "Tests"
unset YADS_PLUGIN_ROOT
mkdir -p "$K/.claude/contract"; printf '# C\n\n## Logging\n\ncopied setup\n' >"$K/.claude/contract/layer-skill-contract.md"
has "$(ki get "layer-skill-contract#Logging")" "copied setup"

t "each agent file names the model of the routing table, which only call-inspector reads"
for f in "$PLUGIN"/agents/*.md; do
  name=$(basename "$f" .md)
  row=$(awk -F'|' -v n="$name" '{ gsub(/ /, "", $2); gsub(/ /, "", $3) } $2 == n { print $3 }' "$PLUGIN/skills/project-init/templates/facts/model-routing.md")
  own=$(sed -n '2,/^---$/s/^model: *//p' "$f")
  eq "${own:-default}" "${row:-no row}" "($name)"
done

t "the session-start hook gives the plugin's path and names outdated copies"
start() { CLAUDE_PLUGIN_ROOT="$PLUGIN" CLAUDE_PROJECT_DIR="$K" CLAUDE_ENV_FILE="$TMP/env" bash "$PLUGIN/hooks/session-start.sh"; }
eq "$(start)" ""; eq "$(. "$TMP/env"; printf '%s' "$YADS_PLUGIN_ROOT")" "$PLUGIN"
echo '# old' >>"$K/.claude/scripts/project-info.sh"; has "$(start)" ".claude/scripts/project-info.sh"
mv "$K/.project" "$K/.project-off"; eq "$(start)" ""

t "AC4 the --setup-root form behaves the same"
S=$(mktemp -d "$TMP/setup.XXXX"); cp -R "$R/.claude/skills" "$S/"; rm -rf "$R/.claude/skills"
caps 'e2e: off'
out=$(pi requirements --all --setup-root "$S"); has "$out" "off      tooling.e2e-dir"
caps 'e2e: ci'
out=$(pi requirements --setup-root "$S"); has "$out" "tooling.e2e-ci-gate"; hasnt "$out" "e2e-local-command"

t "AC5 invalid values and combinations print invalid and exit 1"
R=$(fresh); all_caps
caps 'e2e: maybe'; out=$(pi requirements); has "$out" "invalid  e2e"; eq "$(rc requirements)" 1
caps 'e2e: ci' 'ci: none'; has "$(pi requirements)" "invalid  e2e: ci"
caps 'branching: trunk'; has "$(pi requirements)" "invalid  branching: trunk"
printf 'protected-branch: main\nintegration-branch: main\n' >"$R/.project/facts/git-flow.md"
caps 'branching: two-branch'; has "$(pi requirements)" "invalid  branching: two-branch"

t "AC5 an annotated branch name is still the same branch"
R=$(fresh); printf 'protected-branch: main\nintegration-branch: main (trunk)\n' >"$R/.project/facts/git-flow.md"
caps 'branching: trunk'; hasnt "$(pi requirements)" "invalid"
rm "$R/.project/facts/capabilities.md"; eq "$(pi capability branching)" trunk
printf 'protected-branch: main\nintegration-branch: main(trunk)\n' >"$R/.project/facts/git-flow.md"; eq "$(pi capability branching)" trunk

t "AC5 e2e: ci is invalid when the facts give no CI"
R=$(fresh); printf 'protected-branch: main\nintegration-branch: devel\nci-gate-check: none (no runners)\n' >"$R/.project/facts/git-flow.md"
caps 'e2e: ci'; has "$(pi requirements)" "invalid  e2e: ci"

t "AC3 a comment in a code fence does not end a disabled section"
R=$(fresh); printf '# Tooling\n\n### Containers\n\n```bash\n# comment\necho hi\n```\n\nafter fence\n\n## Shared tool rules\n\nkeep\n' >"$R/.project/facts/tooling.md"
caps 'containers: off'; out=$(pi get tooling); hasnt "$out" "# comment"; hasnt "$out" "after fence"; has "$out" "keep"

t "AC3 a nested fence keeps a later disabled section out, and an enabled one in"
R=$(fresh); printf '# Tooling\n\n## Notes\n\n````md\n```\ninner\n```\n````\n\n### Containers\n\ncompose\n\n## Shared tool rules\n\nkeep\n' >"$R/.project/facts/tooling.md"
caps 'containers: off'; out=$(pi get tooling); hasnt "$out" "compose"; has "$out" "inner"; has "$out" "keep"
printf '# Tooling\n\n### Containers\n\n````md\n```\n# nested\n```\n````\n\ndropped\n\n## Last\n\nkeep\n' >"$R/.project/facts/tooling.md"
out=$(pi get tooling); hasnt "$out" "# nested"; hasnt "$out" "dropped"; has "$out" "keep"

t "AC3 inline code opens no fence, and an indented marker closes one"
R=$(fresh); printf '# Tooling\n\n## Foo\n\n```x``` is inline\n\n## Bar\n\nbar text\n' >"$R/.project/facts/tooling.md"
caps 'seed: on'; out=$(pi get 'tooling#Foo'); has "$out" "is inline"; hasnt "$out" "bar text"
printf '# Tooling\n\n## Foo\n\n```bash\n# comment\n  ```\n\n## Bar\n\nbar text\n' >"$R/.project/facts/tooling.md"
out=$(pi get 'tooling#Foo'); has "$out" "# comment"; hasnt "$out" "bar text"

t "AC3 a section read keeps a fenced comment and still drops a disabled section"
R=$(fresh); printf '# Tooling\n\n## Foo\n\n```bash\n# comment\necho hi\n```\n\nfoo end\n\n## Bar\n\nbar text\n\n### Containers\n\ncompose\n' >"$R/.project/facts/tooling.md"
caps 'containers: off'; out=$(pi get 'tooling#Foo,Bar'); has "$out" "# comment"; has "$out" "foo end"; has "$out" "bar text"; hasnt "$out" "compose"

t "AC5 a rule between two capabilities applies only to written values"
R=$(fresh); caps 'ci: none'
out=$(pi requirements); hasnt "$out" "invalid"; eq "$(pi capability e2e)" off

t "AC5 a doubtful combination warns and does not fail by itself"
R=$(fresh); caps 'e2e: local' 'seed: off' 'containers: off'
out=$(pi requirements); has "$out" "warning  e2e is on with seed: off"; has "$out" "warning  e2e is on with containers: off"; hasnt "$out" "invalid"

t "AC5 no capabilities.md is reported as missing"
R=$(fresh); has "$(pi requirements)" "facts/capabilities.md"

t "AC31 project-init asks for the capabilities first"
has "$(cat "$PLUGIN/skills/project-init/SKILL.md")" "Capabilities come first"

t "AC7 the template lists every key and can be read once filled"
TPL="$PLUGIN/skills/project-init/templates/facts/capabilities.md"
R=$(fresh)
sed -E 's/\{\{(branching)\}\}/two-branch/; s/\{\{(docs)\}\}/none/; s/\{\{(design)\}\}/none/; s/\{\{(ci)\}\}/none/; s/\{\{(unit-tests)\}\}/on/; s/\{\{(integration-tests)\}\}/off/; s/\{\{(e2e)\}\}/off/; s/\{\{(e2e-local-runs)\}\}/build/; s/\{\{(containers)\}\}/on/; s/\{\{(env)\}\}/example/; s/\{\{(seed)\}\}/off/; s/\{\{(release)\}\}/off/' "$TPL" >"$R/.project/facts/capabilities.md"
hasnt "$(cat "$R/.project/facts/capabilities.md")" "{{"
out=$(pi capability); has "$out" "docs: none"; has "$out" "integration-tests: off"; has "$out" "env: example"
hasnt "$(pi requirements)" "invalid"
while read -r key; do has "$(cat "$TPL")" "$key: {{$key}}"; done < <(pi capability | sed 's/:.*//')

# Each row: the capability and the file (a skill or agent) that must read it and stop.
t "AC10 each skill and agent the table stops reads its capability and carries the stop line"
while read -r cap file; do
  body=$(cat "$PLUGIN/$file")
  has "$body" "capability $cap"
  has "$body" "To enable it, set it in .project/facts/capabilities.md and run /yads:project-init."
done <<'EOF'
docs skills/docs/SKILL.md
design skills/design-system/SKILL.md
ci skills/ci-fix/SKILL.md
ci skills/github-actions/SKILL.md
ci agents/ci-triage.md
unit-tests skills/unit-test/SKILL.md
integration-tests skills/integration-test/SKILL.md
integration-tests agents/integration-test-writer.md
e2e skills/e2e/SKILL.md
e2e agents/e2e-test-writer.md
containers skills/docker/SKILL.md
seed skills/seed-data/SKILL.md
release skills/release/SKILL.md
EOF

t "AC10 the skills that adapt instead of stopping read their capability"
while read -r cap file; do has "$(cat "$PLUGIN/$file")" "capability $cap"; done <<'EOF'
design skills/uxui/SKILL.md
design skills/frontend/SKILL.md
env skills/env-config/SKILL.md
integration-tests skills/backend/SKILL.md
seed skills/db/SKILL.md
unit-tests skills/frontend/SKILL.md
e2e agents/test-runner.md
EOF

t "AC11 the orchestrators and the build agents read the capabilities"
for file in skills/implements/SKILL.md skills/feature/SKILL.md skills/pr-manager/SKILL.md skills/debug/SKILL.md agents/fullstack.md agents/tooling.md; do
  has "$(cat "$PLUGIN/$file")" "project-info.sh capability"
done

t "AC15 AC25 CI-only and gate wording appears only under a capability condition"
files=$(cd "$PLUGIN" && find skills agents -name '*.md' | grep -vE '^(skills/(ci-fix|github-actions|call-inspector|project-init/reference|project-init/templates/README)|agents/ci-triage)')
[ "$(wc -l <<<"$files")" -ge 20 ] && pass || fail "found too few skills and agents: the loop below would check nothing"
while IFS= read -r f; do
  while IFS= read -r line; do
    case "$line" in *'e2e: ci'*) pass ;; *) fail "$f: 'only in CI' with no e2e: ci: ${line:0:90}" ;; esac
  done < <(grep -iE 'runs only in CI|e2e only in CI' "$PLUGIN/$f")
  while IFS= read -r line; do
    case "$line" in *'ci: '*) pass ;; *) fail "$f: gh pr checks with no ci condition: ${line:0:90}" ;; esac
  done < <(grep -F 'gh pr checks' "$PLUGIN/$f")
done <<<"$files"

t "AC15 AC17 AC18 AC19 AC33 pr-manager's merge with no CI"
pm=$(cat "$PLUGIN/skills/pr-manager/SKILL.md" "$PLUGIN/skills/pr-manager/reference/no-ci.md")
for phrase in "Merge with no CI" "merge-base --is-ancestor" "Never call \`gh pr checks\`" "never route a failure to \`ci-fix\`" "scope: layer-full" "no automated check exists" "e2e-local-runs: build" "e2e-local-runs: merge"; do has "$pm" "$phrase"; done
has "$(cat "$PLUGIN/skills/pr-manager/reference/merge-queue.md")" "applied to each branch after its rebase"

t "AC20 AC28 release with no CI and on a trunk"
rel=$(cat "$PLUGIN/skills/release/SKILL.md")
has "$rel" "With \`ci: none\`, run the same local full checks"; has "$rel" "a failure is a blocking finding"
has "$rel" "With \`branching: trunk\` there is no promotion PR"; has "$rel" "the whole history when no tag exists"

t "AC27 AC29 trunk delivery and branching"
has "$pm" "With \`branching: trunk\` the integration branch is the trunk"
has "$(cat "$PLUGIN/skills/implements/SKILL.md")" "with \`branching: trunk\` there is no separate one"
has "$(cat "$PLUGIN/skills/debug/SKILL.md")" "the trunk with \`branching: trunk\`"

t "F295 AC18 detect --write starts checks.tsv with the five columns, and project-init offers the commit check"
D=$(mktemp -d "$TMP/repo.XXXX"); git -C "$D" init -q; mkdir -p "$D/.claude/scripts"; cp "$PLUGIN/scripts/project-info.sh" "$D/.claude/scripts/"
(cd "$D" && .claude/scripts/project-info.sh detect --write >/dev/null)
header=$(cat "$D/.project/facts/checks.tsv"); eq "$(awk -F'\t' '{ print NF }' <<<"$header")" 5
has "$header" "{files}"; has "$header" "when (edit, commit, both or -)"; has "$header" "fresh ("
init=$(cat "$PLUGIN/skills/project-init/SKILL.md")
has "$init" "**Commit check**"; has "$init" 'git config core.hooksPath .githooks'; has "$init" 'Never replace a `pre-commit` or a `core.hooksPath`'
has "$(cat "$PLUGIN/skills/project-init/reference/facts-catalog.md")" "A row with \`fresh\` must write its \`when\`"

t "the number of tests follows from the feature, not from its criteria"
C=$(sed -n '/^## Running tests/,/^## /p' "$PLUGIN/contract/layer-skill-contract.md")
has "$C" "**The right tests.**"; has "$C" "One test can prove several criteria"
for f in backend frontend unit-test integration-test e2e implements; do has "$(cat "$PLUGIN/skills/$f/SKILL.md")" "**The right tests**"; done
eq "$(grep -rliE 'criteri(on|a) maps to at least one test|(one test|at least one) per acceptance criterion the|criterion has a test' "$PLUGIN/skills" "$PLUGIN/agents" "$PLUGIN/contract")" ""

t "a review runs once: fixes and documentation get no code-review"
rounds=$(cat "$PLUGIN/skills/pr-manager/reference/review-rounds.md")
has "$rounds" '**Never run `code-review` for it**'
has "$rounds" '**A documentation branch** gets no `code-review`'
has "$(cat "$PLUGIN/skills/pr-manager/SKILL.md")" 'never with a second `code-review`'
has "$(cat "$PLUGIN/contract/layer-skill-contract.md")" 'never with another `code-review`'
has "$(cat "$PLUGIN/skills/implements/SKILL.md")" "Start no review yourself"
has "$(cat "$PLUGIN/skills/implements/reference/run-branch.md")" "Start no reviewer yourself"

printf '\n%d passed, %d failed\n' "$PASS" "$FAIL"
[ "$FAIL" -eq 0 ]
