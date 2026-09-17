# CSRF Token Mode

Decision date: 2026-07-09

Tauriel v0.1 uses `trellis_shelf` double-submit cookie mode:

- signed cookie: `__csrf`, `HttpOnly`, `SameSite=Strict`, `Path=/`
- template value: `csrfToken`
- rendered browser contract: `<meta name="csrf-token" content="...">`
- mutating request header: `X-CSRF-Token`
- re-sync: reload the page to receive/reuse the cookie and render the matching meta value

## WKWebView verification

An executable macOS WKWebView probe loaded a `127.0.0.1` page that returned an HttpOnly `SameSite=Strict` cookie, then issued a same-origin `fetch()` POST with `credentials: same-origin`. The server observed the cookie and the probe returned `COOKIE_OK`.
The client exits nonzero on a missing cookie, script error, or timeout so the result is machine-checkable.

The probe sources live with `tauriel_core` for reruns. Start the server in one terminal, then compile and run the WKWebView client in another:

```sh
dart run packages/tauriel_core/tool/csrf_cookie_probe_server.dart
xcrun swiftc packages/tauriel_core/tool/wkwebview_cookie_probe.swift -framework Cocoa -framework WebKit -o .agent_temp/wkwebview_cookie_probe
.agent_temp/wkwebview_cookie_probe
```

Header-only mode is therefore not selected. `trellis_shelf 0.11.0` remains the sole owner of token generation, HMAC signing, cookie parsing, and constant-time comparison. Tauriel only adapts the upstream middleware from its four named mutation methods to FR7's complete non-GET/HEAD/OPTIONS method class.
