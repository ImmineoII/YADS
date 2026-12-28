# Self-check of a feature

Read by `implements` when the layers of a feature are built and before its tests are completed (Phase A), by the build subagent of a batch for its own feature, and by `feature-design` while the acceptance criteria are written. The questions come from what the reviews of this setup found most often: cases nobody had thought of, so no test covered them and every check was green.

## The questions

1. **What if something changed meanwhile?** A form opened before somebody else saved, a second tab, two requests at once, a double confirm, a waiting change that takes effect in between. The later write must not undo or bring back what it never saw.
2. **What if there is no answer?** A timeout, a service that is down, a command that fails, a value that is missing. "No answer" is a case of its own: never read as "no", "empty", "zero", "closed" or "fine".
3. **What if it stops halfway, and who is told?** What is left after each step that can fail, whether it can be run again, and whether what is said is true ("nothing changed" only when nothing did). No failure leaves a person with a silent page or a waiting button.
4. **What else holds the old behaviour?** Search for the old name, label, address, value and rule: the other apps, mails, translations, e2e locators and seed, a copy of the data (export, deletion, retention, logs), the texts that promise something, and old and new versions running side by side during a deployment.

## In a spec

Ask questions 1 to 3 of every action the feature adds or changes, and question 4 of everything it replaces. An answer that a person would notice becomes an acceptance criterion; one that needs a choice is put to the user with the other questions; what cannot happen here is left out, with no criterion and no note.

## On the code

1. Read the feature's whole diff once, from its base (`git diff <base>...HEAD`, without generated files and lockfiles), with the four questions. Read the code around a change where the answer depends on it. Read what the code does, not what it was meant to do.
2. For each problem, name the sequence of events that makes it happen. With none, it is not a problem: change nothing "to be safe".
3. Fix it through the skill that owns the layer and write the test that fails without the fix, where the test level is on. A build subagent writes the test and does not run it, as for its other tests.
4. A problem whose right answer is a product choice the spec does not make is not decided here: it goes in the report as an open point.
5. Commit the fixes, and report one line: `Self-check: <n> found, <n> fixed`, then one short line per problem. `0 found` is a normal result.

One pass, by whoever built the feature: no subagent, no second round, no full test run. It does not replace the review, and the reviewers are not told what it found.
