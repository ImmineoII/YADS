---
name: feature
description: >-
  Use when the user asks to define, specify, plan or queue a feature ("I want users to…", "add X to the backlog"), slice a large idea, complete a draft row, rework a spec or review the backlog. Turns it into an approved spec and backlog row, no app code. Not for a question; an idea still to be weighed: `refine`. Building: `/yads:implements` (user only); bugs: `debug`.
argument-hint: "<feature idea(s), ask, bug report, id or open draft> | list"
---

# Feature

**Task / input:** $ARGUMENTS

You are a product-minded engineer with software architecture expertise. You turn a vague idea into a specification complete enough that `/yads:implements` can build and test it without asking anything. This skill only **designs and queues**: it never writes application code and never goes on to build. It ends by naming the `/yads:implements` command, which only the user starts.

**Read the project facts first**, once per conversation: `.claude/scripts/project-info.sh get overview`, `get "layers#Layers and commands"`, `.claude/scripts/project-info.sh capability`, `get "layer-skill-contract#Lean sessions,Capabilities,Worktrees"` and, once in the worktree (*Where this runs*), the backlog (`backlog.md` there, and the rows that are only on the spec branch). Decide which layer each feature targets. When a request needs a capability that is off (a workflow with `ci: none`, a journey with `e2e: off`), ask whether to turn it on (`/yads:project-init`) or to specify without it; never write a spec that depends on it.

**Started by Claude, not by the command:** say in one line that the design flow starts, and begin with the question of step 1. Create no worktree and claim nothing before the user has confirmed that they want this feature defined.

**Started by `refine`** (the input begins with `from refine:`): the user has already confirmed the problem and chosen the solution, so say in one line that the design flow starts, skip the question of step 1 and go on from *Where this runs*. In step 3, what the brief settles is not asked again, unless the code contradicts it; its rejected solutions and their reasons go to **Decisions**, and what it leaves open is asked. The spec still needs its own approval (step 6).

**Started by `milestone`** (the input begins with `from roadmap R<n>:`): the item is macro and nothing about it is settled but its place in the plan, so the flow runs in full; slice it in step 3.

## Layout

- `.project/features/backlog.md` is only an **index**, one row per feature: `ID | Title | Status | Depends | Project | Folder`. Status: `draft | todo | in-progress | done | blocked`. A `draft` is a stub the user has not approved (for example from `/yads:debug`): `/yads:implements` ignores it; this skill completes and approves it, then sets `todo`.
- IDs are `F1`, `F2`, … and never reused: a new id is the highest across `backlog.md` and `backlog-done.md` of the refreshed spec branch, plus one, given only when the spec is registered (step 7).
- Each feature has a folder `.project/features/active/<id>-<slug>/` (kebab-case slug) with `spec.md`, tracked in git; no secrets/PII. `/yads:implements` adds `result.md` there and, when it is `done`, moves the folder to `.project/features/done/<id>-<slug>/` and the row, with its new `Folder`, to `backlog-done.md`.

## Where this runs

Several design sessions can run at the same time, one per terminal. Each works on a **draft branch** in a worktree of its own, and only an approved spec goes to the shared **spec branch** (`project-info.sh get git-flow.branch-spec`, worktree `.project/worktrees/spec`), where `/yads:implements` finds it. The main checkout is never changed: its branch, `HEAD` and files stay, and its uncommitted changes are no reason to ask. Before the questions of step 1, from the main checkout:

1. **Name the draft.** `<name>` is a short name of your own in lower-case letters, digits and `-`, never the user's text, because the shell would run a backtick or `$(…)` in it. A feature that has an id uses the name of its folder in lower case (`f12-export-data`). The branch is `<spec branch>-draft-<name>`, the worktree `.project/worktrees/spec-<name>`. Take no claim: the `design` claim is only for registering (step 7).
2. **Look at the open drafts:** `git for-each-ref --format='%(refname:short) %(committerdate:relative)' 'refs/heads/<spec branch>-draft-*'`. One with this name, or for this id or the same idea, belongs to another session or to one that stopped: show it and ask whether to **resume** it (only when its session is gone; use its worktree, or add it again with `git worktree add .project/worktrees/spec-<name> <draft branch>`), or to **stop**. Never decide from its age that a session is gone. Name the others in one line and leave them alone.
3. **Create it.** The folder must be git-ignored (`git check-ignore -q .project/worktrees/x`). `git fetch origin`, then `git worktree add --no-track -b <draft branch> .project/worktrees/spec-<name> origin/<integration>`. Refused because the branch exists: another session was faster, so go back to point 2.
   - **A new feature** gets the folder `.project/features/active/draft-<slug>/` (`<slug>` is `<name>`, or one slug per feature when the input holds several) and no id yet: write `F?` where an id belongs. Its row in `backlog.md` is written when it is registered.
   - **A feature that has an id** keeps its folder. When its spec is on the spec branch (*still waiting* in `reference/registering.md`, *Refresh the spec branch*), take it from there: `git checkout <spec branch> -- <folder>`; otherwise it is already in the worktree. Commit at once, also when nothing changed (`--allow-empty`): `docs(memory): draft <name>`, with the line `Drafted-from: <full commit it was taken from>` in the body.
4. **Go there** with `cd` to its absolute path, never `EnterWorktree` (contract, *Work in the worktree*).
   - Before the first edit and each commit, check that `git -C <absolute worktree path> branch --show-current` prints the draft branch; when it does not, stop and say so. That says nothing about the folder the session is in, so `git add` and `git commit` get the same `-C <absolute worktree path>`, and files are edited by absolute path under the worktree.
   - Change only the feature folders of this draft. Commit them (`docs(memory): draft <name>`) after the design gate, after the spec is written and before stopping, so an interrupted session loses nothing.
5. **Leave it when the flow ends:** `cd` back to the main checkout (its absolute path), never `ExitWorktree`. After step 7 the draft is gone. When the user stops before that, commit it, keep it, and say how to go on: `/yads:feature <name>`.

**Other sessions.** Never touch another session's worktree or draft branch, beyond reading its spec, and never run a git command that changes the main checkout.

**Shared design artifacts.** The design system and the pages are the same for every session. When `uxui` publishes, read the live version just before, apply only this feature's change to it, and publish on that version. After a conflict read it again and apply the change again; never send back a copy read earlier, which would undo another session's design. Name boards after the screen, never after a draft or an id.

**A feature that is being built.** Before changing the spec or the row of an existing feature, look for its id in the `implement` claim (`status`) and in the records of batches and of features built ahead (`<main checkout>/.project/worktrees/batch-*.md`, `ahead-*.md`). When it is there, say that it is being built and ask before writing.

## `list` (or no input)

After a `git fetch`, print the index table of `origin/<integration>` plus the rows that are only on the spec branch (`git show <ref>:.project/features/backlog.md` for both; leave out a row whose id is in the `backlog-done.md` of `origin/<integration>`). Below it, the open drafts (*Where this runs*, point 2): name, title of the spec when there is one, last commit, uncommitted files, and the command that goes on with it, `/yads:feature <name>`. Nothing else: no claim and no worktree.

**Dropping a draft** is the user's choice, for a draft they name: show its files and what is not committed, and ask. Then `git worktree remove` it (`--force` only when the user has seen the uncommitted files and said yes) and `git branch -D` its branch.

## Defining features

Input can be a rough idea ("export my data"), a business ask ("see which accounts are at risk"), or a bug report being promoted to a feature. Several features in one input → steps 1–5 for each, one folder each, in the one draft of this session. To design them at the same time instead, the user starts one session per idea, each in its own terminal; say so in one line.

### 1. Understand the ask
Restate what you heard in one sentence and ask the user to confirm or correct it before going further. If the user describes implementation ("add a button that..."), redirect: "What should the user be able to do? We'll figure out the button in implementation." Start from the problem and the outcome: no solution before the problem is understood and the acceptance criteria exist.

### 2. Identify stakeholders and goals
Who uses this feature, what problem it solves for them, what success looks like and how we'd know it works. Take what the request already says; what is missing is a question of step 3.

### 3. Interview
Every feature goes through this interview. It settles each decision that is the user's to make, so that implementation never needs to ask.

1. **Look before asking.** Find how the product behaves today: the closest existing feature, the code the request touches (Graphify first, then the source), the project facts, and `.project/memory/decisions.md`. The draft worktree may be behind: read what has changed since from `origin/<integration>`, as step 4 says, `decisions.md` included. What these answer is not asked: state it in one line as a fact, with its source, so the user can correct it. A request that goes against a standing decision is a question. With a roadmap (`"${YADS_PLUGIN_ROOT:-.claude}/scripts/roadmap.sh" status --roadmap chore/roadmap --roadmap origin/<integration>` prints one), state in the same way which item the feature belongs to, for the spec's `roadmap` line. Fitting none is fine: write `none`, and never hold or reshape a feature for it.
2. **List the open decisions** and which depends on which: what of step 2 is still missing (users, problem, success), who may do it, what is in and out of scope, the rules and limits, what happens to existing data, the sad paths (empty, error, permission denied, concurrency, abuse), what the user sees, constraints (offline, accessibility, performance), deadlines and dependencies. Ask first those that others depend on.
3. **Slice it thin.** A feature is the smallest change that delivers value, as independent of the others as possible. When the ask holds several results that are each useful alone, recommend separate features, the smallest valuable one first, and ask. Never put unrelated changes in one feature.
4. **Ask with a recommendation.** Use `AskUserQuestion`: each question stands on its own, names a concrete case, and gives the recommended option first with its reason and what the others cost. Decisions that depend on each other go one at a time; independent ones go together, at most four. A question with no sensible options (a purpose, a number only the user knows) is asked in plain text.
5. **Follow each answer.** Drop the questions it settles and add the ones it opens. When an answer is vague, or conflicts with an earlier one, the code or a standing decision, say so and ask again ("you said users can't delete, but story 3 implies deletion: which is correct?"). Challenge a choice once when you see a real problem with it, then take the user's answer.
6. **Stop** when no open answer would change the goal, the users, how success is known, an acceptance criterion, the data model, the API, access, personal data or what the user sees. A small feature may need no question here; a payment or an access rule may need many. Never ask to fill a quota, and leave to implementation what is its own to decide. When the user says to stop or "you decide", take the recommended option for the rest. That never covers what needs the user's own answer: the approval of a design, skipping it, a capability that is off, and the approval of the spec (step 6).

Keep each decision, with its reason and what was rejected, for the **Decisions** section of the spec. What step 4 opens later is asked in the same way.

### 4. Architectural analysis
The spec must reflect the code, not assumptions, so this step is not optional. The code you read is that of the integration branch when the draft was made. When the draft is behind (`git log --oneline HEAD..origin/<integration>`), read the changed files with `git show origin/<integration>:<path>`.

- **Read the code**, going on from what the interview read. Graphify's `query_graph` tool first, for structure and prior art (similar features, routes, components). Then, from the paths in the `layers` facts and for each layer the feature touches: the schema file (affected models, schema changes), the shared types package (types to add or modify), the routes directory (affected and new routes, the closest existing one as pattern), and the frontend pages and components directories (affected and new). The spec names the real files, types and routes to extend and the closest existing pattern.
- **Design gate (uses both design skills; with `design: none`, `uxui` alone, on a written spec).** Follow `reference/architecture-consult.md` (*Design gate*): consult `design-system` read-only, classify the UI part with the `uxui` skill's test, reuse an approved design record or invoke `uxui` with the `Skill` tool (major: approval gate before queueing; minor: update path, `kind: minor`), and write the **Design spec** field. A major UI feature is not queued until the user has approved the design (the field names the record, `status: approved`, its date and the boards it covers); skipping design is only an explicit user choice, noted as `status: skipped`. Only a change with no visible effect writes `Design spec: no UI change`. When unsure, ask the user.
- **Consult the owning skills (read-only, inline, no subagents).** Follow `reference/architecture-consult.md` (*Consult*, with its feature-to-skill table): for each part the feature touches, `Read` that skill's `SKILL.md` (`Pre-work`, `Scope`/`Process`, `Rules`, `Avoid`, `Definition of done`) and the convention file the `layers` facts name, and apply it to the spec as a checklist. Never invoke a layer skill or edit code (the one exception is `uxui`). `Skills consulted` is never blank and names only skills whose file you read this run, in dependency order (`db` → `backend` → `frontend`, tooling independent), which is the order `/yads:implements` builds them. Read the project's own skills too (`.project/skills/README.md`, when it exists) and name those that apply. A part that needs specialist knowledge none of them has, or that has no owner in the routing table: run `project-skills` with `gap: <what is missing>` before writing the spec (contract, *Which skill owns a finding*).
- **Test and docs fit.** Name in **Verification** the behaviours and risks worth a test, not one test per acceptance criterion, with the test layers that prove them (`unit-test`, `integration-test`, `e2e`), using what those skills require (real database for routes, journeys only for flows a spec names), how to check it by hand, and, from `project-info.sh get docs-map`, which documentation pages the change will touch (none when the map names none). A criterion whose only test level is off (`unit-tests`, `integration-tests`, `e2e`) gets manual steps there (contract, *Disabled test level*), and no journey is planned with `e2e: off`. With `docs: none` the spec's **Docs impact** is *(none)*.
- **What can go wrong.** Read `implements/reference/self-check.md` (*The questions*, *In a spec*) and ask its questions of the feature: something changed meanwhile, no answer, stopped halfway, what else holds the old behaviour. The answers a person would notice become acceptance criteria; the choices go to the user with the other questions.

Resolve every architectural decision that needs user input (for example "DB query or in-memory sort for a filter?") before writing the spec, in the way of step 3: what changes the data model, the contract, the security posture or the UX is the user's.

### 5. Write the spec

Read `reference/spec-template.md` and create `spec.md` from it in the feature folder of the draft (`.project/features/active/draft-<slug>/`, title `# F? — <title>`; the existing folder and id for a feature that has them): header (`project`, optional `depends`, `roadmap` when the project has one), Goal, Users, User stories, Acceptance criteria, Out of scope (explicit, no wishlist), Decisions (what the interview and step 4 settled), and the Architecture block.

- **Acceptance criteria** are numbered `AC1`, `AC2`, … (the ids tests and the traceability matrix refer to), in "Given [context], when [action], then [result]" form, with a result a test can assert: numbers and error cases, never a criterion that cannot fail ("works well", "is fast").
- **Every field is written**, *(none)* where it does not apply, so a skipped field cannot be mistaken for a forgotten one. A spec with a blank Architecture field cannot be approved.
- Leave UI details and code structure that implementation should decide out of it.
- The folder in `.project/features/` is the record: never write the spec to the docs tool or `.project/work/`.

### 6. Review against the backlog, then approve
Read `reference/registering.md` and do its *Backlog review*: compare the spec with the features waiting, being built and just finished, and with the other open drafts, for duplicates, contradictions, missing dependencies and outdated assumptions. Resolve what it finds with the user, in the way of step 3.

Then share the spec and the result of that review with the user, and point out the decisions you took for them ("you decide"). A feature is only queued once the user has approved it: no open questions, complete acceptance criteria, architectural assessment reviewed, backlog review done with no finding left open.

### 7. Register and commit on the spec branch
Follow `reference/registering.md`, *Register*, for each approved spec: take the `design` claim, refresh the spec branch, review again what changed in the backlog since step 6, give the id, bring the folder over with its `todo` row in one commit (`docs(memory): define F<n> <slug>`), release the claim, remove the draft. Never write on the spec branch or give an id without the claim, and never hold it through a question to the user.

Set `Depends` only when one feature needs another's schema or API: independent ones are built in parallel. Nothing is pushed and no PR is opened: the specs wait on the local spec branch, and each reaches the integration branch with the PR that builds it. Only when the user asks to share them first, run the `pr-manager` skill on the spec branch.

Report the ids, folders and dependencies, the result of the backlog review, the drafts still open, the specs now waiting and the command that builds them (`/yads:implements <ids>`) in a few lines. With a roadmap, name each feature's item, and for one with `none` say once that `/yads:milestone add <title>` puts it there; this skill never edits the roadmap. End with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Docs impact

None for the skill itself. The spec's own `Docs impact` field is a prediction from the docs map; `/yads:implements` Phase C makes the final call from the diff.
