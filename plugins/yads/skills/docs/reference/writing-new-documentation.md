# Writing new documentation

Read by `docs` when the task is a new page rather than an update.

1. Read the relevant code or agent output to understand what you're documenting. For "how does X work" within this repo, start with Graphify’s `query_graph` tool naming the symbols or directory instead of grepping blind.
2. Draft the document in the correct area.
3. When `docs-map` has *Rules for every page*, they win over the structure below. Otherwise structure it for a developer who is new to this part of the system:
   - Start with a one-paragraph "what is this and why does it exist"
   - Then the detail
   - End with "common mistakes" or "when to use this vs X" if applicable
4. For a new page requested directly by the user, share a preview of the structure first; for updates driven by a `Docs impact:` line or an orchestrator, skip the preview.
5. Create the page and return the URL.
