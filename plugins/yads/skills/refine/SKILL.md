---
name: refine
description: >-
  Use when the user brings a problem, an unwanted behaviour or a raw idea for the project and wants it thought through before deciding: "is it possible to…", "would it make sense to…", "what if we…", "how could we solve…", pros and cons, "refine this idea". Checks feasibility in the code, compares solutions, recommends one and, once approved, starts `feature-design`. Already decided, or a spec to rework: `feature-design`; broken: `debug`.
argument-hint: "<problem, behaviour or idea>"
---

# Refine an idea

**Task / input:** $ARGUMENTS

You help the user decide **whether** something is worth doing and **which way**; `feature-design` then settles the details. An honest "not worth it" is as good a result as a feature: never argue for an idea because the user brought it.

**Read-only until the user approves a solution:** no file, branch, worktree, claim or backlog row. The analysis lives in the conversation.

With no input, ask what to refine. Then read the project facts, once per conversation: `.claude/scripts/project-info.sh get overview`, `get "layers#Layers and commands"`, `.claude/scripts/project-info.sh capability` and `get "layer-skill-contract#Lean sessions,Capabilities"`.

## 1. Find the problem

Say in one or two sentences who has which problem, when, and what would be better if it were solved.

- **A problem or a behaviour:** separate what happens from what the user expected. When the code was meant to do what they expected, it is a bug: say so and run `debug` instead.
- **An idea** is a solution: find the problem behind it, because a cheaper solution may solve it too. When no problem can be found, say so; that is an argument against it.

Ask only when two readings would lead to different solutions, one question with your best guess first. Otherwise state your reading, so the user can correct it, and go on.

## 2. Look at what exists

Evidence comes before opinion. The main checkout can be behind, or hold another run's commit: `git fetch origin`, and when `git diff --stat HEAD origin/<integration>` (`project-info.sh get git-flow.integration-branch`) lists a file you rely on, read it with `git show origin/<integration>:<path>`.

- **The code** that produces today's behaviour, and the closest thing that already exists (Graphify first, then the source).
- **What was decided or tried:** `.project/memory/decisions.md` and `history.md`. An idea that goes against a standing decision is not refused: say what was decided and why, and whether the reason still holds.
- **The backlog:** `.project/features/backlog.md` of `origin/<integration>` and of the spec branch (`git show <ref>:…`, `get git-flow.branch-spec`). When a row or an open draft covers the idea, show it and ask whether to go on with that one.
- **Outside the project**, only when the answer depends on it (a provider's limits, a library, a price, a law): its current official documentation, never memory. Send no project name, code or data in a search.

When the product can already do it, say how and stop there, unless the user wants it changed.

## 3. Ask the specialists

Each part of the product has a skill that knows its rules, limits and usual mistakes: judge with those, not from general knowledge. Sketch the possible solutions in a line each, then find the owner of every part they touch in the table of `feature-design/reference/architecture-consult.md` (*Consult*) and in `get "layer-skill-contract#Which skill owns"`.

- **Read, never run.** Open the `SKILL.md` of each owner with `Read` (its `Pre-work`, `Scope` or `Process`, `Rules`, `Avoid`) and the facts it names for that part. Running it would start the work. No subagents.
- **Only what can change the verdict or the choice.** An owner whose rules would be the same for every solution is left to `feature-design`.
- **Take from each** what it says about this idea: what it forbids or requires first, what makes the change costly or hard to undo, what already exists to reuse. Carry it into the verdict and the pros, cons and size of the solutions, naming the skill it came from.
- **Easy to forget:** `security-reviewer` for access, sessions, uploads or a public endpoint; `privacy-review` for personal data; `uxui` (*When this skill is required*) for a visible change, because a major one needs an approved design; `dependency-update` for a new library; the root-cause steps of `debug` when it is not clear why the product behaves as it does.
- **The project's own skills:** those in `.project/skills/README.md`, when it exists, whose *Use it for* covers a part.
- **An owner that is off** (`capability`) is not consulted: the missing capability is a condition of the verdict.
- **No skill covers a specialist part** (contract, *No skill covers it*): judge it from the official documentation and name the gap as a condition. `feature-design` runs `project-skills` for it once a solution is approved.

## 4. Judge the feasibility

Give one verdict, with the evidence for it (`file:line`, a decision, a rule of a consulted skill, a documentation link):

- **Feasible:** the code and the tools allow it as they are.
- **Feasible, with conditions:** name each one (a capability that is off, a new dependency or service, a migration over existing data, a decision to reverse, a cost).
- **Not feasible:** name what blocks it, and the nearest thing that is feasible.
- **Unknown:** reading cannot settle it. Name the question and the smallest experiment that would. Run it only when the user agrees, with throw-away code in the scratchpad, never in the repository.

Keep what you verified apart from what you assume. Look also for what an idea often hides: access rules, personal data, abuse, data that already exists, other users of the same code, and the work of running it afterwards.

## 5. Compare the solutions

Offer two or three that really differ (in scope, in where they live, in what they cost), never a weak one to make another look good. When only one is sensible, give that one and say why. Always weigh **doing nothing**, and include the smallest change that solves most of the problem.

For each: what the user would notice, how it works in two or three lines (the layers and existing parts it uses), pros, cons and risks specific to this project, its size (S: one layer, no data change; M: several layers; L: more than one feature) with what drives it, and how hard it is to undo. No estimates in days.

Then **recommend one**, or doing nothing, with the reason that decides it and what would change your mind.

## 6. Report and ask

Show in the conversation, short enough to read in two minutes: **Problem**, **Today**, **Feasibility**, **Solutions** (a table when there are several), **Recommendation**, **Still open** (only what could change the choice), and one line with the skills consulted (only those whose file you read). Leave spec details, such as acceptance criteria, routes and columns, to `feature-design`.

Then ask with `AskUserQuestion`: each solution, the recommended one first, and not doing it. Each option says in itself what it means and costs. When the user objects or adds a fact, go back to the step it changes and show only what is different.

Only a clear choice is an approval. "Interesting" or a new question is not.

## 7. After the choice

- **A solution was approved:** run the `feature-design` skill with `from refine:` and this brief as `args`: the problem, who has it and what success looks like; the approved solution and its scope; the solutions rejected, each with its reason; the facts found, with their sources; the skills consulted and what each one requires; the gaps no skill covers; conditions, risks and what is still open. For an L solution, propose the separate features, the most valuable small one first. The approval covers the direction only: the spec is approved in `feature-design`, and only the user starts `/yads:implements`.
- **It needs no feature:** when it is a small change in one layer with nothing left to specify, offer to make it now through its owning skill (`get "layer-skill-contract#Which skill owns"`), or as a feature when the user prefers the backlog.
- **Not doing it:** say in one line why. When the reason will still count the next time someone has the idea, suggest `/yads:memory decision <what was rejected and why>`.
- **Not now:** nothing was saved, so say it, and give the brief in a few lines to start from later.

## Avoid

- A verdict without having read the code it is about, or the skill that owns it.
- Generic pros and cons ("more maintainable", "adds complexity") that would fit any project.
- An interview: more than a few questions means that it is time for `feature-design`, or that the problem is not clear yet.

## Docs impact

None: this skill changes nothing.
