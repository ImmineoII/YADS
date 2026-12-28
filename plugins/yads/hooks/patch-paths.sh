#!/usr/bin/env bash
# Sourced by guard-bash-writes.sh and check-files.sh: defines functions only.
#   patch_paths <patch>   prints "kept<TAB><path>" or "gone<TAB><path>" for every path a git patch affects, paths
#                         relative to the repository root; prints the reason on stderr and fails when it cannot tell
# "gone" is a path that no longer exists after the patch (a deleted file, the source of a rename); "kept" is every
# other one (modified, created, renamed or copied to, copied from). A path may be listed more than once.

# Reads the `diff --git` sections itself, counting hunk lines so a removed line that starts with "-- " is never taken
# for a file header, rather than trusting `git apply --summary` or `--numstat -z` (which list only a rename's target).
# A patch that creates, edits, deletes or changes a mode to or from a symlink (mode 120000) fails too.
# Anything it cannot read unambiguously fails: a header line outside a `diff --git` section, a quoted name (git quotes
# names with special characters), an absolute name or a `..` component, a binary patch, an unknown header line, a
# corrupt or truncated hunk, a carriage return in a header, a patch with no section.
patch_paths() {
  awk '
    function fail(why) { print why > "/dev/stderr"; failed = 1; exit 1 }
    # A name from a header line: without what follows a tab, and without its a/ or b/ prefix when one is given.
    function path(p, prefix) {
      sub(/\t.*$/, "", p)
      if (substr(p, 1, 1) == "\"") fail("quoted file name " p)
      if (prefix != "") {
        if (substr(p, 1, 2) != prefix) fail("file name without its " prefix " prefix: " p)
        p = substr(p, 3)
      }
      if (p == "" || substr(p, 1, 1) == "/" || p ~ /(^|\/)\.\.(\/|$)/) fail("unsafe file name: " p)
      return p
    }
    function emit(role, p) { if (p != "") { print role "\t" p; found++ } }
    function open_section(line,    rest, len) {
      close_section()
      insection = 1; state = "head"; header = line
      hp = ""; from = ""; fromkind = ""; to = ""; op = ""; np = ""; deleted = 0
      rest = substr(line, 12)
      if (substr(rest, 1, 1) == "\"") fail("quoted file name in: " line)
      # "a/<name> b/<name>" splits only when both names are equal; a rename names its sides on its own lines.
      len = length(rest)
      if (len > 5 && (len - 5) % 2 == 0) {
        hp = substr(rest, 3, (len - 5) / 2)
        if (substr(rest, 1, 2) != "a/" || substr(rest, 3 + length(hp)) != " b/" hp) hp = ""
        else hp = path(hp, "")
      }
    }
    function close_section(    gone_old) {
      if (!insection) return
      if (state == "hunk") fail("truncated hunk in: " header)
      if (hp == "" && from == "" && to == "" && op == "" && np == "") fail("no file name in: " header)
      gone_old = deleted || fromkind == "rename"
      emit(deleted ? "gone" : "kept", hp)
      emit(fromkind == "rename" ? "gone" : "kept", from)
      emit("kept", to)
      emit(gone_old ? "gone" : "kept", op)
      emit("kept", np)
      insection = 0
    }
    function open_hunk(line,    spec, part, count) {
      if (line !~ /^@@ -[0-9]+(,[0-9]+)? \+[0-9]+(,[0-9]+)? @@/) fail("unreadable hunk header: " line)
      spec = substr(line, 4); split(spec, part, " ")
      oldleft = (split(part[1], count, ",") == 2) ? count[2] + 0 : 1
      newleft = (split(part[2], count, ",") == 2) ? count[2] + 0 : 1
      state = (oldleft > 0 || newleft > 0) ? "hunk" : "between"
    }
    {
      line = $0
      if (state == "hunk") {
        c = substr(line, 1, 1)
        if (c == "\\") next
        if (c == " " || line == "") { oldleft--; newleft-- }
        else if (c == "-") oldleft--
        else if (c == "+") newleft--
        else fail("corrupt hunk line in: " header)
        if (oldleft < 0 || newleft < 0) fail("hunk longer than its header in: " header)
        if (oldleft == 0 && newleft == 0) state = "between"
        next
      }
      if (substr(line, 1, 11) == "diff --git ") {
        if (index(line, "\r")) fail("carriage return in: " line)
        open_section(line); next
      }
      if (line ~ /^(GIT binary patch|Binary files )/) fail("binary patch")
      if (state == "" ) {
        # Text before the first section (a commit message) is ignored by git apply, but not a file header.
        if (line ~ /^(--- |\+\+\+ |@@ |\*\*\* )/) fail("file header outside a diff --git section: " line)
        next
      }
      if (state == "between") {
        if (substr(line, 1, 3) == "@@ ") { open_hunk(line); next }
        if (line ~ /^(--- |\+\+\+ )/) fail("file header after the hunks of: " header)
        next
      }
      # state == "head": the extended header lines, then --- and +++, up to the first hunk.
      if (index(line, "\r")) fail("carriage return in a header line of: " header)
      # A symlink could point a later write anywhere: no patch creates one, turns a file into one or edits one.
      if (line ~ /^(new file mode|deleted file mode|old mode|new mode) 120000$/ || line ~ /^index [0-9a-f]+\.\.[0-9a-f]+ 120000$/)
        fail("symlink in: " header)
      if (substr(line, 1, 3) == "@@ ") open_hunk(line)
      else if (line == "--- /dev/null") op = ""
      else if (substr(line, 1, 4) == "--- ") op = path(substr(line, 5), "a/")
      else if (line == "+++ /dev/null") np = ""
      else if (substr(line, 1, 4) == "+++ ") np = path(substr(line, 5), "b/")
      else if (substr(line, 1, 12) == "rename from ") { from = path(substr(line, 13), ""); fromkind = "rename" }
      else if (substr(line, 1, 10) == "rename to ") to = path(substr(line, 11), "")
      else if (substr(line, 1, 10) == "copy from ") { from = path(substr(line, 11), ""); fromkind = "copy" }
      else if (substr(line, 1, 8) == "copy to ") to = path(substr(line, 9), "")
      else if (line ~ /^deleted file mode [0-7]+$/) deleted = 1
      else if (line ~ /^(new file mode|old mode|new mode) [0-7]+$/ || line ~ /^(similarity|dissimilarity) index [0-9]+%$/) { }
      else if (line ~ /^index [0-9a-f]+\.\.[0-9a-f]+( [0-7]+)?$/) { }
      else fail("unexpected header line in: " header)
    }
    END {
      if (failed) exit 1
      close_section()
      if (failed) exit 1
      if (!found) { print "no diff --git file section" > "/dev/stderr"; exit 1 }
    }
  ' "$1"
}
