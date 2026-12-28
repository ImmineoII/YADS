#!/usr/bin/env bash
# Sourced by the hooks: Claude Code passes the hook input as JSON on stdin, never as environment variables.
#   read_tool_input <field>    prints tool_input.<field> from stdin, empty when absent or unparsable
#   read_input_field <field>   prints the top-level <field> (such as cwd) from stdin, empty when absent or unparsable
# Each reads stdin to its end: a hook that needs two fields keeps the input in a variable and feeds it to each.

# Prints a field of the JSON on stdin: under tool_input when $1 is "tool", else at the top level.
# Uses jq when installed, else node (one of them is on every machine that runs the skills).
read_json_field() {
  local scope="$1" field="$2"
  if command -v jq >/dev/null 2>&1; then
    if [[ "$scope" == tool ]]; then jq -r --arg f "$field" '.tool_input[$f] // empty' 2>/dev/null
    else jq -r --arg f "$field" '.[$f] // empty' 2>/dev/null; fi
  elif command -v node >/dev/null 2>&1; then
    node -e '
      let s = ""
      process.stdin.on("data", (c) => (s += c)).on("end", () => {
        try {
          const input = JSON.parse(s)
          const from = process.argv[1] === "tool" ? input.tool_input : input
          process.stdout.write(String(from?.[process.argv[2]] ?? ""))
        } catch {}
      })' "$scope" "$field"
  fi
}

read_tool_input() { read_json_field tool "$1"; }
read_input_field() { read_json_field top "$1"; }
