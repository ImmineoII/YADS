# Model routing

Read at each subagent spawn by the `call-inspector` plugin, when it is installed, and with `.claude/scripts/project-info.sh get model-routing`. Edit a row and the next spawn uses it; no restart. A row without a prefix also covers the `yads` plugin's agent of that name (`ci-triage` covers `yads:ci-triage`); a `yads:` row with a value wins over it.

- Model: `default`, `haiku`, `sonnet`, `opus` or `fable`.
- Effort: `default`, `low`, `medium`, `high`, `xhigh` or `max`.
- `default` leaves that field to the agent's own file (the `yads` agents name a model there, the same as in this table), else to the session. Without `call-inspector` only the agent files count. A spawn that already names a model or an effort keeps it; forks, teammates and workflow agents are never changed. An unknown value ignores its row and shows one notice per session.

| Agent type              | Model   | Effort  |
| ----------------------- | ------- | ------- |
| ci-triage               | haiku   | medium  |
| contract-reviewer       | sonnet  | medium  |
| docs-writer             | sonnet  | medium  |
| e2e-test-writer         | sonnet  | medium  |
| fullstack               | sonnet  | default |
| integration-test-writer | sonnet  | medium  |
| mod-author              | sonnet  | medium  |
| privacy-review          | sonnet  | medium  |
| security-reviewer       | sonnet  | medium  |
| test-runner             | haiku   | medium  |
| tooling                 | sonnet  | medium  |
| general-purpose         | default | default |
| Explore                 | haiku   | medium  |
| Plan                    | default | default |
| claude-code-guide       | haiku   | medium  |
