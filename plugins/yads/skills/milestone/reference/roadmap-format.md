# Roadmap format

Read by `milestone` before it writes `.project/features/roadmap.md`. `roadmap.sh check` reports what does not follow it.

```markdown
# Roadmap

Indicative plan, changed with `/yads:milestone`. Progress is not written here: `/yads:milestone status` works it out from the backlog.

Goal: small shops sell online without our help, in Italy, on our own servers.
Go-live: M2

## M1 — A shop can publish its catalogue
Outcome: an owner signs up and has a public page within an hour.

- [x] A shop outside the team published its catalogue alone
- [ ] The public page opens in under two seconds on a phone

| Item | What | Type | State | Features | Note |
|---|---|---|---|---|---|
| R1 | Sign-up and shop profile | feature | done | F1, F2 | |
| R2 | Product list with photos | feature | open | | |
| R3 | Domain and DNS | activity | done | | live 2026-12-03 |

## M2 — A customer can pay
Outcome: a real order is paid, and refunded, in production.

- [ ] One real payment and one refund went through

| Item | What | Type | State | Features | Note |
|---|---|---|---|---|---|
| R4 | Checkout | feature | open | | |
| R5 | Contract with the payment provider | activity | blocked | | waits for the bank |

## Later

| Item | What | Type | State | Features | Note |
|---|---|---|---|---|---|
| R6 | Discount codes | feature | open | | asked by two shops |
```

- **Milestone:** `## M<n> — <title>`, in the order of work. `Go-live:` names one of them; those after it are the product's next steps, and the line stays once the product is live. `## Later` has no outcome and no exit criteria.
- **Exit criteria:** `- [ ]` lines, ticked only when the user confirms them.
- **Item:** `R<n>`, one series for the whole file. A new id is the highest in the file plus one; an id is never reused or changed, also when the row moves.
- **Type:** `feature` or `activity`. **State:** `open`, `blocked`, `done` or `dropped`. That a feature is being built is not a state: it is read from the backlog.
- **Features:** only ids that existed before they were linked. A new spec names its item itself (`- roadmap: R4`), and is not repeated here.
- All six cells in every row, a `|` in the text written `\|`. No secrets, prices under negotiation or personal data: name a role, not a person.
- A milestone is reached when each item is `done` or `dropped` and each criterion is ticked. It stays in the file.
