# Design check (once per feature, before the `frontend` layer)

Read by `implements` when the spec has a UI change. This is where `implements` leverages the `uxui` and `design-system` skills.

**With `design: none`** (`project-info.sh capability design`) the approved written `uxui` spec is enough to build from: no artifact is read or checked, `design-system` is not run, and the "mock shows the old look" rule and the *After the layer is built* steps below do not apply. A major change still needs its record `status: approved` (the `uxui` approval gate runs on the written spec) and a minor one its short record; then go to `frontend`.

The spec's *Design spec* field and the design record it names (`uxui.md`, whose header gives `status`, `approved` date and `covers`; format in the `uxui` skill) are the single source of whether design is done.

- (a) Record `status: approved` (major) or `updated` (minor) and `covers` the spec's UI changes, and the artifacts show it → go straight to the `frontend` skill and pass it the record path; do **not** call `uxui` again, the work was designed already (by `/yads:feature-design` or an earlier run).
- (b) A minor change with no record yet (`Design spec: minor, …`) → run `uxui` in its update path first (no approval question) so the mock is edited before the code is, then `frontend`. Only `no UI change` skips `uxui`.
- (c) The spec makes a **major** UI change (new page or route, new reusable component or pattern, redesigned layout or flow, multi-step flow, or a design-system change such as a token, variant or global style rule; the `uxui` skill's test) and there is no approved record, or it does not cover part of the change → mark the feature `blocked` (reason: no approved design) or run `uxui` for just the missing part when the user agrees (its approval gate asks the user), then continue.
- (d) `status: skipped` → ask the user whether to design it now or build to the written spec, and build only after that answer: pass it to `frontend`, which would ask again without it. With no answer the feature is `blocked` (reason: design skipped, not confirmed).

Never build UI from memory or from a local mockup file; none exist, and no UI change, however small, is done while the mock still shows the old look. The `frontend` skill repeats this check itself, so a stale or missing record never slips through, and a record it can already see approved costs no second design run.

After the layer is built (its states are checked in the browser on the borrowed main checkout, `frontend` step 5):
- if `frontend` reports an accepted deviation from the design, run `uxui` on the same record to bring the design system and pages artifacts back in step before the feature is `done`;
- if `frontend` reports a token or component missing in the code's token source, or drift between the code and the design system, run the `design-system` skill on it (record the token or component, or list the drift with its reason) and carry its follow-ups into `result.md`;
- pass the layer skill the line "do not edit the artifacts yourself".
