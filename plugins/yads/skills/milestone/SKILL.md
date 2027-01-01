---
name: milestone
description: >-
  Use for the way to go-live and after it: "create the milestones", "plan the roadmap", "what is missing before we launch?", "how far are we?", "what comes next?", or to add, move, close or drop something on the roadmap. Keeps milestones with macro features and non-code activities; progress comes from the backlog. Specifying one feature: `feature`; whether an idea is worth it: `refine`; the check before a deploy: `/yads:release`.
argument-hint: "[what go-live means] | status | <change: add, move, close, drop, reorder…>"
---

# Milestones

**Task / input:** $ARGUMENTS

The roadmap is the plan above the backlog: what must be true for the product to go live, and what comes after. It is **indicative**: the user changes it whenever something is discovered, and work outside it is normal. It never blocks a feature and never replaces a spec.

It is one file, `.project/features/roadmap.md`; its format is in `reference/roadmap-format.md`, read before writing. Progress is never written in it: `roadmap.sh` works it out from the backlog and the specs.

| Input | Do |
|---|---|
| nothing, `status`, "how far are we?", "what comes next?" | *Status*; with no roadmap yet, offer *Create* |
| what go-live means, "create the milestones" | *Create*; when a roadmap exists, *Change* |
| something to add, move, close, drop, rename or reorder | *Change* |

Read the project facts once per conversation: `.claude/scripts/project-info.sh get overview`, `get git-flow` and `get "layer-skill-contract#Lean sessions,Worktrees"`. Below, `<integration>` is `git-flow.integration-branch` and `<spec branch>` is `git-flow.branch-spec`.

## Status

Read-only: no claim, no worktree. `git fetch origin`, then:

```bash
"${YADS_PLUGIN_ROOT:-.claude}/scripts/roadmap.sh" status --roadmap chore/roadmap --roadmap origin/<integration> --features origin/<integration> --features <spec branch>
```

A ref that does not exist is skipped. Show, in this order: the go-live milestone and what still separates the product from it; the milestone under way; what is blocked and by what; the next one to three items. Give counts of items, never a percentage or a date of your own. A feature under construction shows its old status until its PR merges: when `main-checkout.sh status` names it in the `implement` claim, say so.

Then ask what the output leaves open, only when there is something:
- an item whose features are all done: is it complete, or is a feature missing? A yes closes it (*Change*);
- a milestone with every item done: go through its open exit criteria, each with what shows that it is met;
- a `Problem:` line: say what it means and propose the correction;
- features outside the roadmap: name them in one line. That is allowed: no question.

**Going on with an item.** Offer the next one. Type `feature`: run the `feature` skill with `from roadmap R<n>:` and the item, its milestone and that milestone's outcome as `args`, or `refine` when it is not clear which way to go. An activity: say what it needs and who can do it; help with the part that is yours through its owning skill.

## Create

1. **Look first.** `.project/memory/current-state.md`, `decisions.md`, `backlog.md` and `backlog-done.md` of `origin/<integration>`, the rows only on the spec branch, and what the product already does (Graphify first, then the routes, screens and deploy files). Say in a few lines what exists, with its source, so that the user can correct it.
2. **Agree on go-live.** Ask with `AskUserQuestion`, your best guess first, only what the input and the repository leave open: who uses the product on that day and where it runs; what they must be able to do without help; what is deliberately left for later; a date or an outside deadline, only if there is one. Two rounds at most.
3. **Find the gaps.** Work backwards from that day: what must be true, and is it already? Then read `reference/go-live-checklist.md` and keep only what applies to this product and is not already done; ask about those you cannot tell.
4. **Propose.** Show the whole roadmap before writing it:
   - usually two to five milestones up to go-live, each an outcome that somebody can see ("a customer can pay"), never a layer or a phase ("backend", "testing");
   - the riskiest and most uncertain things early, and what waits for other people (contracts, reviews, accounts) as soon as it can start;
   - about three to eight items each, one line per item. A **feature** item is macro: it can become several features of the backlog. An **activity** is work with no feature: a contract, a DNS change, legal texts, a restore test;
   - exit criteria that can be checked, with a yes or a no;
   - the features that already exist, each in the item it belongs to (*Features* column). One that fits nowhere stays outside;
   - what comes after go-live: further milestones when the user has them in mind, else `## Later`.

   Say what you left out and why. Change it until the user approves it.
5. **Write it** (*Where the change goes*).

## Change

Every change the user asks for is made, with no approval round when it is clear: say in one line what changes. Ask only when it can be read in two ways, or when it touches what go-live means (the `Go-live` line, its exit criteria).

- **Something discovered:** a new row with the next free id in the milestone that needs it; `## Later` when no milestone does. When it goes before go-live, say what that adds to it, and name what could move to later in exchange.
- **Move:** the row goes to the other milestone **with its id**, so that the specs still point to it.
- **Close:** `done`, when the user confirms it, or for an activity when they say it is done. Put what shows it in the note. Never close an item only because its features are done.
- **Blocked:** state `blocked`, with what it waits for in the note.
- **Drop:** state `dropped`, with the reason in the note; the row stays. A decision that still counts later also goes through `/yads:memory decision`.
- **Link a feature that already exists:** its id in the *Features* column of the item. Never edit its spec for this.
- **Milestones** can be added, renamed, reordered, split or merged. Their order in the file is the order of work, whatever their numbers. A number in use is never given to another milestone.

## Where the change goes

Only on the branch `chore/roadmap`, in its own worktree `.project/worktrees/roadmap`, never in the main checkout (contract, *Worktrees and the main checkout*):

1. `git fetch origin`. When the branch exists, continue it: with uncommitted files, or a commit made minutes ago that is not yours, another session may be writing there, so show it and ask. Otherwise `git worktree add --no-track -b chore/roadmap .project/worktrees/roadmap origin/<integration>`.
2. Edit the file there. From that folder, `"${YADS_PLUGIN_ROOT:-.claude}/scripts/roadmap.sh" check --features origin/<integration> --features <spec branch>` must print nothing.
3. Commit only that file: `docs(memory): roadmap <what changed>`.
4. **Deliver, or keep collecting.** Each delivery is a pull request. After *Create*, propose to deliver now. After a small change, say that it waits on `chore/roadmap`, where *Status* already reads it, and deliver when the user says so or when several have gathered. Delivering is the `pr-manager` skill, with the branch and its worktree.

## Report

The milestones with their counts after the change, what changed, the next item with its command (`/yads:feature …`), and whether `chore/roadmap` is delivered or waiting.

## Avoid

- Progress, percentages or estimates written in the file, or dates the user did not give.
- Copying a spec into an item, or one item per backlog feature: then it is only a second backlog.
- Pressing the user to put every feature on the roadmap.

## Docs impact

None.
