# Visual direction

Read by `uxui` for a major change, before the spec. It decides how much of the look is open, then how to choose it.

| Situation | What is open |
|---|---|
| No design system yet, a rebrand, or the user asks for a new look | Everything: palette, typefaces, type scale, layout, principles. They become the first tokens and rules of the design system |
| A landing or marketing page of a product that has a design system | Composition, imagery, headline treatment and motion. Existing tokens and brand rules stay, unless the user asks to change them |
| Any other page or component of an established product | Nothing new: use the tokens and components as they are, and apply only *Avoid the defaults* and the critique to hierarchy, layout and copy |

## Choose it (first two rows)

1. **Load the helper if the session lists it:** the `frontend-design` skill (`frontend-design:frontend-design` when installed as a plugin), with `Skill`. Take from it the plan (colour, type, layout, principles), the review of that plan against the brief, and the self-critique. Not listed: go on with this file alone, without asking to install it.
2. **`uxui` wins where they differ.** Do not follow the helper into writing application code: its result is the spec, the tokens and the boards (with `design: none`, the written spec alone). What the table keeps closed stays closed, its questions to the client are asked in step 1 of the process, and the approval gate still applies.
3. **Write the direction** at the top of the spec, in at most ten lines: the subject and audience it comes from, palette, type, layout idea, and the one element that makes it memorable. The user approves it with the rest.

## Avoid the defaults

The user's words and the existing design system always come first. Where they leave a choice free:

- Take it from the product's subject, audience and real content. If the same design would suit any other product, revise that part.
- Do not reach for the usual generated look: identical rounded cards with the same soft shadow, gradient decoration, an all-caps label above every heading, numbered markers on things that are not a sequence, a fade-in on every section.
- Be bold in one place and keep the rest quiet. Before publishing, look at the rendered board and remove what does not serve the page.
