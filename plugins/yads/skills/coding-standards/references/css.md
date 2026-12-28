# CSS and Tailwind

Styling with utility classes (Tailwind) on top of design tokens; plain CSS only for what utilities cannot express.

## Tokens first

- Colours, fonts, shadows, radii and spacing come from the design tokens (the shared Tailwind preset and the design system); use their classes.
- No raw hex or rgb, no default-palette classes (`text-gray-500`, `bg-blue-600`) and no arbitrary values (`text-[13px]`, `w-[18px]`) in new code. When the design needs a value the tokens lack, the token is requested from `design-system` (or recorded as drift); when a class is already the established stand-in for a missing token (an error or success colour), reuse that exact class for the same role instead of adding another, and say so in the report.
- Tokens are named by role (`muted`, `surface-card`, `action-primary`), never by value (`grey-66`).

## Utilities

- Mobile first: unprefixed classes are the small-screen layout, `sm:`, `md:` and `lg:` add to it. Check both ends.
- States through variants: `hover:`, `focus-visible:` (rings on keyboard focus, not on every click), `disabled:`, `aria-*:` and `data-*:` when the state lives in an attribute, `group-*` and `peer-*` for parent and sibling states.
- Class names appear whole in the source: Tailwind generates only what it finds. Conditional classes switch between complete names (`${active ? 'text-ink' : 'text-muted'}`) or come from a variant map (`const TONE: Record<Tone, string> = { … }`); never `text-${colour}-600`.
- Every folder whose files use classes (shared components included) is a class source Tailwind scans (the config's `content` globs in Tailwind 3, automatic detection plus `@source` for paths outside the app in Tailwind 4), or its classes are not generated.
- A long class list repeated in several places becomes a component or a variant map, not an `@apply` rule; `@apply` only in the global stylesheet, for markup you do not render yourself.
- Keep the class order the neighbouring components use (layout, box, border and background, type, effects, then state and breakpoint variants), so diffs stay readable.

## Layout

- Flexbox for one dimension, grid for two; `gap` rather than margins between siblings.
- No fixed heights on content; text wraps. `min-w-0` on flex children that must truncate; `truncate` or `line-clamp-*` only where the full text is reachable another way.
- Reserve space for images and async content (aspect ratio, skeletons) so nothing shifts when it loads.
- Animations respect `prefers-reduced-motion` (`motion-safe:`, `motion-reduce:`).

## Accessibility

- Never remove a focus outline without a visible replacement (`focus-visible:ring-*`).
- Contrast at least 4.5:1 for text and 3:1 for large text and UI parts; muted text tokens are checked against the background they sit on.
- Visually hidden but announced text uses `sr-only`; `hidden` removes the element for everyone.
- Hit targets at least 24×24 CSS px, 44×44 for primary touch controls.

## Plain CSS

- The global stylesheet holds only the Tailwind layers and what they cannot express (font faces, third-party markup). No CSS modules; no inline `style` unless the value is computed at run time (a progress width, a measured position), and then only that property.
- Custom properties for values set by the framework (font variables) or at run time.
- `/* … */` comments explain a non-obvious override or browser workaround, naming the browser.

## Checklist

- [ ] Only token classes; no new raw colour, default-palette or arbitrary value (or the missing token reported).
- [ ] No class names built by concatenation; variants through a map or whole-name conditionals.
- [ ] Mobile first, checked at mobile and desktop widths, no horizontal scroll.
- [ ] Focus visible, contrast sufficient, motion reduced when asked.
- [ ] No inline style or new stylesheet without a run-time reason.
