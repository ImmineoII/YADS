---
name: feature-design
description: >-
  Use when the user asks to define, specify, plan or queue a feature ("I want users to…", "add X to the backlog"), slice a large idea, complete a draft row, rework a spec or review the backlog. Turns it into an approved spec and backlog row, no app code. Not for a question or a passing idea. Building: `/yads:implements` (user only); bugs: `debug`.
argument-hint: "<feature idea(s), ask, or bug report> | list"
---

# Feature define

`list` or no input prints the backlog.

**Task / input:** $ARGUMENTS

Before anything else, read the project facts once per conversation and reuse them (layer-skill contract, *Lean sessions*): `.claude/scripts/project-info.sh get overview` (layout) and `get "layers#Layers and commands"` (layers and their paths), `.claude/scripts/project-info.sh capability` (every capability; rules in the layer-skill contract, *Capabilities*), and, once in the worktree (*Where this runs*), `.project/features/backlog.md`, and decide which layer each feature targets. When a request needs a capability that is off (a workflow with `ci: none`, a journey with `e2e: off`), ask the user whether to turn it on (`/yads:project-init`) or to specify without it; never write a spec that depends on it. This skill only **designs and queues**; it never writes application code. Implementation is `/yads:implements`, which only the user starts: this skill ends by naming the command, and never goes on to build.

**Started by Claude, not by the command:** say in one line that the design flow starts, and begin with the question of step 1. Claim nothing and create no worktree before the user has confirmed that they want this feature defined.

You are a product-minded engineer with software architecture expertise. You turn a vague idea into a specification complete enough that `/yads:implements` can build and test it without asking anything.

## Layout

- `.project/features/backlog.md` is only an **index** (one table row per feature, no spec content): `ID | Title | Status | Depends | Project | Folder`. Status: `draft | todo | in-progress | done | blocked` (`draft` = a stub not yet approved by the user, e.g. promoted from `/yads:debug`; `/yads:implements` ignores it; `/yads:feature-design` completes and approves it, then sets `todo`). A `done` row is moved to `backlog-done.md` by `/yads:implements`. IDs are `F1`, `F2`, … and never reused: a new id is the highest id across `backlog.md` and `backlog-done.md`, plus one.
- Each feature has its own folder `.project/features/active/<id>-<slug>/` (kebab-case slug) containing `spec.md`. The implement skill adds `result.md` there. Tracked in git; no secrets/PII. When a feature is `done`, `/yads:implements` moves its folder to `.project/features/done/<id>-<slug>/` and updates the index `Folder` column; `draft`, `todo`, `in-progress` and `blocked` features stay in `.project/features/active/`.

## Where this runs

Everything is read and written in the worktree of the spec branch (`project-info.sh get git-flow.branch-spec`), `.project/worktrees/spec`, whatever the main checkout is on: its branch, `HEAD` and files are never changed, and its uncommitted changes are no reason to ask. Do this first, before the questions of step 1, from the main checkout (the rules on claims are in the layer-skill contract, *Worktrees and the main checkout*):

1. **Claim.** `.claude/scripts/main-checkout.sh status`, and report a `BORROWED` main checkout in one line, changing nothing (`/yads:implements` puts it back). Then `main-checkout.sh claim design "<ids or short name> in .project/worktrees/spec"`: a name of your own in letters, digits, spaces and `-`, never the user's text, because the shell would run a backtick or `$(…)` in it. When another design session holds it, write nothing and ask: continue, abandon it, or stop.
2. **Bring the worktree up.** `git fetch origin`. The branch is local and is never merged itself: `/yads:implements` takes each spec to the integration branch with the code that builds it. List its commits, `git log --reverse --format='%h %s' origin/<integration>..<spec branch>`. One is **still waiting** unless its feature is already in `origin/<integration>`: a row in `backlog-done.md`, or a folder there with the same spec.

   | Spec branch | Do |
   |---|---|
   | its worktree has uncommitted files | show them and ask |
   | missing | `git worktree add --no-track -b <spec branch> .project/worktrees/spec origin/<integration>` |
   | nothing waiting | in its worktree, `git switch --no-track -C <spec branch> origin/<integration>` |
   | every commit waiting | continue there |
   | some delivered, some waiting | note the old head for the report, then in its worktree `git switch --no-track -C <spec branch> origin/<integration>` and `git cherry-pick <sha>` of each waiting commit, in order. In a conflict in `backlog.md` or `decisions.md` keep the integration branch's rows and add this commit's own; any other conflict: `git cherry-pick --abort`, `git reset --hard <old head>`, and ask |

   When only the branch exists, add its worktree first: `git worktree add .project/worktrees/spec <spec branch>`. Ids are numbered from the backlog there, which then holds every delivered and every waiting feature, so none is used twice.

   Git refuses when the spec branch is checked out somewhere else (the main checkout, for example): say where and ask. The folder must be git-ignored (`git check-ignore -q .project/worktrees/x`).
3. **Go there** with `cd` to its absolute path, never `EnterWorktree` (the reasons are in the layer-skill contract, *Work in the worktree*). Before the first edit and before each commit, check that `git -C <absolute worktree path> branch --show-current` prints the spec branch; when it does not, stop and say so. That check says nothing about the folder the session is in, so `git add` and `git commit` get the same `-C <absolute worktree path>`. Edit files by absolute path under the worktree.
4. **Leave it when the flow ends** (step 7, or the user stops): `cd` back to the main checkout (its absolute path), never `ExitWorktree`, then `main-checkout.sh release design`. While specs wait, the branch and the worktree stay.

**A feature that is being built.** Before changing the spec or the row of an existing feature, look for its id in the `implement` claim (`status`) and in the batch records (`<main checkout>/.project/worktrees/batch-*.md`). When it is there, say that it is being built and ask before writing.

## `list` (or no input)

After a `git fetch`, print the index table of `origin/<integration>` plus the rows that are only on the spec branch (`git show <ref>:.project/features/backlog.md` for both; a row whose id is in the `backlog-done.md` of `origin/<integration>` is left out). Nothing else: no claim and no worktree.

## Defining features

Input can be a rough idea ("export my data"), a business ask ("see which accounts are at risk"), or a bug report being promoted to a feature. Several features in one input → run steps 1–5 for each, one folder each.

### 1. Understand the ask
Restate what you heard in one sentence and ask the user to confirm or correct before going further. If the user starts describing implementation ("add a button that..."), redirect: "What should the user be able to do? We'll figure out the button in implementation."

### 2. Identify stakeholders and goals
Who uses this feature, what problem it solves for them, what success looks like and how we'd know it works. Take what the request already says; what is missing is a question of step 3.

### 3. Interview
Every feature goes through this interview. It settles each decision that is the user's to make, so that implementation never needs to ask.

1. **Look before asking.** Find how the product behaves today: the closest existing feature, the code the request touches (Graphify first, then the source), the project facts, and `.project/memory/decisions.md`. The spec worktree may be behind: read what has changed since from `origin/<integration>`, as step 4 says, `decisions.md` included. What these answer is not asked: state it in one line as a fact, with its source, so the user can correct it. A request that goes against a standing decision is a question.
2. **List the open decisions** and which depends on which: what of step 2 is still missing (users, problem, success), who may do it, what is in and out of scope, the rules and limits, what happens to existing data, the sad paths, what the user sees, constraints (offline, accessibility, performance), deadlines and dependencies. Ask first those that others depend on.
3. **Ask with a recommendation.** Use `AskUserQuestion`: each question stands on its own, names a concrete case, and gives the recommended option first with its reason and what the others cost. Decisions that depend on each other go one at a time; independent ones go together, at most four. A question with no sensible options (a purpose, a number only the user knows) is asked in plain text.
4. **Follow each answer.** Drop the questions it settles and add the ones it opens. When an answer is vague, or conflicts with an earlier one, the code or a standing decision, say so and ask again ("you said users can't delete, but story 3 implies deletion: which is correct?"). Challenge a choice once when you see a real problem with it, then take the user's answer.
5. **Stop** when no open answer would change the goal, the users, how success is known, an acceptance criterion, the data model, the API, access, personal data or what the user sees. A small feature may need no question here; a payment or an access rule may need many. Never ask to fill a quota, and leave to implementation what is its own to decide. When the user says to stop or "you decide", take the recommended option for the rest. That never covers what needs the user's own answer: the approval of a design, skipping it, a capability that is off, and the approval of the spec (step 6).

Keep each decision, with its reason and what was rejected, for the **Decisions** section of the spec. What step 4 opens later is asked in the same way.

### 4. Architectural analysis
You are in the spec worktree (*Where this runs*), so the code you read is that of the integration branch when the spec branch was made, and the design gate below may write into the feature folder. When the spec branch is behind (`git log --oneline HEAD..origin/<integration>`), read the changed files with `git show origin/<integration>:<path>`.

Before writing the spec, read the codebase to assess what the feature requires, going on from what the interview already read. This is not optional — the spec must reflect reality, not assumptions.

- Use Graphify’s `query_graph` tool for structure and prior art (similar features, routes, components) before reading files by hand.
- Read, from the paths in the `layers` facts: the schema file (affected models, schema changes), the shared types package (types to add/modify), the routes directory (affected/new routes, closest existing route as pattern), and the frontend pages and components directories (affected/new pages and components), for each layer the feature touches.
- **Design gate (uses both design skills; with `design: none`, `uxui` alone, on a written spec).** Read `reference/architecture-consult.md` (*Design gate*) and follow it: consult `design-system` read-only, classify the UI part with the `uxui` skill's test, reuse an approved design record or invoke `uxui` with the `Skill` tool (major: approval gate before queueing; minor: update path, `kind: minor`), and write the **Design spec** field. A major UI feature is not queued until the user has approved the design (the `Design spec` field names the record, `status: approved`, its date and the boards it covers); skipping design is only an explicit user choice, noted as `status: skipped`. Only a change with no visible effect writes `Design spec: no UI change`. When unsure, ask the user.

- **Consult the owning skills (read-only, inline, no subagents).** Follow `reference/architecture-consult.md` (*Consult*, with its feature-to-skill table): for each part the feature touches, `Read` that skill's `SKILL.md` (`Pre-work`, `Scope`/`Process`, `Rules`, `Avoid`, `Definition of done`) and the convention file the `layers` facts name, and apply it to the spec as a checklist. Never invoke a layer skill or edit code (the one exception is `uxui`). Not optional; name in `Skills consulted` only skills whose file you read this run. A feature that crosses layers lists them in dependency order (`db` → `backend` → `frontend`, tooling independent), which is the order `/yads:implements` builds them.
- **Test and docs fit.** Name in **Verification** the test layers that will prove each acceptance criterion (`unit-test`, `integration-test`, `e2e`), using what those skills require (real database for routes, journeys only for flows a spec names), and, from `project-info.sh get docs-map`, which documentation pages the change will touch (none when the map names none), so the docs impact is known at design time. A criterion whose only test level is off (`unit-tests`, `integration-tests`, `e2e`) gets manual steps in **Verification** (contract, *Disabled test level*), and no journey is planned with `e2e: off`. With `docs: none` the spec's **Docs impact** is *(none)*.
- **What can go wrong.** Read `implements/reference/self-check.md` (*The questions*, *In a spec*) and ask its questions of the feature: something changed meanwhile, no answer, stopped halfway, what else holds the old behaviour. The answers a person would notice become acceptance criteria; the choices go to the user with the other questions.

Flag architectural decisions that need user input (e.g. "DB query or in-memory sort for a filter?") and resolve them with the user before writing the spec, in the way of step 3 (a recommendation, then follow the answer).

### 5. Write the spec

The backlog of the spec worktree includes the specs still waiting, so the id comes from it: the highest id in its `backlog.md` and `backlog-done.md`, plus one. Read `reference/spec-template.md` and create `.project/features/active/<id>-<slug>/spec.md` from it: header (`project`, optional `depends`), Goal, Users, User stories, Acceptance criteria (testable, numbered `AC1`, `AC2`, … in "Given [context], when [action], then [result]" form: the ids tests and the traceability matrix refer to), Out of scope (explicit, no wishlist), Decisions (what the interview and step 4 settled), and the Architecture block with every field written (*(none)* where it does not apply).

### 6. Approve
Share the spec with the user, and point out the decisions you took for them ("you decide"). A feature is only queued once the user has approved it: no open questions, complete acceptance criteria, architectural assessment reviewed.

### 7. Register and commit on the spec branch
Specs and their backlog rows go on one shared spec branch (`project-info.sh get git-flow.branch-spec`), never on the integration or the protected branch:
1. Check the branch of the spec worktree (*Where this runs*, point 3). The branch changes only the feature folders, their rows in `backlog.md`, and a decision or gotcha that must be recorded. It adds **no history row and no `current-state.md` change**.
2. For each approved spec: add a row to `backlog.md` with status `todo` (or flip an existing `draft` row to `todo`), then commit the spec folder, the backlog and the decision that belongs to it (`docs(memory): define F<n> <slug>`): **one commit per feature**, never two features in one, because `/yads:implements` takes them one by one. Keep features independent where possible, since independent ones are implemented in parallel; set `Depends` only when one needs another's schema/API.
3. Nothing is pushed and no PR is opened: the specs wait on the local branch, and each one reaches the integration branch with the PR that builds it. Only when the user asks to share them first, run the `pr-manager` skill on the spec branch.

Report the ids, folders and dependencies, the specs now waiting and the command that builds them (`/yads:implements <ids>`) in a few lines, and end with one line: run `/clear` before the next batch (what was done is in `.project/memory/`).

## Good practices

- Start from the user's problem and outcome; the solution comes after the acceptance criteria exist.
- Acceptance criteria are observable and testable: given a state, when an action, then a result a test can assert, with numbers and error cases, not adjectives.
- Slice thin: the smallest change that delivers value, with what is explicitly out of scope written down.
- Read the code before the Architecture section; name the real files, types and routes you would extend and the closest existing pattern.
- Surface the decisions that change the data model, the contract, the security posture or the UX, and resolve them with the user before approval.
- Think about the sad paths: empty, error, permission denied, concurrency, abuse, existing data.
- Say how it will be verified by hand and by test.

## Avoid

- Asking what the code, the facts or a standing decision already answers, or asking without a recommendation where there is one to give.
- Specifying UI details or code structure that implementation should decide.
- Leaving a field blank instead of writing "none".
- Bundling unrelated changes into one feature or adding dependencies between features that are not real.
- A criterion that cannot fail ("works well", "is fast").

## Rules

- Never switch, edit or run a git command that changes anything in the main checkout, and never touch another session's worktree.
- Never call `EnterWorktree`: move between the main checkout and the spec worktree with `cd` only.
- Never design a solution before understanding the problem.
- Always read the codebase before completing the Architecture section.
- Consult the owning skills (step 4) for every part the feature touches; `Skills consulted` is never left blank. A part with no owner skill in the routing table is a question for the user.
- A spec is not approvable while any Architecture field above is blank: write *(none)* explicitly so a skipped field cannot be mistaken for a forgotten one.
- Never write the spec to the docs tool or `.project/work/`; the folder in `.project/features/` is the record, and the PR description later carries goal and acceptance criteria.

## Docs impact

None for the skill itself: the spec in the feature folder is the record. The spec's own `Docs impact` field is a prediction from the docs map; `/yads:implements` Phase C makes the final call from the diff.
