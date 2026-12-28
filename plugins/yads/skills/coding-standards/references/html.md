# HTML: markup and accessibility

Markup in JSX or in a preview page: semantics, forms, interaction, content and metadata. The right element brings focus, keyboard and screen-reader behaviour for free.

## Structure

- The element says what the thing is: `button` for actions, `a` (or the framework's `Link`) for navigation, `ul`/`ol` for lists, `table` with `th` and `scope` for tabular data, `nav`, `main`, `header`, `footer`, `section` with a heading, `dialog` for modals. A `div` with `onClick` is a bug.
- One `h1` per page and headings in order without skipping levels; the level follows the structure, the size comes from classes.
- One `main` per page; several `nav`s each get an `aria-label`.
- Every `button` has an explicit `type`: `button`, or `submit` inside a form (the default `submit` sends forms by accident).

## Forms

- Every control has a visible `label` tied with `htmlFor`/`id` or by wrapping; a placeholder is not a label.
- A field in error gets `aria-invalid="true"` and its message tied with `aria-describedby`; hints are tied the same way; a form-level error is announced (`role="alert"`).
- The right `type` (`email`, `tel`, `number`, `search`, `password`), `autoComplete` tokens (`email`, `current-password`, `new-password`, `one-time-code`), `inputMode="numeric"` for codes, and a `name` on each control.
- Related controls (radio groups, chips) sit in a `fieldset` with a `legend`; required fields are marked visibly and with `required` or `aria-required`.

## Interaction

- Everything clickable can be reached and used with the keyboard, in a logical order; focus is always visible; no positive `tabIndex`.
- A modal moves focus inside when it opens, keeps it there, closes on Escape and returns focus to the control that opened it; the page behind is inert.
- Custom widgets (combobox, tabs, menu, toggle, slider) follow the WAI-ARIA authoring practices: the role, the state attributes (`aria-expanded`, `aria-selected`, `aria-checked`, `aria-pressed`) and the expected keys. A native element (`select`, `details`, a styled checkbox) beats a custom one.
- Messages that appear without focus (saved, copied, result counts) go in a polite live region (`role="status"` or `aria-live="polite"`); blocking errors use `role="alert"`.
- No ARIA beats wrong ARIA: no role on an element that already has its semantics, never `aria-hidden` on something focusable, no `aria-label` on an element that has no role.

## Content

- Meaningful images get an `alt` saying what matters in context; decorative ones get `alt=""`. An icon-only button gets its name on the button (`aria-label` or visually hidden text), and the icon `aria-hidden="true"`.
- Link text says where it goes ("Invoices of <customer name>", not "click here"); a link that opens a new tab says so and carries `rel="noopener noreferrer"`.
- The document's `lang` matches the locale; a passage in another language carries its own `lang`.
- Text alternatives and labels are translated like any other copy.

## Document and safety

- Each page sets its title and description; private, transactional and status pages are marked `noindex`.
- Structured data (`application/ld+json`) is serialized from an object with every `<` escaped as `\u003c` (so a value containing `</script>` cannot close the tag), never assembled from strings.
- HTML from users is never injected (`dangerouslySetInnerHTML`, `innerHTML`): render text and let the framework escape it.

## Comments

- Markup rarely needs comments; label a region only when its condition or purpose is not visible from the code around it.

## Checklist

- [ ] Native elements for actions, navigation, lists, tables and landmarks; a `type` on every button.
- [ ] Every control labelled; errors tied to their field and announced.
- [ ] Keyboard path works (Tab order, Enter and Space, Escape), focus visible and managed in dialogs.
- [ ] Images and icon buttons have the right text alternative; heading levels in order.
- [ ] No HTML injected from input; title, description and indexing set for a new page.
