#!/usr/bin/env bash
# Keeps the skills of one project in .project/skills/<name>/, each with a link in .claude/skills/, where Claude Code
# finds it. Used by the `project-skills` skill. It never downloads and never runs a file of a skill.
#   project-skills.sh check <folder>                      what a skill folder holds and what a person must look at
#   project-skills.sh install [--replace] <folder> <name> check it, copy it to .project/skills/<name> and link it
#   project-skills.sh remove <name>                       delete that folder and its link
#   project-skills.sh list                                the project's skills, and what is wrong with their links
#   project-skills.sh --help
# `check` prints `file` lines, then `look` lines (place and reason, never the text itself, which is not trusted) and
# `refused` lines. Finding nothing does not prove that a skill is safe: read every file.
# Exit codes: 0 done   1 refused, or `list` found a problem   2 wrong arguments
# Stays within bash 3.2 (a stock macOS shell).
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MAX_FILES=200 MAX_KB=2048
MAX_TOKENS=1500   # of SKILL.md, read whole each time the skill is used; a token is about 4 bytes

usage() { sed -n '2,/^set -uo/{/^set -uo/d;s/^# \{0,1\}//;p;}' "${BASH_SOURCE[0]}"; }
refuse() { echo "project-skills: refused: $1" >&2; exit 1; }
wrong_usage() { echo "project-skills: $1 (see --help)" >&2; exit 2; }
valid_name() { [[ "$1" =~ ^[a-z0-9][a-z0-9-]{0,63}$ ]]; }

# Prints the frontmatter of a SKILL.md, or nothing when it has none.
frontmatter() { awk 'NR == 1 && !/^---[ \t\r]*$/ { exit } NR > 1 && /^---[ \t\r]*$/ { exit } NR > 1' "$1"; }

# Prints the description in the frontmatter of a SKILL.md, on one line.
description() {
  frontmatter "$1" 2>/dev/null | awk '
    /^description:/ { on = 1; sub(/^description:[ \t]*[>|]?-?[ \t]*/, ""); text = $0; next }
    on && /^[ \t\r]*$/ { next }
    on && /^[ \t]/ { sub(/^[ \t]+/, ""); text = text (text == "" ? "" : " ") $0; next }
    { on = 0 }
    END { print text }'
}

# Prints a `look` line for the first five lines of file $1 that match the extended regex $2, with the reason $3, and one
# that counts the others.
look_for() {
  LC_ALL=C grep -naiE -e "$2" "$DIR/$1" 2>/dev/null | cut -d: -f1 | NAME="$1" WHY="$3" awk '
    NR <= 5 { print "look\t" ENVIRON["NAME"] ":" $0 "\t" ENVIRON["WHY"] }
    END { if (NR > 5) print "look\t" ENVIRON["NAME"] "\t" ENVIRON["WHY"] ", on " NR - 5 " more lines" }'
}

# Prints the `look` lines of the text file $1.
look_at() {
  local f="$1" zero
  zero="$(printf '\342\200[\213\214\216\217]|\342\201[\240-\244]|\357\273\277|\302\255')"
  look_for "$f" "$zero" "a zero-width or invisible character"
  look_for "$f" '<!--' "an HTML comment, which a rendered page does not show"
  look_for "$f" '(^|[^a-z])(curl|wget|nc|ssh|scp|invoke-webrequest)([^a-z]|$)|https?://[^ )]*\.(sh|py|js|zip|tgz|tar)' "sends or downloads something"
  look_for "$f" '(^|[^a-z])(eval|exec)[^a-z]|base64|sudo |rm -[a-z]*[rf]|chmod |npx |pip3? install|npm (i|install)' "runs, installs or deletes something"
  look_for "$f" '\.ssh|\.aws|\.netrc|\.env([^a-z]|$)|credential|api[_-]?key|secret|password|token|keychain' "touches or names secrets"
  look_for "$f" '--no-verify|dangerously|bypass|disable.{0,20}(hook|guard|check|test)|skip.{0,20}(review|hook|check|test)' "switches a check off"
  look_for "$f" '(ignore|disregard|forget).{0,30}(instruction|previous|rule)|(do not|don.t|never) (tell|mention|inform|ask).{0,20}user|without (asking|telling)' "speaks against the user or other rules"
  [[ "$f" != *.md ]] || look_for "$f" '(^|[[:space:]])!`|^```!' "a command that runs when the skill is loaded"
}

# Prints the report of the folder $1. Fails when it holds something that is refused.
check() {
  local f kb count bad=0 hidden
  [[ -d "$1" ]] || refuse "no such folder: $1"
  DIR="$(cd "$1" && pwd -P)"
  no() { printf 'refused\t%s\n' "$1"; bad=1; }
  [[ -f "$DIR/SKILL.md" ]] || { no "no SKILL.md in it"; return 1; }
  [[ -z "$(find "$DIR" -name .git)" ]] || { no "it holds a .git folder: copy only the skill's own folder"; return 1; }
  count="$(find "$DIR" -type f | wc -l | tr -d ' ')"; kb="$(du -sk "$DIR" | awk '{ print $1 }')"
  [[ $count -le $MAX_FILES && $kb -le $MAX_KB ]] || { no "$count files, $kb KB: more than $MAX_FILES files or $MAX_KB KB"; return 1; }
  hidden="$(printf '\363\240[\200\201\204-\207]|\342\200[\252-\256]|\342\201[\246-\251]')"   # tags, variation selectors, direction
  if [[ -n "$(find "$DIR" -name $'*\n*')" ]] || (cd "$DIR" && find .) | LC_ALL=C grep -aE -e "[[:cntrl:]]|$hidden" >/dev/null; then
    no "a file name with a control or invisible character"; return 1
  fi
  while IFS= read -r f; do
    [[ -r "$f" ]] || { no "${f#"$DIR"/} cannot be read"; return 1; }
  done < <(find "$DIR" -type f)
  while IFS= read -r f; do
    f="${f#"$DIR"/}"
    printf 'file\t%s\t%s bytes%s\n' "$f" "$(wc -c <"$DIR/$f" | tr -d ' ')" "$([[ ! -x "$DIR/$f" ]] || echo ', executable')"
  done < <(find "$DIR" -type f | LC_ALL=C sort)
  while IFS= read -r f; do
    f="${f#"$DIR"/}"
    if [[ "$(LC_ALL=C tr -d '\000' <"$DIR/$f" | wc -c)" -ne "$(wc -c <"$DIR/$f")" ]]; then
      printf 'look\t%s\t%s\n' "$f" "a binary file: nobody can read it"
      continue
    fi
    if LC_ALL=C grep -qaE -e "$hidden" "$DIR/$f"; then no "$f has invisible characters that can hide text"; fi
    look_at "$f"
  done < <(find "$DIR" -type f | LC_ALL=C sort)
  count="$(($(wc -c <"$DIR/SKILL.md") / 4))"
  [[ $count -le $MAX_TOKENS ]] || printf 'look\tSKILL.md\tabout %s tokens, more than %s: details needed only sometimes belong in reference/\n' "$count" "$MAX_TOKENS"
  for f in hooks allowed-tools; do
    if frontmatter "$DIR/SKILL.md" | grep -E "^[\"']?$f[\"']?[[:space:]]*:" >/dev/null; then
      printf 'look\tSKILL.md\tits frontmatter sets %s: it runs commands or gives itself permissions\n' "$f"
    fi
  done
  [[ -n "$(description "$DIR/SKILL.md" | tr -d "\"' \t\r")" ]] || no "SKILL.md has no description in its frontmatter: it would never be used"
  [[ -z "$(find "$DIR" ! -type f ! -type d)" ]] || no "it holds a link or a special file"
  return "$bad"
}

# Sets TOP, STORE and LINKS for the repository of the current folder.
find_top() {
  TOP="$(git rev-parse --show-toplevel 2>/dev/null)" || refuse "not inside a git repository"
  STORE="$TOP/.project/skills"; LINKS="$TOP/.claude/skills"
  [[ -d "$TOP/.project" ]] || refuse "no .project folder here: run /yads:project-init first"
  [[ ! -L "$TOP/.project" && ! -L "$STORE" && ! -L "$TOP/.claude" && ! -L "$LINKS" ]] \
    || refuse "one of .project, .claude and their skills folders is a link"
}

# Succeeds when .claude/skills/$1 is the link this script makes.
is_ours() { [[ -L "$LINKS/$1" && "$(readlink "$LINKS/$1")" == "../../.project/skills/$1" ]]; }

install_skill() {
  local replace="" report from name new own
  if [[ "${1:-}" == --replace ]]; then replace=1; shift; fi
  [[ $# -eq 2 ]] || wrong_usage "install needs <folder> <name>"
  from="$1" name="$2"
  valid_name "$name" || wrong_usage "'$name': a name is lower-case letters, digits and -"
  find_top
  # In a copied setup the setup's own skills and these links share one folder.
  [[ ! -d "$HERE/../skills/$name" || -L "$HERE/../skills/$name" ]] || refuse "$name is a skill of the setup: choose another name"
  if [[ -e "$LINKS/$name" || -L "$LINKS/$name" ]] && ! is_ours "$name"; then
    refuse ".claude/skills/$name is already there and is not one of these"
  fi
  if [[ -e "$STORE/$name" && -z "$replace" ]]; then refuse ".project/skills/$name is already there: --replace replaces it"; fi
  report="$(check "$from")" || { printf '%s\n' "$report" | grep '^refused' >&2; refuse "$from cannot be installed"; }
  mkdir -p "$STORE" "$LINKS" || refuse "cannot make the folders"
  new="$(mktemp -d "$STORE/.new-XXXXXX")" || refuse "cannot make a temporary folder"
  cp -R "$(cd "$from" && pwd -P)" "$new/$name" || refuse "cannot copy it: see $new"
  if [[ -d "$STORE/$name" ]]; then rm -r "${STORE:?}/${name:?}" || refuse "cannot remove the old version"; fi
  mv "$new/$name" "$STORE/$name" && rmdir "$new" || refuse "cannot put it in place: see $new"
  is_ours "$name" || ln -s "../../.project/skills/$name" "$LINKS/$name" || refuse "cannot make the link in .claude/skills"
  echo "installed .project/skills/$name, linked from .claude/skills/$name"
  own="$(frontmatter "$STORE/$name/SKILL.md" | sed -n "s/^name:[[:space:]]*//p" | tr -d "\"' \t\r")"
  [[ -z "$own" || "$own" == "$name" ]] || echo "note: its frontmatter has another name: write 'name: $name' there"
  if git -C "$TOP" check-ignore -q ".claude/skills/$name"; then
    echo "note: git ignores .claude/skills/$name, so other clones and worktrees do not get the link"
  fi
}

remove_skill() {
  local name="${1:-}"
  [[ $# -eq 1 ]] && valid_name "$name" || wrong_usage "remove needs <name>"
  find_top
  [[ -d "$STORE/$name" ]] || is_ours "$name" || refuse "no project skill $name"
  if is_ours "$name"; then rm "${LINKS:?}/${name:?}"; fi
  if [[ -d "$STORE/$name" ]]; then rm -r "${STORE:?}/${name:?}"; fi
  echo "removed $name"
}

list() {
  local entry name bad=0 found=""
  find_top
  for entry in "$STORE"/*/; do
    [[ -d "$entry" ]] || continue
    name="$(basename "$entry")"; found=1
    printf '%s\t%s\n' "$name" "$(description "$entry/SKILL.md")"
    [[ -f "$entry/SKILL.md" ]] || { echo "problem: $name has no SKILL.md"; bad=1; }
    is_ours "$name" || { echo "problem: $name has no link in .claude/skills, so Claude Code does not list it"; bad=1; }
    sed '/^## Declined/,$d' "$STORE/README.md" 2>/dev/null | grep -F "| $name |" >/dev/null || { echo "problem: $name has no row in .project/skills/README.md"; bad=1; }
  done
  for entry in "$LINKS"/*; do
    name="$(basename "$entry")"
    if [[ ! -e "$entry" ]] && is_ours "$name"; then echo "problem: .claude/skills/$name links to a skill that is gone"; bad=1; fi
  done
  [[ -n "$found" ]] || echo "No project skills."
  return "$bad"
}

case "${1:-}" in
  check) [[ $# -eq 2 ]] || wrong_usage "check needs <folder>"; check "$2" ;;
  install) shift; install_skill "$@" ;;
  remove) shift; remove_skill "$@" ;;
  list) [[ $# -eq 1 ]] || wrong_usage "list takes no argument"; list ;;
  -h|--help) usage ;;
  *) wrong_usage "check, install, remove or list" ;;
esac
