# Research: Dart Thymeleaf Library Design

## 1. Thymeleaf Core Analysis — The 80/20

Thymeleaf's power comes from processing `th:*` attributes on otherwise-valid HTML. The browser ignores unknown namespaced attributes, so templates render as usable HTML prototypes without a server.

### High-impact features (must-have for v0.1)

| Feature | Attribute | Value |
|---|---|---|
| Text substitution | `th:text` | Escape & replace element text |
| Raw HTML injection | `th:utext` | Unescaped HTML in element body |
| Conditional show/hide | `th:if` / `th:unless` | Remove element from DOM if falsy |
| Loops | `th:each` | Repeat element for each item in collection |
| Fragment definition | `th:fragment` | Mark reusable section |
| Fragment include | `th:insert` / `th:replace` | Embed fragments (insert=keep host tag, replace=swap host tag) |
| Attribute setting | `th:attr` / `th:href` / `th:src` / `th:value` / `th:class` | Set any attribute dynamically |
| URL expressions | `@{/path(param=${val})}` | Context-aware URL building |
| Local variables | `th:with` | Bind variables for a subtree |

### Medium-impact (v0.2)

- `th:switch` / `th:case` — multi-branch conditionals
- `th:classappend` — add classes without replacing existing
- `th:remove` — remove elements/attributes from output
- `th:object` / `*{field}` — selection variable expressions
- `th:inline` — inline expressions in text/script
- Fragment parameters — `th:fragment="name(arg1, arg2)"`
- i18n `#{key}` expressions — skip unless there's explicit demand

### Expression types (core)

- `${expr}` — variable from context (dot-notation, map access, method calls)
- `@{/path(p=${v})}` — URL with optional query params
- `'literal strings'` — string literals
- `${cond} ? 'then' : 'else'` — Elvis/ternary
- `${val} ?: 'default'` — null-coalescing
- Arithmetic: `+ - * / %`
- Comparison: `== != < > <= >=`
- Boolean: `and or not`

### What makes th:each impactful
Status variable access: `th:each="item,stat : ${items}"` gives `stat.index`, `stat.count`, `stat.first`, `stat.last`, `stat.odd`, `stat.even` — this pattern is extremely common in HTMX-driven list rendering.

---

## 2. Existing Dart HTML Parsing Libraries

### `package:html` (v0.15.6, tools.dart.dev)
**Best fit for this library.** HTML5-compliant parser (Dart port of Python html5lib).

Key API:
```dart
import 'package:html/parser.dart';
import 'package:html/dom.dart';

Document doc = parse('<div th:text="${name}">placeholder</div>');
DocumentFragment frag = parseFragment('<span th:text="${x}">x</span>');

// DOM traversal
Element el = doc.querySelector('div')!;
List<Element> els = doc.querySelectorAll('[th\\:text]');  // attribute selector

// Attributes
el.attributes['href'] = '/new-url';
el.attributes.remove('th:text');
String? val = el.attributes['th:text'];

// Content
el.text = 'new text';           // text node
el.innerHtml = '<b>bold</b>';   // raw HTML
el.outerHtml;                   // serialize

// Tree manipulation
el.remove();                    // remove from parent
el.replaceWith(other);          // replace in parent
el.append(child);               // add child node
el.nodes.clear();               // empty children
el.parent!.nodes.replaceRange(idx, idx+1, [replacement]);
```

**Strengths:**
- Standards-compliant HTML5 parsing (handles malformed HTML gracefully)
- DOM API mirrors `dart:html` (familiar to Flutter/web devs)
- `querySelector`/`querySelectorAll` with CSS selectors
- Handles `th:` attributes as regular attributes (no special treatment)
- Stable, maintained by Dart team

**Limitation:** Attribute selectors with `:` in the name need backslash escaping in CSS selectors: `[th\\:text]`. This is valid but requires care.

### `package:xml` (v6.x)
XML-first, stricter parser. Would require valid XHTML input. Less suited to real-world HTML templates.

### Verdict
**Use `package:html`** as the sole parsing dependency. It handles real-world HTML, has a comfortable DOM API, and is maintained by the Dart team.

---

## 3. Dart-Idiomatic API Design

### Package name
**`leafy`** — short, memorable, hints at templates/leaves/fragments. Alternatives: `thymeleaf_dart` (too verbose), `dartleaf` (ok), `thl` (too cryptic). `leafy` is available on pub.dev.

### Core API sketch

```dart
// pubspec.yaml dependency
// leafy: ^0.1.0

import 'package:leafy/leafy.dart';

// --- Basic usage ---

final engine = Leafy();

// Render from string
String html = engine.render(
  '<p th:text="${greeting}">Hello!</p>',
  {'greeting': 'Welcome, world!'},
);
// => <p>Welcome, world!</p>

// Render from file
String html = await engine.renderFile(
  'templates/index.html',
  {'user': user, 'items': items},
);

// Render fragment
String frag = engine.renderFragment(
  source: '<div th:fragment="card">...</div>',
  fragment: 'card',
  context: {'title': 'My Card'},
);
```

### Engine configuration

```dart
final engine = Leafy(
  loader: FileSystemLoader('templates/'),    // default
  // loader: MapLoader({'index': '<html>...'}),  // in-memory
  // loader: AssetsLoader(package: 'my_app'),    // future
  cache: true,          // cache parsed DOM (default: true in prod)
  prefix: 'th',         // attribute prefix (default: 'th')
);
```

### Context model

Simple `Map<String, dynamic>` — no magic reflection, no codegen. Values can be:
- Primitives (String, int, double, bool)
- Lists / Iterables
- Maps
- Objects (via `toMap()` convention or explicit `LeafyContext.wrap(obj)`)

```dart
// Object support via extension/adapter
class User {
  final String name;
  final int age;
  User(this.name, this.age);
}

// Option A: explicit map
engine.render(template, {'user': {'name': u.name, 'age': u.age}});

// Option B: LeafyContext builder (fluent)
engine.render(template, LeafyContext()
  .set('user', {'name': u.name, 'age': u.age})
  .set('items', items)
  .build(),
);
```

### Template loaders

```dart
abstract class TemplateLoader {
  Future<String> load(String name);
  String? loadSync(String name);
}

class FileSystemLoader implements TemplateLoader { ... }
class MapLoader implements TemplateLoader { ... }  // for tests
```

### Expression evaluator

Expression evaluation is the core complexity. A simple recursive evaluator over `${...}` expressions:

```dart
// Internal interface
abstract class ExpressionEvaluator {
  dynamic evaluate(String expression, Map<String, dynamic> context);
}

// v0.1: simple dot-notation + map/list access
// 'user.name'  =>  context['user']['name']  or  (context['user'] as Map)['name']
// 'items[0]'   =>  (context['items'] as List)[0]
// 'user.age > 18'  =>  comparison expression
// '@{/path(id=${item.id})}'  =>  URL builder
```

**v0.1 approach:** String-based evaluator with a simple parser. No `dart:mirrors` (not available in AOT). No code generation needed. Covers: dot access, bracket access, comparisons, ternary/Elvis, string literals, arithmetic basics.

**v0.2:** Consider `package:expressions` or a proper expression AST if needed.

---

## 4. Natural HTML Support

### The core idea

```html
<!-- Static prototype (works in browser as-is) -->
<table>
  <tr th:each="product : ${products}">
    <td th:text="${product.name}">Laptop</td>
    <td th:text="${product.price}">999.00</td>
  </tr>
</table>
```

Without the server, the browser renders the one static row with "Laptop" / "999.00" as placeholder content. With the server, `th:each` repeats the row and `th:text` replaces the placeholder text.

### Implementation approach

1. **Parse with `package:html`** — all `th:*` attributes are treated as regular attributes, DOM is fully built
2. **Walk the DOM** — depth-first traversal, processing `th:*` attributes in priority order
3. **Attribute priority** (matters for correctness):
   - `th:with` — bind locals first (highest)
   - `th:if` / `th:unless` — if false, remove element and skip children
   - `th:each` — replicate element N times (each with its own context)
   - `th:insert` / `th:replace` — fragment inclusion
   - `th:text` / `th:utext` — content replacement (after iteration/conditionals)
   - `th:attr`, `th:href`, `th:src`, `th:value`, `th:class`, etc. — attribute mutation
4. **Remove all `th:*` attributes** from output (clean HTML)
5. **Serialize** to string via `outerHtml`

### Prototype placeholder text
Placeholder text inside `th:text` elements is naturally preserved in the source HTML. It's simply replaced at render time. No special handling needed.

### `th:remove="all"` equivalent
For prototype-only elements (like `<tr>` with static sample data for previewing tables), support `th:remove="all"` to strip entire element in rendered output. Useful when you have prototype rows that should never appear in production.

---

## 5. HTMX Integration

HTMX works entirely via HTML attributes (`hx-get`, `hx-post`, `hx-target`, etc.) and requires no special treatment from a template engine. The template engine just needs to:

1. **Not strip `hx-*` attributes** — `leafy` only processes `th:*` (configurable prefix), leaving all other attributes untouched. HTMX attributes pass through.
2. **Support partial rendering / fragments** — HTMX heavily uses fragment responses. `leafy`'s `th:fragment` + `renderFragment()` is the perfect fit:
   ```html
   <!-- templates/items.html -->
   <ul th:fragment="list">
     <li th:each="item : ${items}" th:text="${item.name}">placeholder</li>
   </ul>
   ```
   ```dart
   // Shelf handler for HTMX fragment request
   get('/items', (req) async {
     final html = await engine.renderFragment(
       'items',
       fragment: 'list',
       context: {'items': await db.getItems()},
     );
     return Response.ok(html, headers: {'content-type': 'text/html'});
   });
   ```

3. **`hx-swap-oob` support** — Out-of-band swaps need multiple fragments in one response. Engine could support `renderMultiple()` returning concatenated fragment HTML.

4. **SSE streaming** — For HTMX SSE (`hx-ext="sse"`), the engine renders incrementally; templates stay sync but Shelf streams chunks. No special engine support needed.

### Key HTMX patterns that compose naturally

- Full page render → `engine.renderFile('page.html', ctx)`
- HTMX fragment swap → `engine.renderFragment('page', 'fragment-name', ctx)`
- List refresh → render just the `<ul th:fragment="list">` subtree
- Form validation response → render just the form fragment with error context

---

## 6. Package Design

### Package name: `leafy`

### Structure
```
leafy/
  lib/
    leafy.dart              # Public API: Leafy, LeafyContext, TemplateLoader
    src/
      engine.dart           # Core rendering engine
      processor.dart        # DOM walker / attribute processor
      evaluator.dart        # Expression evaluator (${}, @{}, literals)
      loaders/
        file_loader.dart
        map_loader.dart
      processors/
        text_processor.dart     # th:text, th:utext
        condition_processor.dart # th:if, th:unless
        each_processor.dart     # th:each
        attr_processor.dart     # th:attr, th:href, th:src, th:class, etc.
        fragment_processor.dart # th:fragment, th:insert, th:replace
        with_processor.dart     # th:with
  test/
    engine_test.dart
    evaluator_test.dart
    processors/
      ...
  example/
    shelf_example/
    standalone_example/
  pubspec.yaml
  README.md
```

### Dependencies
```yaml
dependencies:
  html: ^0.15.6          # HTML parsing and DOM

dev_dependencies:
  test: ^1.25.0
  shelf: ^1.4.0          # For integration examples only
```

**Zero production dependencies beyond `package:html`.** This keeps the attack surface minimal and aligns with DartClaw's philosophy.

### pub.dev publishing checklist
- Dart 3.2+ required (matches `html` package)
- `dart format` and `dart analyze` must pass
- `dart pub publish --dry-run` before publishing
- 80%+ test coverage for core processors
- Example in `example/` directory (pub.dev scores for this)
- `README.md` with quick-start, syntax reference, HTMX section
- `CHANGELOG.md`
- License: MIT or BSD-3-Clause (Dart ecosystem standard)

---

## 7. Implementation Complexity

### v0.1 — Core (realistic, focused scope)

**In scope:**
- HTML parsing via `package:html`
- `th:text`, `th:utext` — replace element text/HTML
- `th:if`, `th:unless` — conditional element rendering
- `th:each` — iteration with status variable
- `th:fragment`, `th:insert`, `th:replace` — fragment system
- `th:attr`, `th:href`, `th:src`, `th:value`, `th:class` — attribute setters
- `th:with` — local variable binding
- `${expr}` — dot notation, map/list access, comparisons, ternary, null-coalescing
- `@{/path(p=${val})}` — URL expressions (basic)
- `FileSystemLoader` + `MapLoader`
- Template caching (parsed DOM clone)
- `renderFile()`, `render()`, `renderFragment()` public API

**Effort breakdown:**
- Expression evaluator: significant (custom string parser)
- `th:each` with status vars: moderate
- Fragment system (`th:insert`/`th:replace`): moderate (cross-file refs)
- Everything else: straightforward DOM manipulation

**Known hard parts:**
- Cloning DOM nodes for `th:each` (deep copy needed before processing)
- Fragment lookup across files requires loader integration in the processor
- Expression evaluation edge cases (null safety, nested access)

### v0.2 — Extended

- `th:switch` / `th:case`
- `th:classappend`, `th:remove`
- Fragment parameters: `th:fragment="fn(a, b)"`
- `th:object` / `*{field}` selection expressions
- `th:inline` for script/style blocks
- i18n `#{key}` with message sources
- Async loader support

### v0.3+ — Advanced

- Custom dialects / processors (extension point)
- Pre-compiled template format (skip re-parsing)
- `package:dart_frog` integration package
- Flutter web support (if warranted)

---

## 8. Comparison: leafy vs existing Dart template libraries

| | `jinja` (Dart) | `mustache_template` | `leafy` (proposed) |
|---|---|---|---|
| Natural HTML | No (Jinja syntax breaks HTML) | Partial (`{{}}` in HTML) | Yes (th: attrs, valid HTML) |
| Designer-friendly | No | No | Yes (browser renders as prototype) |
| HTMX fragments | Manual | Manual | First-class via th:fragment |
| Expression power | High (Jinja2 compatible) | Low (logic-less) | Medium (${} with dot-access) |
| HTML-specific features | No | No | Yes (th:each status, th:remove, etc.) |
| Zero extra deps | No | Yes | Yes (only package:html) |
| Dart 3 / AOT | Yes | Yes | Yes |

**Key differentiator:** `leafy` is the only Dart template library that:
1. Produces valid static HTML prototypes (natural templates)
2. Has fragment-first design for HTMX
3. Doesn't require special template syntax that breaks HTML semantics

---

## 9. Concrete Implementation Sketch

### Engine entry point

```dart
class Leafy {
  final TemplateLoader loader;
  final bool cache;
  final String prefix;
  final Map<String, Document> _cache = {};

  Leafy({
    TemplateLoader? loader,
    this.cache = true,
    this.prefix = 'th',
  }) : loader = loader ?? FileSystemLoader('templates/');

  String render(String source, Map<String, dynamic> context) {
    final doc = _parse(source);
    final processor = DomProcessor(prefix: prefix);
    processor.process(doc.documentElement!, context);
    return doc.outerHtml;
  }

  Future<String> renderFile(String name, Map<String, dynamic> context) async {
    final source = await loader.load(name);
    return render(source, context);
  }

  String renderFragment(
    String source,
    String fragmentName,
    Map<String, dynamic> context,
  ) {
    final doc = _parse(source);
    // Find element with th:fragment="fragmentName"
    final fragEl = doc.querySelector('[$prefix\\:fragment="$fragmentName"]');
    if (fragEl == null) throw ArgumentError('Fragment "$fragmentName" not found');
    final processor = DomProcessor(prefix: prefix);
    processor.process(fragEl, context);
    fragEl.attributes.remove('$prefix:fragment');
    return fragEl.outerHtml;
  }

  Document _parse(String source) {
    if (cache && _cache.containsKey(source)) {
      return _cloneDocument(_cache[source]!);
    }
    final doc = parse(source);
    if (cache) _cache[source] = doc;
    return cache ? _cloneDocument(doc) : doc;
  }
}
```

### DOM Processor (core walker)

```dart
class DomProcessor {
  final String prefix;
  final ExpressionEvaluator eval;

  DomProcessor({required this.prefix}) : eval = ExpressionEvaluator();

  void process(Element el, Map<String, dynamic> ctx) {
    // 1. th:with — extend context
    final withExpr = attr(el, 'with');
    final localCtx = withExpr != null ? _applyWith(withExpr, ctx) : ctx;

    // 2. th:if / th:unless — may remove element
    if (!_checkConditional(el, localCtx)) {
      el.remove();
      return;
    }

    // 3. th:each — handled by parent, not self
    // (each processor replaces element with N copies, processes each)

    // 4. th:insert / th:replace
    _processInclusion(el, localCtx);

    // 5. Attribute processors
    _processAttributes(el, localCtx);

    // 6. Process children (copy to avoid modification during iteration)
    for (final child in List.of(el.children)) {
      final eachExpr = attr(child, 'each');
      if (eachExpr != null) {
        _processEach(child, eachExpr, localCtx);
      } else {
        process(child, localCtx);
      }
    }
  }

  String? attr(Element el, String name) =>
      el.attributes['$prefix:$name'];

  void _processEach(Element el, String expr, Map<String, dynamic> ctx) {
    // 'item,stat : ${items}' or 'item : ${items}'
    final parts = expr.split(':').map((s) => s.trim()).toList();
    final varPart = parts[0];   // 'item' or 'item,stat'
    final collExpr = parts[1];  // '${items}'

    final vars = varPart.split(',').map((s) => s.trim()).toList();
    final itemVar = vars[0];
    final statVar = vars.length > 1 ? vars[1] : '${itemVar}Stat';

    final collection = eval.evaluate(collExpr, ctx) as Iterable;
    final items = collection.toList();

    final parent = el.parent!;
    final idx = parent.nodes.indexOf(el);
    el.remove();

    for (var i = 0; i < items.length; i++) {
      final clone = _cloneElement(el);
      final itemCtx = Map<String, dynamic>.of(ctx)
        ..[itemVar] = items[i]
        ..[statVar] = IterationStatus(
          index: i,
          count: items.length,
        );
      clone.attributes.remove('$prefix:each');
      process(clone, itemCtx);
      parent.nodes.insert(idx + i, clone);
    }
  }
}

class IterationStatus {
  final int index;
  final int count;
  IterationStatus({required this.index, required this.count});
  int get size => count;
  bool get first => index == 0;
  bool get last => index == count - 1;
  bool get odd => index % 2 != 0;
  bool get even => index % 2 == 0;
}
```

### Expression evaluator sketch

```dart
class ExpressionEvaluator {
  dynamic evaluate(String expr, Map<String, dynamic> ctx) {
    expr = expr.trim();

    // ${variable.path} — variable expression
    if (expr.startsWith(r'${') && expr.endsWith('}')) {
      return _evalVar(expr.substring(2, expr.length - 1), ctx);
    }

    // @{/path(k=${v})} — URL expression
    if (expr.startsWith('@{') && expr.endsWith('}')) {
      return _evalUrl(expr.substring(2, expr.length - 1), ctx);
    }

    // 'literal' string
    if (expr.startsWith("'") && expr.endsWith("'")) {
      return expr.substring(1, expr.length - 1);
    }

    // number
    final num = double.tryParse(expr);
    if (num != null) return num;

    // true/false
    if (expr == 'true') return true;
    if (expr == 'false') return false;
    if (expr == 'null') return null;

    // ternary: cond ? a : b
    // Elvis: val ?: default
    // comparison: a == b, a > b, etc.
    return _evalComplex(expr, ctx);
  }

  dynamic _evalVar(String path, Map<String, dynamic> ctx) {
    // 'user.name' => ctx['user']['name']
    // 'items[0]' => ctx['items'][0]
    final parts = _splitPath(path);
    dynamic current = ctx;
    for (final part in parts) {
      if (current == null) return null;
      if (current is Map) {
        current = current[part];
      } else if (current is List && int.tryParse(part) != null) {
        current = current[int.parse(part)];
      } else {
        // attempt toString on objects — or use mirrors in non-AOT
        return null;
      }
    }
    return current;
  }
}
```

---

## 10. Recommendations

### Package name: `leafy`

### v0.1 scope (keep tight):
- 9 core attributes: `th:text`, `th:utext`, `th:if`, `th:unless`, `th:each`, `th:fragment`, `th:insert`, `th:replace`, `th:with`
- 6 attribute setters: `th:attr`, `th:href`, `th:src`, `th:value`, `th:class`, `th:id`
- Expression types: `${var.path}`, `@{/url}`, string literals, basic comparisons, ternary, Elvis
- 2 loaders: `FileSystemLoader`, `MapLoader`
- `renderFile()`, `render()`, `renderFragment()` public API
- In-memory caching (parsed DOM cloning)

### Key technical decisions:
1. **`package:html` for parsing** — standards-compliant, maintained by Dart team, comfortable API
2. **No reflection** — AOT-compatible; context is `Map<String, dynamic>`; objects must be serialized to maps
3. **Sync-first** — `render()` is synchronous; `renderFile()` is async only for I/O. Keeps usage simple.
4. **Clone-before-process** — cache the parsed DOM, deep-clone before each render to avoid mutating cached templates
5. **Prefix configurable** — default `th`, allows custom namespace (e.g. `data-th` for strict HTML5 validity)

### DartClaw integration path:
Replace current string-interpolation templates in `packages/dartclaw_server/lib/src/templates/` with `.html` files processed by `leafy`. Benefits:
- Designers can open templates in browser and see realistic prototypes
- Template logic is separated from Dart business logic
- HTMX fragments become first-class via `th:fragment` + `renderFragment()`
