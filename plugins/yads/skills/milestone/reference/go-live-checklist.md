# What is often forgotten before go-live

Read by `milestone`, *Create*, step 3. These are questions, not a list to copy: keep a line only when it applies to this product and the repository or the user does not show that it is done. Group what belongs together into one item. The skill named judges that part (read its `SKILL.md` only when its answer changes the plan).

| Area | Ask |
|---|---|
| **Running it** | Is there a production environment, separate from the test one? Can a deploy be repeated, and undone? (`docker`, `env-config`, `/yads:release`) |
| **Data** | Are there backups, and was one ever restored? Is there real data to import? Is test data kept out of production? (`db`, `seed-data`) |
| **Knowing it broke** | Who is told when it is down or errors rise, and how? Where are the logs? |
| **Security** | Was the whole product reviewed once, not only each change? Are secrets, admin accounts and default passwords settled? Are there limits on sign-in and public endpoints? (`security-reviewer`) |
| **Personal data and law** | Privacy notice, terms, cookies, deleting and exporting an account, agreements with providers; rules of the sector or country. Name what needs a lawyer; do not decide it. (`privacy-review`) |
| **Outside services** | Production accounts, contracts, quotas and keys of every provider. Which need an approval that takes weeks (payments, app stores, email sending, sign-in providers)? |
| **Address and email** | Domain, certificate, redirects; do emails arrive, and not as spam? |
| **First use** | What does a new user see with no data? Sign-up, password recovery, error pages, languages, accessibility, phones. (`uxui`, `frontend`) |
| **Load** | How many users on the first day, and was that tried once? |
| **Money** | Prices, invoices, taxes, refunds; what does it cost to run per month? |
| **People** | Who answers users, and where do they write? Who can fix it at night, or is it agreed that nobody does? |
| **The launch** | Who tries it before everybody else? Who decides to go, and what would stop it? |
