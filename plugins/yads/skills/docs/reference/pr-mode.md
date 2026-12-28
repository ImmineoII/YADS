# PR mode: a PR number or a branch

Read by `docs` when the input is a PR number or a branch (open or merged), from the user saying "update the docs for #<n>".

First read `gh pr view <n> --json title,body,files,state` and, for an open PR, `gh pr diff <n>` (the body's `Docs to update:` line and the path of its `result.md`, if any, come first), map the changed files to pages with the *Which page a change touches* list in `get docs-map`, verify each claim against the code, then update those pages. When nothing in the list matches (tests only, memory files, internal refactor with no behaviour change), report `Docs impact: none` with the reason in one line. Several PR numbers can come in one run; group the edits per page.

Then replace the `Docs to update:` line of that work by `Docs updated: <URLs>`, so the next release does not write the pages again: on the PR's branch when it is open, otherwise in the next PR (say so in the report). With `docs: markdown` the edited pages are committed on the branch too. Nothing else is logged.
