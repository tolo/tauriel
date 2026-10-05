# Web Development Guidelines

These guidelines apply to Tauriel's web layer (HTML templates, CSS, JS served via Shelf to the webview).

## HTML and Semantics

- **Use semantic HTML** with appropriate HTML5 elements
- **Separation of concerns:** Keep content (HTML), presentation (CSS), and behavior (JS) separate
- Write clean, standards-compliant markup

## CSS and Styling

- **Keep styles in CSS:** External stylesheets, not inline
- **Modern layout:** Flexbox and Grid
- **CSS custom properties** for theming (dark/light mode)
- **Accessible design:** Color contrast, relative units

## JavaScript and Behavior

- **Minimal JS** — HTMX handles most interactivity
- **Unobtrusive scripting:** Keep JS separate from HTML
- **Use modern JS features** (ES6+)
- **Efficient DOM interaction:** Cache elements, batch updates

## HTMX Patterns

- Use `hx-post`/`hx-get` for user actions → server responses
- Use SSE (htmx 4 `hx-sse:connect="/events"`) for server → client push; prefer `app.refresh()` over per-event swap wiring. htmx 2's `sse-connect`/`sse-swap` and `hx-ext` do not apply
- Return HTML fragments from command handlers, not full pages
- Use `hx-target` and `hx-swap` for precise DOM updates

## Security

- **Bind only to 127.0.0.1** — never expose to network
- **Validate and sanitize inputs** in command handlers
- **Auto-escape HTML** in template output: Trellis `tl:text` escapes; `tl:utext` is raw, so only for trusted HTML
- **Never commit API keys or credentials**

## Performance

- **Vendor assets locally** — no CDN dependencies
- **Minimize JS payload** — HTMX 4 + Web Awesome Core are the baseline
- SSE is sufficient for 95% of desktop app use cases
