---
name: project-skills
description: >-
  Use when a task needs specialist knowledge that no available skill covers (a payment provider, a mobile app, a PDF or tax format, a machine-learning model), before building it: asks whether to create a skill, find one on the web or go on without. Also "is there a skill for…?", "add this skill", and to list, update or remove the project's own skills.
argument-hint: "gap: <what is missing> | <what a skill should do> | <link or folder> | list | update <name> | remove <name>"
---

# Project skills

**Task / input:** $ARGUMENTS

Skills made or chosen for this project live in `.project/skills/<name>/`, tracked in git, with a link in `.claude/skills/` that makes Claude Code list them. `.project/skills/README.md` is their index. `<script>` below is `"${YADS_PLUGIN_ROOT:-.claude}/scripts/project-skills.sh"`.

| Input | Do |
|---|---|
| `gap: …`, or a gap you notice | *Is it a gap?*, then *Ask* |
| what a skill should do | *Create one* |
| a link or a folder | `reference/import.md`, from step 3 |
| `list`, or nothing | run `<script> list`; show each skill with its use and source from the index, and the problems |
| `update <name>` | `reference/import.md`, *Update* |
| `remove <name>` | on a yes, in the folder of *Install* step 1: `<script> remove <name>`, delete its row, commit |

## Is it a gap?

All of these; otherwise go on without a word:

- **Nothing covers it:** no skill of this session, no row of the index, not the facts, the code around it or the project's lessons. A layer skill says *where* code goes, not what an outside subject demands: a payment webhook is a `backend` route and still a gap.
- **It is specialist:** getting it wrong is likely and costly, because the rules are outside the code (a provider's protocol, a legal or file format, a platform's review rules, an unfamiliar framework).
- **It is worth a skill:** a substantial part of this work, or it will come back.
- **The user has not declined it:** *Declined* in the index.

A library whose documentation answers the question is not a gap: read the documentation. One rule of this project is a lesson (`learn`), not a skill; many on one subject can become one, when `learn` proposes it.

## Ask

Before that part is designed or built, once, with all the gaps of the work together. Say in one or two sentences what is missing and what could go wrong without it. Then `AskUserQuestion`, one question per gap, the option you recommend first with its reason:

- **Create one:** best when the knowledge is this project's own, or its official documentation is good.
- **Look on the web:** best for a known product or format that others have met. The user chooses among what is found, and confirms before anything enters the project.
- **Go on without:** build it from the official documentation. Add a row to *Declined*, on the branch of the work (a new index is written as in *Install*, step 3). While designing a feature, write it only in the spec's `Skills consulted` line: a draft carries nothing but its feature folders.

When the user cannot be asked (a subagent, a run with nobody there), install nothing: report the gap to the caller, who asks.

## Create one

1. **Sources:** the official documentation (read it now, do not write from memory), the code that already does something like it, the lessons whose keys `learn` passed, and the user for what only they know: at most four questions, each with a recommendation.
2. **Write it** in a private temporary folder, `<name>/SKILL.md`: frontmatter `name` and `description` (what it is for, the words a user would say, what belongs to another skill), then the steps, the rules with their reasons, the mistakes to avoid, how to prove the result, and the version and date of the documentation it follows. At most about 1,500 tokens; details needed only sometimes go in its `reference/`. No secret, and nothing the facts or a YADS skill already say.
3. **Check it:** `<script> check <folder>`. Settle every `look` line, the size one included: move what is needed only sometimes to `reference/`.
4. **Try it**, before the user sees it, with one general subagent that knows nothing of this conversation (you do it yourself, and say so, when none can be started). It changes no file and gets two tasks:
   - **Does it help?** One real task of this project that the skill is for, the work at hand when there is some, and the path of the draft to follow: it returns its plan, and every place where the draft was unclear, wrong or silent.
   - **Is it found?** Only the names and descriptions of this skill and of the skills nearest to it, with five requests in a user's words, three that need it and two that belong to a neighbour, not saying which: it names the skill it would load for each.

   Check the plan against the documentation, correct the draft and its `description`, and repeat once when something was wrong.
5. Show it to the user with what the trial found and what is still open, and on their yes, *Install*.

## Look on the web

Read `reference/import.md` and follow it.

## Install

1. **Where:** on the branch of the work at hand when it is not pushed yet, in its folder. While designing a feature, or with no work open: a branch `chore/skill-<name>` in its own worktree, `.project/worktrees/skill-<name>`, from `origin/<integration>` (`project-info.sh get git-flow`), delivered with `pr-manager`, so that it is merged before the feature is built. Never in a borrowed main checkout.
2. `<script> install <folder> <name>` there. It checks the folder again and refuses a name that is taken.
3. **The index:** add its row to `.project/skills/README.md`, written like this when it is new:

   ```
   # Project skills

   Used with the YADS skills: before a change, run those whose use covers it. Changed only with `/yads:project-skills`.

   | Skill | Use it for | With | Source | Version | Licence | Added |
   |---|---|---|---|---|---|---|

   ## Declined

   | What was missing | Date |
   |---|---|
   ```

   *With* is the YADS skill it works beside (`backend`, `frontend`, …). *Source* is `written here` or the link. *Version* is the full commit, or the version and date of the documentation.
4. `<script> list` must print no problem. Commit the folder, the link and the index together: `chore(skills): add <name>`.
5. **Use it now:** the running session may not list it yet. Then read `.project/skills/<name>/SKILL.md` in the folder where it was installed, and follow it. Name it in the spec's `Skills consulted` line.

## Rules

- A project skill adds knowledge. It never replaces the YADS rules on branches, tests, reviews, secrets and protected files: where they differ, YADS wins, and the user is told.
- Never install, update or remove one without the user's yes for that skill.
- Do not edit an imported skill by hand: its next update would lose the change. A rule of the project goes in the facts or `learn`.

## Report

The gap and the answer; for an installed skill its name, source, version, licence, what the examination or the trial found, the branch, and what it will be used for.

## Docs impact

None.
