# Vendored Assets

All runtime files are committed under this directory and served from `/assets/*`. Tauriel has no runtime npm or CDN dependency.

## HTMX htmax bundle

- Package: `htmx.org`
- Version: `4.0.0-beta4`
- Artifact: `package/dist/htmax.min.js` → `htmax.min.js`
- Bundle contents: htmx plus `hx-sse`, `hx-ws`, `hx-preload`, `hx-browser-indicator`, `hx-download`, `hx-optimistic`, `hx-targets`, and `hx-live`
- License: BSD-0-Clause; vendored at `licenses/htmx-BSD-0-Clause.txt`
- Source tag: <https://github.com/bigskysoftware/htmx/tree/v4.0.0-beta4>
- Package tarball: <https://registry.npmjs.org/htmx.org/-/htmx.org-4.0.0-beta4.tgz>
- Tarball SHA-256: `a93d2112e291fa644f2261731a1c3d17f8bb266324664bd350a758d6ac3a236b`
- Upstream bundle SHA-256: `4b88768dd15b4897c6d0f7370cbed8d1be68d77eac58113efcd9d15497ec17ea`
- Vendored bundle SHA-256: `08bf8ef9c6c683911677455a89cff2b79dc60817d742b016a1e56998cd98799f`
- Local repair: one semicolon is inserted between the upstream `preload` and `browser-indicator` IIFEs; without it, the exact upstream beta artifact throws at load and prevents all following bundled extensions from registering.

Upgrade procedure: framework maintainers may run `npx htmx.org@next upgrade-check` as one-off tooling only; it is never a project or runtime dependency. Download the candidate package tarball directly, verify `package.json` version/license and `build:htmax` extension list, replace only `dist/htmax.min.js` and the license, check whether the documented IIFE repair remains necessary, update both hashes, then rerun component/browser tests.

## Web Awesome Core 3.10.0

- Package: `@awesome.me/webawesome`
- Product/version: Web Awesome Core 3.10.0
- Artifact: public-package `package/dist-cdn/**` runtime subtree → `webawesome/**`
- Entry files: `webawesome/webawesome.loader.js`, `webawesome/styles/webawesome.css`, `webawesome/styles/themes/default.css`
- License: MIT; vendored at `licenses/webawesome-MIT.md`
- Source tag metadata: <https://github.com/shoelace-style/webawesome/blob/v3.10.0/packages/webawesome/package.json>
- Package tarball: <https://registry.npmjs.org/@awesome.me/webawesome/-/webawesome-3.10.0.tgz>
- Tarball SHA-256: `95487f23ce9363fad926e27752b7538349a4f327d546cab130f5178798697796`
- Vendored subtree manifest SHA-256: `f00c406611a1ccca15318113f12c24997ab509965936c364780992755c584f32`
  (476 files, 2.9 MB). Reproduce with:
  `find webawesome -type f | LC_ALL=C sort | xargs shasum -a 256 | shasum -a 256`
- Exclusions: non-runtime `dist-cdn/skills/**` documentation, the optional `styles/themes/awesome.css` theme whose web-font import violates offline operation, and all Web Awesome Pro content. The subtree is further reduced to runtime-loadable files only:
  - TypeScript declarations (`**/*.d.ts`, `types/**`, `internal/**`) — no runtime weight.
  - Editor and docs metadata (`custom-elements.json`, `custom-elements-jsx.d.ts`, `web-types.json`, `vscode.html-custom-data.json`, `llms.txt`).
  - The `react/**` and `ssr/**` framework adapters plus `webawesome.ssr-loader.js`: Tauriel is HTMX-native and renders in Dart, so no page can load them. The `chunks/**` referenced solely by those adapters go with them.
  - Retained: every `.js`/`.css` a page can request, including opt-in surfaces (`translations/**`, `styles/utilities/**`, `utilities/**`, `events/**`) that no entry point imports but an app may load by URL.
- Local offline repair: the default icon resolver returns no URL until an application configures a local `setIconPath`; upstream Font Awesome network fallbacks are removed. Web Awesome's built-in system icons remain bundled for component internals.

Upgrade procedure: download the public Core package tarball directly, confirm exact version and `MIT` in `package.json`, copy `dist-cdn/**`, remove non-runtime `skills/**` documentation and any optional asset with an external runtime import, apply the runtime-only reduction listed under Exclusions, disable remote icon fallbacks, verify no Pro content entered the tree, update hashes, then rerun component/browser tests. Before deleting, confirm no retained `.js`/`.css` references a removed path by module specifier — a bare filename in a string comparison (the base-path autodetector matches `<script src>` suffixes) is not a reference. No package-manager installation step is used.
