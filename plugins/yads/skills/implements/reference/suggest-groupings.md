# Suggest groups (no input, or `all`)

Read by `implements` when it runs with no feature ids, and with `all`. With no ids, do not start work and do not assume `all`.

A **group** is one batch: one or more steps, with **one review**. The user can pick several groups; the run tests, reviews and joins them one after another, each on top of the one before, and delivers them together through **one PR** (`run-branch.md`). Features of different groups are built at the same time when nothing holds them back (`build-ahead.md`). The words *step*, *overlap* and *heavy overlap*, and the rules that order the steps, are in `batch-steps.md`.

1. **Read the queue.** The `todo` rows of `.project/features/backlog.md` and each one's `spec.md` (Goal, Architecture: layers, data-model changes, files named), both from the run base (`SKILL.md`, *The run base*: the fetched `origin/<integration>`, or the branch of an earlier run whose PR waits for CI, where its features are already finished) with `git show`, not from the files of the main checkout, plus the rows and specs that are only on the spec branch (`get git-flow.branch-spec`). Skip `draft`, `blocked`, `in-progress` and `done`, every feature whose own branch, or the batch branch that names it, has an open PR (`gh pr list --state open --json headRefName`), and every feature named in a batch record (`<main checkout>/.project/worktrees/batch-*.md`): that batch is already started, so print it first, with its state and the command that resumes it, and offer it as an option. Skip too the features of a run branch that is not merged (`implement-queue.md`); a held one is offered the same way.
2. **Make the groups**, in the order to run them:
   - at most **5 features** in a group; two large features (many criteria, or several apps each) already make a full one;
   - **a feature goes in the group of its unfinished `todo` dependency**, in a later step, and so does a whole chain (F1 → F2 → F3). This comes before the two rules below. Only when they do not fit in one group does the feature go in a later group, marked "after group <X>";
   - **features that must wait for each other belong together**: a heavy overlap goes in one group when it fits, because those are built one at a time in any case. Groups that share nothing are then built side by side. After that, prefer features of the same app, layer or theme;
   - risky or shared-infrastructure features (CI, environment, bring-up, repository settings, the rules of `/yads:implements` itself) are kept apart from application features;
   - **overlap alone never separates two features**, and neither do two schema changes, which can even share a step;
   - **no `todo` feature is left out in silence:** each one that step 1 did not skip is in a group, or is named below the groups with the reason: a dependency, direct or through other features, that is unfinished and not `todo` (`draft`, `blocked`, being built by another run), or a circle of dependencies. The `todo` rows that step 1 skipped are named there too (open PR, batch already started).

   Then plan the steps of each group (`batch-steps.md`, *Plan the steps*). Order the groups by their dependencies; between groups with none, the one with more features in its first step comes first.
3. **With `all`:** print the groups and build the first one, without asking. The command for the next group is given when the PR opens (`SKILL.md`, Phase D) and again at the end of the report.
4. **With no ids:**
   - No `todo` feature: say that the backlog is empty. One: skip the question and run it.
   - Two or more: print **every group**, say once above them that several can be picked, that each group is reviewed on its own, and that all the picked ones arrive in one PR, with CI only at the end, and mark one as **recommended** with the reason (usually the most value for a review of moderate size). When groups can be built side by side, add one line that names the best set to pick together and what it gives: `A + C + D: 4 features start at once; A alone: 1` (`build-ahead.md`, *Which features are ready*).
   - Then ask which ones to build with one `AskUserQuestion` question with `multiSelect: true`, and build nothing before the answer. Every group is an option, also one that comes after another: its label says so ("C (after A)"). The picker holds 4 options: with more, offer the first 4 in run order and say in the question that the others can be typed by name under "Other". With a single option, the second one is "Nothing now".
   - **A batch already started** (step 1) is the first option and takes one of the 4 places. Picked with other groups, it is resumed first and is the first entry of the queue; when it stays held, the run stops there like for any other group.
   - **A picked group whose "after" group was not picked:** add the missing one before it, and say so in the plan. The label already told the user, so do not ask again.
   - Build the picked groups in run order, whatever the order of the picks (`SKILL.md`, *Several groups in one run*); the other features stay `todo`.

**How a group is printed.** Its own block, never bare ids:
- a heading: its name, "recommended" when it is, and "after group <X>" when one must be built first, with the dependency that decides it (`F5 needs F2`);
- one line per feature: `- F<id> — <title>: <what it does, ≤15 words>`, from the spec's Goal, so the user can pick without opening the specs;
- **steps:** `F1 F2 → F3` and how many are built at once, with the reason for each feature that is not in step 1;
- **why together:** the shared app or theme, or the dependency;
- **overlap:** the files or areas two of them change, or none;
- **schema changes:** how many, and in which database;
- **review:** its size (small, medium or large, from the number of features, criteria and apps) and its risk (sign-in, personal data, migrations, shared infrastructure).

In the option picker, each option's `description` also lists its features as `F<id> <title> — <short description>`, separated by ` | ` on a single line (the picker does not render newlines, so never put line breaks in a `description`).
