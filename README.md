# YADS

**Yet Another Developers Skillset**: workflow skills and agents for [Claude Code](https://claude.com/claude-code): describe a feature, approve its spec, and
have it built, tested, reviewed and delivered as a pull request, with the project's history kept in the repository.

| Plugin | What it adds |
|---|---|
| `yads` | 31 skills, 11 agents, a guard on Bash commands and checks after edits (only in repositories set up with `/yads:project-init`), and an optional commit check |
| `call-inspector` (optional) | A side pane with the skills, tools and agents the session used, and how full the context is |

## Install

YADS is developed on Linux (WSL included). You need Claude Code, `git`, `bash` (4.4 or newer for the optional commit check;
macOS ships 3.2) and `jq` or `node` (the hooks read their input with it), plus the [GitHub CLI](https://cli.github.com) (`gh`), logged in, for
pull requests and CI.

```bash
claude plugin marketplace add https://github.com/ImmineoII/YADS
claude plugin install yads@yads
claude plugin install call-inspector@yads   # optional
```

| To install it | Do this |
|---|---|
| for yourself, in every project | the commands above |
| for everyone working on one repository | add `--scope project` to `install`, run inside that repository |
| for yourself, in one repository | add `--scope local` to `install`, run inside that repository |
| for one session, to try it | clone this repository, then `claude --plugin-dir <clone>/plugins/yads` |

Update with `claude plugin marketplace update yads`, then `claude plugin update yads@yads`. Remove with
`claude plugin uninstall yads@yads`.

## Set up a repository

Start Claude Code in the repository and run:

```
/yads:project-init
```

It looks at your code, asks what it cannot work out (test commands, branches, CI, docs) and writes the answers to
`.project/`. Turn off what you do not use, such as e2e tests or containers. Run `/yads:project-init check` at any time
to see what is missing.

## How it works

- **Skills** hold the steps and rules for one kind of work, and Claude loads the right one from what you ask.
- **Agents** do contained jobs, such as running tests or reviewing security, and report back.
- **`.project/`** holds what is specific to your repository: `facts/` (commands, branches, rules), `features/` (roadmap,
  backlog and specs) and `memory/` (history, decisions, lessons). Commit it, so that the whole team and every session share it.

## Use it

| You want to | Type |
|---|---|
| Weigh an idea or a problem before deciding | `/yads:refine could users share an invoice with a link?` |
| Plan the way to go-live, and see how far you are | `/yads:milestone`; then `/yads:milestone status`, or `/yads:milestone add invoices before go-live` |
| Define a feature | `/yads:feature users can export their invoices` |
| Build approved features | `/yads:implements F1`, or no id to see what can be built next |
| Fix a bug | `/yads:debug the total is wrong after a refund` |
| Review and deliver a branch | `/yads:pr-manager` |
| Fix a red CI run | `/yads:ci-fix` |
| Prepare a release | `/yads:release` |
| Add a skill this project needs | `/yads:project-skills` with a link, or what it should do; Claude also asks when it notices one is missing |
| Make sure a mistake does not return | `/yads:learn never edit an applied migration`; `/yads:learn list` shows them all |
| Find out what was done, and why | `/yads:memory what did we do about login?` |

A feature usually goes like this (not sure yet that you want it? Start with `/yads:refine <idea>`: it checks whether it is feasible, compares solutions, and goes on to step 1 with the one you approve):

1. `/yads:feature <idea>`: answer its questions and approve the spec. Several can run at once, one terminal each; every spec is reviewed against the backlog before it is queued.
2. `/yads:implements <id>`: it builds, tests and reviews the feature, then opens the pull request.
3. `/yads:release`: it checks what is going out and writes the notes. You merge and deploy.

For smaller work, just ask in your own words. `/yads:implements`, `/yads:release` and `/yads:project-init` start only
when you type them. With `call-inspector` installed, `/calls` opens its pane.

> **Good to know:** `/yads:implements`, `/yads:debug` and `/yads:pr-manager` can push branches and merge pull requests
> into your integration branch once the checks pass. If you want to merge yourself, say so when you start them.

More detail: [yads](plugins/yads/README.md) and [call-inspector](plugins/call-inspector/README.md).

## Contributing

Issues and pull requests are welcome. Before you open a pull request, run the tests: `for t in tests/*.test.sh; do bash "$t"; done`.

## License

[MIT](LICENSE), except the `playwright-cli` skill: it is a copy from
[microsoft/playwright-cli](https://github.com/microsoft/playwright-cli), Copyright (c) Microsoft Corporation, under the
[Apache License 2.0](plugins/yads/skills/playwright-cli/LICENSE).
