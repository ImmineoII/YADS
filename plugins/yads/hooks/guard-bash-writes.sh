#!/usr/bin/env bash
# PreToolUse hook (Bash): keeps protected files and the commit check out of reach of a shell command.
# Acts only in a project set up with YADS (one with a .project/facts/ folder); anywhere else every command runs.
# Exit 0 lets the command run; exit 2 blocks it and the stderr message goes back to Claude.
# Refused:
#   - a write (sed -i, perl -i, a redirection, tee, a python or node script) to a protected file: .env, .env.*,
#     .claude/, .github/, .githooks/, .project/facts/, .project/skills/. Those change only through Edit and Write, where their permission
#     prompts and deny rules apply. Reading, running or mentioning one beside a write to another file is fine.
#   - a write whose target cannot be told (a variable, a glob, xargs, a path a script computes), when the command names
#     a protected file or folder anywhere or runs inside one.
#   - a write to a literal path outside the project, /tmp/ and /dev/.
#   - a `git commit` that skips the commit check: --no-verify, -n (also grouped, -nm), another core.hooksPath; and a
#     `git config` that moves core.hooksPath away from .githooks, or a write to .git/config or .git/hooks/.
#   - `git apply`, except the patch path for bulk mechanical edits: standing alone, with only --check, --stat,
#     --numstat, -v, -R, --index or --cached and one absolute patch file under /tmp/, for a patch that touches no protected file.
# Any other write to a project file runs (the commit check covers its result), and so does a command that writes only
# into /tmp/ and /dev/. Quoted text and heredoc bodies are not code.
# A guardrail against habit, not a security boundary: cp, mv, dd, curl -o, other interpreters and unusual spellings
# still write, and with neither jq nor node installed the input cannot be read and everything passes.
set -uo pipefail

HOOKS="$(dirname "${BASH_SOURCE[0]}")"
source "$HOOKS/hook-input.sh"
source "$HOOKS/patch-paths.sh"

GIT_APPLY_OPTIONS=" --check --stat --numstat -v -R --index --cached "

# Prints the command with heredoc bodies dropped and every quoted string flattened: its characters that matter to
# the shell (redirections, separators, spaces) become `_`, so a `>` in a commit message is not a redirection while a
# quoted path such as "/tmp/out" stays readable. Inside double quotes a `$(…)` is followed to its closing `)`,
# because bash nests quotes there ("$(cat <<'EOF' … EOF)"). `[[ … ]]` and `(( … ))` are dropped: their `>` compares.
# An empty quoted argument becomes `_`, so the word after `-m ""` is not taken for its value.
strip_text() {
  awk '
    function flat(c) { return (c ~ /[<>|;&()` \t\n]/) ? "_" : c }
    { text = text $0 "\n" }
    END {
      n = length(text); out = ""; quote = ""; delim = ""; depth = 0
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1)
        if (quote == "\047") { if (c == "\047") quote = ""; else out = out flat(c); continue }
        if (quote == "\"") {
          if (depth > 0) { if (c == "(") depth++; else if (c == ")") depth--; out = out "_"; continue }
          if (c == "\\") { i++; continue }
          if (substr(text, i, 2) == "$(") { depth = 1; i++; out = out "_"; continue }
          if (c == "\"") quote = ""; else out = out flat(c)
          continue
        }
        # Outside quotes an escaped plain character is that character: \.env is .env.
        if (c == "\\") { i++; c = substr(text, i, 1); if (c ~ /[A-Za-z0-9._\/-]/) out = out c; continue }
        if (c == "\047" || c == "\"") {
          if (substr(text, i + 1, 1) == c && (out == "" || out ~ /[ \t\n]$/) && substr(text, i + 2, 1) ~ /^[ \t\n;|&)]?$/) {
            out = out "_"; i++; continue
          }
          quote = c; continue
        }
        if (substr(text, i, 3) == "<<<") { out = out "<<<"; i += 2; continue }
        if (substr(text, i, 2) == "<<" && match(substr(text, i), /^<<-?[ \t]*["\047]?[A-Za-z_][A-Za-z0-9_]*/)) {
          delim = substr(text, i, RLENGTH); sub(/^<<-?[ \t]*["\047]?/, "", delim)
          out = out "<<" delim; i += RLENGTH
          if (substr(text, i, 1) ~ /["\047]/) i++
          i--; continue
        }
        if (c == "\n" && delim != "") {
          # Skip the heredoc body: every line up to the one holding only the delimiter.
          rest = substr(text, i + 1)
          while (rest != "") {
            line = substr(rest, 1, index(rest "\n", "\n") - 1); i += length(line) + 1
            rest = substr(rest, length(line) + 2); sub(/^\t+/, "", line)
            if (line == delim) break
          }
          delim = ""; out = out "\n"; continue
        }
        out = out c
      }
      printf "%s", out
    }
  ' | sed -E 's/\[\[[^]]*\]\]/_/g; s/\(\([^)]*\)\)/_/g'
}

# Prints the text on stdin with the variables of the stripped command ($1) replaced by the literal value it gives them:
# $HOME, $PWD (the folder $2) and every NAME=value set to one value only. A variable set twice, by a loop or `read`, or
# from a substitution stays as written.
expand_variables() {
  STRIPPED="$1" CWD="$2" awk '
    function expand(text,   out, name) {
      out = ""
      while (match(text, /\$([A-Za-z_][A-Za-z0-9_]*|\{[A-Za-z_][A-Za-z0-9_]*\})/)) {
        name = substr(text, RSTART + 1, RLENGTH - 1); gsub(/[{}]/, "", name)
        out = out substr(text, 1, RSTART - 1) ((name in value) ? value[name] : substr(text, RSTART, RLENGTH))
        text = substr(text, RSTART + RLENGTH)
      }
      return out text
    }
    function forget(name) { unknown[name] = 1; delete value[name] }
    BEGIN {
      value["HOME"] = ENVIRON["HOME"]; value["PWD"] = ENVIRON["CWD"]
      n = split(ENVIRON["STRIPPED"], word, /[ \t\n;|&()]+/)
      for (i = 1; i <= n; i++) {
        if (word[i] == "for" || word[i] == "read") {
          for (j = i + 1; j <= n && (word[j] ~ /^-/ || j == i + 1); j++) { }
          forget(word[i + 1]); if (j <= n) forget(word[j])
        }
        if (word[i] ~ /^[A-Za-z_][A-Za-z0-9_]*\+=/) { name = word[i]; sub(/\+=.*/, "", name); forget(name) }
        if (word[i] !~ /^[A-Za-z_][A-Za-z0-9_]*=/) continue
        name = word[i]; sub(/=.*/, "", name)
        text = expand(substr(word[i], length(name) + 2))
        if (name in unknown) continue
        if ((name in value && value[name] != text) || (text ~ /[$`]/ && text !~ /^\/tmp\//)) forget(name)
        else value[name] = text
      }
    }
    { print expand($0) }'
}

# Reads a stripped command on stdin and prints one tab-separated line per thing the guard decides on:
#   write<TAB><kind><TAB><how><TAB><target><TAB><absolute path, when known>
#       kind: scratch (/tmp/, /dev/), project (a project file, or a path that cannot be told) or outside
#   script<TAB><folder>     a python or node command, and the folder it runs in when known
#   skip<TAB><why>          a git commit that skips the commit check
# $1 is the folder the command starts in, $2 the roots of the project, one per line. Commands are read in order, so a
# `cd` counts for what follows it, up to the end of its subshell.
read_commands() {
  CWD="$1" ROOTS="$2" awk '
    function starts(text, prefix) { return substr(text, 1, length(prefix)) == prefix }
    function basename(path) { sub(/^.*\//, "", path); return path }
    function normalise(path,   part, n, i, kept, depth, out) {
      n = split(path, part, "/"); depth = 0; out = ""
      for (i = 1; i <= n; i++) {
        if (part[i] == "" || part[i] == ".") continue
        if (part[i] == "..") { if (depth) depth--; continue }
        kept[++depth] = part[i]
      }
      for (i = 1; i <= depth; i++) out = out "/" kept[i]
      return out == "" ? "/" : out
    }
    # The absolute form of a path, empty when a variable or an unknown folder hides it.
    function absolute(path) {
      if (path ~ /^~(\/|$)/) path = ENVIRON["HOME"] substr(path, 2)
      if (path ~ /^\//) return normalise(path)
      if (path ~ /^[$`]/ || cwd == "") return ""
      return normalise(cwd "/" path)
    }
    function in_project(path,   i) {
      for (i = 1; i <= rootCount; i++) if (path == root[i] || starts(path, root[i] "/")) return 1
      return 0
    }
    function report(how, path,   full, kind) {
      full = absolute(path)
      if (path ~ /^\/(tmp|dev)\//) kind = starts(full, substr(path, 1, 5)) ? "scratch" : "outside"
      else if (full == "" || in_project(full)) kind = "project"
      else kind = (full ~ /^\/(tmp|dev)\//) ? "scratch" : "outside"
      print "write\t" kind "\t" how "\t" path "\t" full
    }
    # sed and perl with an in-place option: every operand but the script is a file it writes.
    function in_place(tool, from,   j, w, letters, code, inplace, script, count, operand) {
      letters = (tool == "perl") ? "[acdlnpsStTuUvwWX0-9]" : "[nErsuz]"
      code = (tool == "perl") ? "[eE]" : "[ef]"
      for (j = from; j <= wordCount; j++) {
        w = word[j]
        if (w == "--") { while (++j <= wordCount) operand[++count] = word[j]; break }
        if (w ~ /^--in-place/ || w ~ ("^-" letters "*i")) inplace = 1
        else if (w ~ /^--(expression|file)$/ || w ~ ("^-" letters "*" code "$")) { script = 1; j++ }
        else if (w ~ /^--(expression|file)=/ || w ~ ("^-" letters "*" code ".")) script = 1
        else if (w !~ /^-./) operand[++count] = w
      }
      if (!inplace) return
      if (count <= !script) print "write\tproject\tin-place edit with " tool "\t<unknown>\t"
      for (j = script ? 1 : 2; j <= count; j++) report("in-place edit with " tool, operand[j])
    }
    # The options of git commit, a value never taken for an option: -m "-n" is a message.
    function commit_options(from,   j, k, w, c) {
      for (j = from; j <= wordCount; j++) {
        w = word[j]
        if (w == "--") return
        if (w ~ /^--no-veri(f(y)?)?$/) { print "skip\t" w; return }
        if (w ~ /^--(message|file|author|date|reuse-message|reedit-message|fixup|squash|template|cleanup|trailer|pathspec-from-file)$/) { j++; continue }
        if (w !~ /^-[A-Za-z]/) continue
        for (k = 2; k <= length(w); k++) {
          c = substr(w, k, 1)
          if (c == "n") { print "skip\t" (length(w) == 2 ? "-n" : "-n in " w); return }
          if (index("mFCct", c)) { if (k == length(w)) j++; break }
          if (index("Su", c)) break
        }
      }
    }
    # core.hooksPath may be set only to a .githooks folder: the setting outlives the command, for every checkout.
    function git_command(from,   j, k, w, other, unset) {
      for (j = from; j <= wordCount && word[j] ~ /^-/; j++) {
        w = tolower(word[j] " " word[j + 1])
        if (w ~ /^(-c|--config-env) core\.hookspath/ || w ~ /^--config-env=core\.hookspath/) other = 1
        if (word[j] ~ /^(-C|-c|--git-dir|--work-tree|--namespace|--config-env)$/) j++
      }
      if (word[j] == "commit") {
        committed = 1
        if (other) print "skip\tanother core.hooksPath"
        commit_options(j + 1)
      } else if (word[j] == "config") {
        for (k = j + 1; k <= wordCount; k++) {
          if (word[k] ~ /^(--)?unset/) unset = 1
          if (tolower(word[k]) != "core.hookspath") continue
          if (unset || (k < wordCount && word[k + 1] !~ /(^|\/)\.githooks\/?$/)) print "skip\tanother core.hooksPath"
        }
      }
    }
    function end_word() {
      if (current == "") return
      if (pending == "out") target[++targetCount] = current
      else if (pending != "in") word[++wordCount] = current
      current = ""; pending = ""
    }
    function end_command(   i, j, tool) {
      end_word(); pending = ""
      for (i = 1; i <= targetCount; i++) report("the command writes to a file", target[i])
      for (i = 1; i <= wordCount; i++) {
        tool = basename(word[i])
        if (tool == "tee") {
          for (j = i + 1; j <= wordCount; j++) if (word[j] !~ /^-/) report("the command writes to a file", word[j])
        }
        else if (tool == "sed" || tool == "gsed" || tool == "perl") in_place(tool, i + 1)
        else if (tool ~ /^(python[0-9.]*|node)$/) print "script\t" cwd
        else if (tool == "git") git_command(i + 1)
        if (tolower(word[i]) ~ /^git_config[a-z0-9_]*=.*core\.hookspath/) hooksMoved = 1
      }
      for (i = 1; i <= wordCount && word[i] ~ /^([A-Za-z_][A-Za-z0-9_]*=.*|[{!]|then|do|else|if|while|builtin|command|time)$/; i++) { }
      if (word[i] == "popd") cwd = ""
      else if (word[i] == "cd" || word[i] == "pushd") {
        for (i++; i < wordCount && word[i] ~ /^-./; i++) { }
        cwd = (i > wordCount) ? ENVIRON["HOME"] : (word[i] == "-") ? "" : absolute(word[i])
      }
      split("", word); split("", target); wordCount = 0; targetCount = 0
    }
    BEGIN { cwd = ENVIRON["CWD"]; rootCount = split(ENVIRON["ROOTS"], root, "\n") }
    { text = text $0 "\n" }
    END {
      n = length(text)
      for (i = 1; i <= n; i++) {
        c = substr(text, i, 1); after = substr(text, i + 1, 1)
        if (c == " " || c == "\t") end_word()
        else if (c == "&" && after == ">") end_word()
        else if (c ~ /[\n;|&`]/) end_command()
        else if (c == "(") { end_command(); folder[++depth] = cwd }
        else if (c == ")") { end_command(); if (depth) cwd = folder[depth--] }
        else if (c == ">" && current !~ /[=-]$/) {
          if (current ~ /^[0-9]+$/) current = ""
          end_word()
          if (after == ">" || after == "|") { i++; after = substr(text, i + 1, 1) }
          if (after == "(") continue
          pending = "out"
          if (after != "&") continue
          # `>&word` writes to a file unless the word is a descriptor number or `-`.
          i++
          if (match(substr(text, i + 1), /^[ \t]*([0-9]+|-)/)) { i += RLENGTH; pending = "" }
        }
        else if (c == "<") {
          end_word()
          while (substr(text, i + 1, 1) ~ /[<&]/) i++
          pending = (substr(text, i + 1, 1) == "(") ? "" : "in"
        }
        else current = current c
      }
      end_command()
      if (committed && hooksMoved) print "skip\tanother core.hooksPath"
    }'
}

# The calls by which a python or node script writes a file.
SCRIPT_WRITE="open\([^)]*['\"]([wax][bt+]*|r[bt]*\+[bt]*)['\"]|\.write_(text|bytes)\(|(write|append)File(Sync|\()|createWriteStream"

# True when a python or node script in the text writes a file other than a literal /tmp/ path (written in the call, or
# in a variable the script sets once).
script_writes_project() {
  local text="$1" quote="['\"\`]" name path calls scratch rebound
  calls="$(grep -oE "$SCRIPT_WRITE" <<<"$text" | wc -l)"
  (( calls )) || return 1
  path="[rbuf]*$quote/tmp/[^'\"\`]*$quote"
  [[ "$(grep -oE "$path" <<<"$text")" != *..* ]] || return 0
  while IFS= read -r name; do
    name="${name%%[!A-Za-z0-9_]*}"
    [[ -n "$name" ]] || continue
    # Also given a value by a loop, `with … as`, or as a parameter: `for p in`, `for (const p of`, `def f(p)`, `p =>`.
    rebound="(^|[^A-Za-z0-9_])((for|as)[[:space:](]+([^;:=]*[^A-Za-z0-9_])?$name([^A-Za-z0-9_]|$)|(def|function)[^(]*\(([^)]*[^A-Za-z0-9_])?$name([^A-Za-z0-9_]|$)|$name[^;=()]*\)?[[:space:]]*=>)"
    grep -qE "$rebound" <<<"$text" && continue
    [[ "$(grep -oE "(^|[^A-Za-z0-9_.])$name[[:space:]]*=[^=]" <<<"$text" | wc -l)" -eq 1 ]] && path+="|$name"
  done < <(grep -oE "[A-Za-z_][A-Za-z0-9_]*[[:space:]]*=[[:space:]]*$path" <<<"$text")
  path="[[:space:]]*($path)[[:space:]]*"
  scratch="$(grep -oE "open\($path,[^)]*$quote([wax]|r[bt]*\+)[bt+]*$quote|Path\($path\)\.write_(text|bytes)\(|((write|append)File(Sync)?|createWriteStream)\($path[,)]" <<<"$text" | wc -l)"
  (( scratch < calls ))
}

# Prints a script with every plain relative path in quotes ('src/a.ts') that names nothing protected moved under /tmp/,
# so script_writes_project counts a write to it as harmless. A path with a variable, `{}`, an escape or `..` stays.
# Not for a script that changes folder: there a relative path says nothing.
without_plain_paths() {
  if grep -qiE 'chdir' <<<"$1"; then printf '%s' "$1"; return; fi
  awk '{
    out = ""; text = $0
    while (match(text, /["\047`][A-Za-z0-9_][A-Za-z0-9_.\/-]*["\047`]/)) {
      path = substr(text, RSTART + 1, RLENGTH - 2); name = "/" tolower(path) "/"
      if (path ~ /[.\/]/ && name !~ /\.\.|\/(\.claude|\.github|\.githooks|\.project|\.git|\.env[^\/]*)\//) path = "/tmp/" path
      out = out substr(text, 1, RSTART) path
      text = substr(text, RSTART + RLENGTH - 1)
      # The closing quote is copied, so it does not open the next match.
      out = out substr(text, 1, 1); text = substr(text, 2)
    }
    print out text
  }' <<<"$1"
}

# True when the target of a write cannot be told from the command: no known path, or one holding a variable, a glob,
# the {} of `find -exec`, or a quoted substitution (strip_text turns "$(…)" into a run of underscores).
unclear_target() { [[ -z "$1" || "$1" == *['$`*?[{']* || "$1" == *___* ]]; }

block() {
  echo "Blocked: $1. Protected files (.env, .env.*, .claude/, .github/, .githooks/, .project/facts/, .project/skills/) change only with the Edit tool (or Write for a new file); other project files may be changed with sed or a script too. When the target of a write is a variable, a glob or computed, a protected name anywhere in the command counts: write the target out, or make this change with Edit; do not reword the command to pass this check. Scratch output can go to /tmp/." >&2
  exit 2
}

block_commit() {
  echo "Blocked: the commit would skip the commit check ($1). Fix the errors it reports and commit again without that option; a check that gives no answer does not refuse a commit." >&2
  exit 2
}

block_apply() {
  echo "Blocked: git apply: $1. The patch path allows only \`git apply [--check|--stat|--numstat|-v|-R|--index|--cached] /tmp/<file>.patch\`" \
    "as a command of its own, for a patch touching nothing under .claude/, .github/, .githooks/, .project/facts/ or .project/skills/ and no .env file;" \
    "make any other change with the Edit tool (or Write for a new file)." >&2
  exit 2
}

# Prints "<owner uid> <octal mode>" of a path itself, never of a symlink's target (lstat), sticky bit included:
# GNU stat, else BSD stat (macOS).
owner_and_mode() { stat -c '%u %a' -- "$1" 2>/dev/null || stat -f '%u %Mp%Lp' -- "$1" 2>/dev/null; }

# Prints why the patch file is not safe to read here and apply next, if it is not: the bytes checked must be the
# bytes applied, so nobody else may swap the file or a folder above it in between. /tmp (its physical folder: a
# symlink to /private/tmp on macOS) must be root's and sticky, so others cannot rename its entries; then, top down,
# every folder and the file itself must be real (no symlink), owned by the current user and writable by nobody else.
patch_file_problem() {
  local patch="$1" tmp uid rest part path owner mode
  local -a parts
  tmp="$(cd /tmp 2>/dev/null && pwd -P)" || { echo "/tmp cannot be read"; return; }
  if [[ "$patch" == /tmp/* ]]; then rest="${patch#/tmp/}"
  elif [[ "$patch" == "$tmp"/* ]]; then rest="${patch#"$tmp"/}"
  else echo "$patch is not under /tmp/"; return; fi
  read -r owner mode <<<"$(owner_and_mode "$tmp")"
  [[ "$owner" == 0 && ! -L "$tmp" ]] || { echo "$tmp is not owned by root"; return; }
  (( (8#${mode:-0} & 8#1000) != 0 )) || { echo "$tmp has no sticky bit"; return; }
  uid="$(id -u)"
  path="$tmp"
  IFS=/ read -ra parts <<<"$rest"
  for part in "${parts[@]}"; do
    [[ -n "$part" && "$part" != . && "$part" != .. ]] || { echo "$patch has an empty, . or .. component"; return; }
    path+="/$part"
    [[ ! -L "$path" ]] || { echo "$path is a symlink"; return; }
    read -r owner mode <<<"$(owner_and_mode "$path")"
    [[ "$owner" == "$uid" ]] || { echo "$path is not owned by you"; return; }
    (( (8#${mode:-777} & 8#022) == 0 )) || { echo "$path is writable by others (mode $mode)"; return; }
  done
  [[ -f "$path" ]] || echo "$patch is not a regular file"
}

# Prints the rule a repository path breaks, if any: those files change only through Edit and Write.
protected_path() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  case "/$lower" in
    */.claude/*) printf '%s is under .claude/\n' "$1" ;;
    */.github/*) printf '%s is under .github/\n' "$1" ;;
    */.githooks/*) printf '%s is under .githooks/\n' "$1" ;;
    */.project/facts/*) printf '%s is under .project/facts/\n' "$1" ;;
    */.project/skills/*) printf '%s is under .project/skills/\n' "$1" ;;
    */.env | */.env.*) printf '%s is a .env file\n' "$1" ;;
    */.git/config | */.git/hooks/*) printf '%s can turn off the commit check\n' "$1" ;;
  esac
}

# Prints the rule an absolute path breaks inside the first root ($2, one per line) that holds it, if any: it catches
# `cd .project && sed -i … facts/x`, which names no protected folder.
protected_target() {
  local path="$1" root
  while IFS= read -r root; do
    [[ -n "$root" && "$path/" == "$root/"* ]] && { protected_path "${path#"$root/"}"; return; }
  done <<<"$2"
}

# Prints the first protected file or folder a text names, if any. The roots of the project ($2, one per line) are taken
# out first, so a worktree kept under .claude/ does not make all its files protected; `a/../` and escapes are resolved.
# `process.env`, `f().env` and the like are properties, not files.
protected_name() {
  local text root
  text="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  while IFS= read -r root; do
    root="$(printf '%s' "$root" | tr '[:upper:]' '[:lower:]')"
    [[ -z "$root" || "$root" == / ]] || text="${text//"$root"/.}"
  done <<<"$2"
  tr -d '\\' <<<"$text" \
    | sed -E -e 's/:[-=+]/ /g' -e 's#/+#/#g' -e 's#/(\./)+#/#g' -e ':up' -e "s#(^|[^A-Za-z0-9_./-])[A-Za-z0-9_.-]*[A-Za-z0-9_-]/\.\./#\1#" -e 't up' \
      -e "s#/[A-Za-z0-9_.-]*[A-Za-z0-9_-]/\.\./#/#" -e 't up' \
    | grep -oE '(^|[^]}a-z0-9_.?)-])\.env(\.[a-z0-9_.*-]+)?([^a-z0-9_-]|$)|(^|[^a-z0-9_.-])(\.claude|\.github|\.githooks|\.project/facts|\.project/skills)([^a-z0-9_.-]|$)' \
    | sed -nE '1s#^.*(\.env[a-z0-9_.*-]*|\.claude|\.github|\.githooks|\.project/facts|\.project/skills).*$#\1#p'
}

# Prints the first symlink on a repository-relative path (a folder or the file itself), if any: an unchanged
# symlink renamed or copied by a patch carries no mode line, so the repository is looked at directly (lstat).
symlink_on_path() {
  local path="$1" part
  local -a parts
  IFS=/ read -ra parts <<<"$2"
  for part in "${parts[@]}"; do
    path+="/$part"
    [[ -L "$path" ]] && { printf '%s\n' "${path#"$1"/}"; return; }
  done
}

# Allows the command only in the patch-path form (see the header), else blocks naming the rule. The raw command is
# read, not the stripped one, so quoting, variables and substitutions are seen and refused.
check_git_apply() {
  local command="$1" word patch="" problem listed parsed role path rule numstat repo link
  # Plain words only: any other character could start a pipeline, list, redirection, substitution, quote or glob.
  local plain=$'^[A-Za-z0-9_./=:,+@% \t-]*$'
  local -a words
  command="${command#"${command%%[![:space:]]*}"}"; command="${command%"${command##*[![:space:]]}"}"
  [[ "$command" =~ $plain ]] \
    || block_apply "it must stand alone, with no pipeline, list, redirection, substitution, variable, quote or glob"
  read -ra words <<<"$command"
  [[ "${words[0]}" == git && "${words[1]:-}" == apply ]] || block_apply "write it as \`git apply\`, with no git option or prefix"
  for word in "${words[@]:2}"; do
    if [[ "$word" == - ]]; then
      block_apply "name the patch file (stdin is not allowed)"
    elif [[ "$word" == -* ]]; then
      [[ "$GIT_APPLY_OPTIONS" == *" $word "* ]] || block_apply "option $word is not allowed (--check, --stat, --numstat, -v, -R, --index, --cached)"
    elif [[ -n "$patch" ]]; then
      block_apply "only one patch file is allowed"
    else
      patch="$word"
    fi
  done
  [[ -n "$patch" ]] || block_apply "name the patch file (stdin is not allowed)"
  [[ "$patch" == /* ]] || block_apply "the patch path must be absolute, under /tmp/"
  [[ "$patch" != *..* ]] || block_apply "the patch path must not contain .."
  problem="$(patch_file_problem "$patch")"
  [[ -z "$problem" ]] || block_apply "$problem (the patch must be your own regular file, in folders only you can write, under /tmp/)"

  parsed="$(patch_paths "$patch" 2>&1)" || block_apply "cannot tell which files the patch changes ($parsed)"
  repo="$(git -C "$HOOK_CWD" rev-parse --show-toplevel 2>/dev/null || printf '%s' "$HOOK_CWD")"
  while IFS=$'\t' read -r role path; do
    rule="$(protected_path "$path")"
    [[ -z "$rule" ]] || block_apply "the patch changes a protected file: $rule"
    link="$(symlink_on_path "$repo" "$path")"
    [[ -z "$link" ]] || block_apply "$link is a symlink in the repository (the patch renames, copies, deletes or edits through it)"
  done <<<"$parsed"

  # git's own reading of the patch must name no file the parser missed.
  listed=$'\n'"$(cut -f2- <<<"$parsed")"$'\n'
  numstat="$(git apply --numstat -z -- "$patch" 2>/dev/null | tr '\0' '\n')" \
    || block_apply "git cannot read the patch"
  while IFS= read -r path; do
    path="${path#*$'\t'*$'\t'}"
    [[ -z "$path" || "$listed" == *$'\n'"$path"$'\n'* ]] || block_apply "git reads a file name the guard did not ($path)"
  done <<<"$numstat"
}

INPUT="$(cat)"
COMMAND="$(read_tool_input command <<<"$INPUT")"
[[ -n "$COMMAND" ]] || exit 0
# The folder the command runs in (Claude Code's cwd), where git apply would write.
HOOK_CWD="$(read_input_field cwd <<<"$INPUT")"; HOOK_CWD="${HOOK_CWD:-$PWD}"

STRIPPED="$(strip_text <<<"$COMMAND")"

# The project is the checkout the command starts in, the main checkout when that is a worktree, and the session's
# project. Outside any repository it is the folder itself.
CWD="$(cd "$HOOK_CWD" 2>/dev/null && pwd -P)" || CWD="$HOOK_CWD"
{ read -r TOP; read -r COMMON; } < <(git -C "$CWD" rev-parse --path-format=absolute --show-toplevel --git-common-dir 2>/dev/null)
ROOTS="${TOP:-}"
[[ "${COMMON:-}" != */.git ]] || ROOTS+=$'\n'"${COMMON%/.git}"
[[ -z "${CLAUDE_PROJECT_DIR:-}" ]] || ROOTS+=$'\n'"$CLAUDE_PROJECT_DIR"
ROOTS="${ROOTS#$'\n'}"
ROOTS="${ROOTS:-$CWD}"

# True when one of the roots has project facts: the plugin may be installed for every project of the user.
is_set_up() {
  local root
  while IFS= read -r root; do
    [[ ! -d "$root/.project/facts" ]] || return 0
  done <<<"$ROOTS"
  return 1
}
is_set_up || exit 0

EXPANDED="$STRIPPED"
[[ "$STRIPPED" != *'$'* ]] || EXPANDED="$(expand_variables "$STRIPPED" "$CWD" <<<"$STRIPPED")"

# The first write to a project file, the first protected path written to or worked in, and the first write whose
# target cannot be told.
WRITE="" PROTECTED="" UNCLEAR=""
# Inside double quotes a script writes its own quotes as \" (python3 -c "open(\".env\",\"w\")"): read them as the script does.
SCRIPT_TEXT="${COMMAND//\\\"/\"}"
while IFS=$'\t' read -r WHAT KIND HOW TARGET FULL; do
  case "$WHAT" in
    skip) block_commit "$KIND" ;;
    write)
      [[ "$KIND" != outside ]] || block "$HOW outside the project, /tmp/ and /dev/: $TARGET"
      [[ "$KIND" == project ]] || continue
      WRITE="${WRITE:-$HOW ($TARGET)}"
      ! unclear_target "$FULL" || UNCLEAR="${UNCLEAR:-$HOW ($TARGET)}"
      PROTECTED="${PROTECTED:-$(protected_target "$FULL" "$ROOTS")}" ;;
    # A python or node command, not a word in a message, whose script, quoted or in a heredoc, writes a file.
    script)
      script_writes_project "$SCRIPT_TEXT" || continue
      INSIDE="$(protected_target "$KIND/." "$ROOTS")"
      [[ -n "$KIND" && -z "$INSIDE" ]] && ! script_writes_project "$(without_plain_paths "$SCRIPT_TEXT")" && continue
      WRITE="${WRITE:-a python or node script writes a file}"
      UNCLEAR="${UNCLEAR:-a python or node script writes a file}"
      PROTECTED="${PROTECTED:-$INSIDE}" ;;
  esac
done < <(read_commands "$CWD" "$ROOTS" <<<"$EXPANDED")

[[ -z "$PROTECTED" ]] || block "$WRITE, and $PROTECTED"
if [[ -n "$UNCLEAR" ]]; then
  PROTECTED="$(protected_target "$CWD/." "$ROOTS")"
  [[ -z "$PROTECTED" ]] || block "$UNCLEAR, and $PROTECTED"
  NAMED="$(protected_name "$COMMAND"$'\n'"$(expand_variables "$STRIPPED" "$CWD" <<<"$COMMAND")" "$ROOTS")"
  [[ -z "$NAMED" ]] || block "$UNCLEAR, a target the guard cannot tell, and the command names $NAMED"
fi

# A script given in quotes to `sh -c` or `eval`, which the stripped form flattens: read as a command of its own, for
# the commits in it only. The stripped form is asked first, so a message that quotes such a script does not count.
SHELL_CALL='(^|[^[:alnum:]_.-])((ba|z|da)?sh([[:space:]]+[^[:space:];|&"'\'']+)*[[:space:]]+-[[:alpha:]]*c|eval)[[:space:]]+'
QUOTED_SCRIPT="$SHELL_CALL"$'(\'([^\']*)\'|"(([^"\\\\]|\\\\.)*)")'
if [[ "$COMMAND" == *hooks[Pp]ath* || "$COMMAND" == *commit* ]] && [[ "$STRIPPED" =~ $SHELL_CALL ]]; then
  REST="$COMMAND"
  while [[ "$REST" =~ $QUOTED_SCRIPT ]]; do
    SCRIPT="${BASH_REMATCH[6]}"
    [[ "${BASH_REMATCH[5]}" == \'* ]] || SCRIPT="$(sed 's/\\\(["$`\\]\)/\1/g' <<<"${BASH_REMATCH[7]}")"
    REST="${REST#*"${BASH_REMATCH[0]}"}"
    while IFS=$'\t' read -r WHAT KIND; do
      [[ "$WHAT" != skip ]] || block_commit "$KIND"
    done < <(strip_text <<<"$SCRIPT" | read_commands "$CWD" "$ROOTS")
  done
fi

# git reaching `apply` however it is spelled: any path ending in git (/usr/bin/git, ./git), quoted ('git'), escaped
# (\git), behind a wrapper (command, env, exec, nice, nohup, time, xargs, sudo: git is then just another word), with
# global options before apply (-c x=y, -C dir, --git-dir=x), or as git-apply; apply ends at a space, a shell
# operator (`git apply<p`, `git apply|x`, `git apply&&x`) or the end. Every such command must be exactly
# the allowed form; words inside a quoted message are flattened by strip_text and do not count. The raw command is
# searched too where a substitution or a `sh -c`/`eval` script starts, which the stripped form flattens.
GIT_APPLY='([^[:space:]|;&()`]*/)?git(-apply|([[:space:]]+-[^[:space:]|;&]*([[:space:]]+[^-[:space:]|;&][^[:space:]|;&]*)?)*[[:space:]]+apply)([[:space:]<>|&;()]|$)'
UNESCAPED="$(sed -E 's/\\([A-Za-z])/\1/g' <<<"$COMMAND")"
if grep -qE "(^|[|;&(\`]|[[:space:]])$GIT_APPLY" <<<"$(strip_text <<<"$UNESCAPED")" \
  || grep -qE "([(\`]|(-c|eval)[[:space:]]+[\"'])[[:space:]]*$GIT_APPLY" <<<"$UNESCAPED"; then
  check_git_apply "$COMMAND"
fi

# Spellings the search above cannot see: git or apply built from a variable or substitution (`g=git; $g apply`,
# `${G} apply`), or split over lines (`git ap\<newline>ply`). Unquoted code only, so a quoted or heredoc message
# that names git apply still passes; such a command is checked as a git apply, and its raw form never passes.
CODE="$(strip_text <<<"$UNESCAPED")"
HAS_APPLY=0; grep -qE '(^|[^[:alnum:]_-])apply([^[:alnum:]_-]|$)|git-apply' <<<"$CODE" && HAS_APPLY=1
HAS_GIT=0; grep -qE '(^|[^[:alnum:]_.-])git([^[:alnum:]_.-]|$)' <<<"$CODE" && HAS_GIT=1
if (( HAS_APPLY )) && grep -q '[$`]' <<<"$CODE"; then
  check_git_apply "$COMMAND"
fi
if (( HAS_APPLY && HAS_GIT )) && [[ "$COMMAND" == *$'\n'* ]]; then
  check_git_apply "$COMMAND"
fi

exit 0
