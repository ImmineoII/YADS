# YADS

**Yet Another Developers Skillset.** Generic Claude Code setup: workflow skills (feature design, layered implementation, tests, reviews, pull requests,
docs, project memory), the agents they spawn, three hooks (a guard on Bash commands, the edit checks listed in the repository's `.project/facts/checks.tsv`, and one at session start, below) and a commit check for the repository's git
`pre-commit`. Nothing in it is specific to a project: each repository describes itself in `.project/facts/`, read by
the skills through `.claude/scripts/project-info.sh`.

## Requirements

- `git` and `bash`. The commit check needs bash 4.4 or newer; macOS ships 3.2, so run `brew install bash` there.
- `jq` or `node`, which the hooks use to read their input. With neither, the Bash guard lets every command through and
  no check runs after an edit.

`/yads:project-init check` reports what is missing.

## Install

1. `claude plugin marketplace add <URL of this marketplace repository>`
2. `claude plugin install yads@yads`
3. In the repository, start Claude Code and run `/yads:project-init`. It copies `project-info.sh` (the facts) and
   `main-checkout.sh` (git worktrees and the main checkout) to `.claude/scripts/`, interviews you for what the skills
   need, writes `.project/` and offers the rules for running the skills as `.claude/CLAUDE.md` and the commit check. `/yads:project-init check` reports what
   is missing.

Skills are listed as `yads:<name>`. The same files also work copied into a repository's `.claude/` folder;
the commands then have no `yads:` prefix (`/implements`).

## Shared rules

The rules that all skills share (worktrees, tests, documentation, review severity, which skill owns a finding) are in
`contract/layer-skill-contract.md`. They come with the plugin and are not copied into a repository. To add or change a
rule for one repository, write it in `.project/facts/project-contract.md` under the same heading: skills read it right
after the shared rule, and it wins where the two differ.

The session-start hook tells the scripts where the plugin is installed, and Claude when a script copied into
`.claude/` differs from the plugin's: run `/yads:project-init` to update it.

## Learning

When something goes wrong that can return, `/yads:learn` turns it into a rule or a check of the project. Run it alone,
or with what to learn: `/yads:learn never edit a migration that is already applied`. A delivery that taught something
proposes lessons in its report, and nothing becomes a rule before you say yes. Skills read the lessons of the areas they
change before they write code. A mistake that comes back is counted, and a check is proposed in place of the rule.

- `/yads:learn list` shows what the project has learned, and what waits for your answer.
- `/yads:learn consolidate` removes and merges what is out of date in the lessons, the memory and the facts.

A rule is read before the work; a fix for an error is kept by topic in `.project/memory/troubleshooting/` and looked up when
the error appears. The rules are in `.project/memory/lessons.md`. Both stay in the project: nothing is sent anywhere.

## Milestones

`/yads:milestone` plans the way to go-live and what comes after: it asks what "live" means, compares that with what the
product does, and proposes milestones with macro features and activities that are not code (contracts, DNS, a restore
test). The plan is indicative. Add, move or drop items whenever something is discovered; features outside it are fine.

- `/yads:milestone status` shows how far each milestone is, what is blocked and what comes next. Progress is worked out
  from the backlog: a spec names its item (`- roadmap: R4`), and nobody updates a status by hand.
- An item is closed only when you confirm it, because more features may be needed.

It is kept in `.project/features/roadmap.md`. Changes gather on the local branch `chore/roadmap` until you deliver them.

## Skills of the project

When a task needs specialist knowledge that no skill has, such as a payment provider, Claude says so before it builds
and asks: create a skill, look for one on the web, or go on without. `/yads:project-skills` does the same on request,
and has `list`, `update <name>` and `remove <name>`.

They live in `.project/skills/`, with a link in `.claude/skills/`, and are committed with the project. From the web, you
choose among up to three candidates; the chosen one is downloaded to a temporary folder, checked and read in full, and
enters the project only after you confirm. It is never updated by itself. That lowers the risk but does not remove it:
a skill can make Claude run commands, so import only from sources you trust.

## Clean-up after a merge

`scripts/clean-branches.sh` removes the worktree and the local branch of each branch it is given, only when the
integration branch on the remote holds all its changes. It keeps anything else and says why, never forces and never
pushes. `--dry-run` shows what it would do.

## Commit check

Off until `/yads:project-init` turns it on: until then, the type check runs after every edit, with any lint set to run
at the edit, and Claude is told only what fails. On a yes it copies `scripts/check-commit.sh` and the library it loads
into the repository's `.claude/` folder, and a `pre-commit` that runs it into the repository's hooks folder, never over
a `pre-commit` or a `core.hooksPath` already there. Then `git commit` runs lint and the type check once per app and
refuses an error in the commit's own files, and an edit runs only the checks set to `edit` (by default none).
`git commit --no-verify` skips it, except for Claude: the guard refuses that.

## Changing files

`Edit` and `Write` for single changes and for protected files (`.env`, `.env.*`, `.claude/`, `.github/`, `.githooks/`,
`.project/facts/`, `.project/skills/`); `sed` or a script for the same change in several places, followed by a look at `git diff`. The
guard works only in a repository with a `.project/facts/` folder. It refuses a Bash command that writes a protected file,
and a write outside the project, `/tmp/` and `/dev/`. Reading, running or mentioning a protected file beside another
write is fine, unless the target of that write cannot be told (a variable, a glob, `xargs`): then the mention counts.

A patch of your own goes through `git apply [--check|--stat|--numstat|-v|-R|--index|--cached] /tmp/<file>.patch`, alone, for a file in
folders only you can write (no symlink), touching no protected file. From the repository root (below it, only that folder's files change), run
`git apply --check /tmp/<file>.patch`, then `git apply /tmp/<file>.patch`, then the checks on the patched files
with the plugin's `scripts/check-files.sh`:

    bash ~/.claude/plugins/cache/yads/yads/<version>/scripts/check-files.sh --trust <project root> --patch /tmp/<file>.patch

`<version>` is the installed version (`claude plugin list`). In a copied `.claude/` folder the script is
`.claude/scripts/check-files.sh`. `<project root>` is the repository you are working in, written out literally
(the path you already know, never one read back from the script); the script refuses, before reading its
`.project/facts/checks.tsv`, when the current repository is not that one. `--trust` is required because Claude Code
does not export `CLAUDE_PROJECT_DIR` to its Bash tool; without it, the script runs the table only when that
variable names the repository. It prints a
`[checks] FAILED (exit N)` line per failing check, then `git diff --stat` (new files included) to show the user,
and exits 3 when a check failed.

## Third-party content

`skills/playwright-cli/` is an unmodified copy of the skill of
[microsoft/playwright-cli](https://github.com/microsoft/playwright-cli) 0.1.27, Copyright (c) Microsoft Corporation, under
the Apache License 2.0 (`skills/playwright-cli/LICENSE`). The CLI itself is not included: `/yads:project-init` offers to
install it.
