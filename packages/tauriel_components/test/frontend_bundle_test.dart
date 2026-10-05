import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:tauriel_components/tauriel_components.dart';
import 'package:test/test.dart';

String _assetsRoot() {
  final workspacePath = p.join(Directory.current.path, 'packages', 'tauriel_components', 'assets');
  return Directory(workspacePath).existsSync() ? workspacePath : p.join(Directory.current.path, 'assets');
}

void main() {
  late AssetBundle bundle;

  setUpAll(() {
    bundle = AssetBundle(assetsDir: _assetsRoot());
  });

  test('S05 S01/S04 vendored frontend bundle is exact and offline', () {
    final vendors = File(p.join(bundle.assetsDir, 'VENDORS.md')).readAsStringSync();
    final htmax = File(bundle.htmaxJs).readAsStringSync();

    expect(File(bundle.htmaxJs).existsSync(), isTrue);
    expect(File(bundle.webAwesomeLoader).existsSync(), isTrue);
    expect(File(bundle.webAwesomeCss).existsSync(), isTrue);
    expect(File(bundle.webAwesomeTheme).existsSync(), isTrue);
    expect(vendors, contains('`4.0.0`'));
    expect(vendors, contains('BSD-0-Clause'));
    expect(vendors, contains('Web Awesome Core 3.10.0'));
    expect(vendors, contains('MIT'));
    expect(vendors, contains('upgrade-check'));
    expect(vendors, isNot(contains('npm install')));
    expect(htmax, contains('this.version="4.0.0"'));
    expect(htmax, isNot(contains('})()(()=>{')));
    expect(htmax, contains('browser-indicator'));
    expect(htmax, contains('hx-live'));

    final externalRuntimeImport = RegExp(
      r'''(?:url\(\s*['"]?|@import\s+(?:url\()?\s*['"]?|from\s+['"]|import\(\s*['"])https?:''',
    );
    final forbiddenRuntimeHost = RegExp(
      r'https?://(?:fonts\.bunny\.net|ka-[fp]\.fontawesome\.com|(?:cdn\.|unpkg\.|esm\.|jsdelivr\.))',
    );
    final textExtensions = {'.css', '.html', '.js', '.mjs'};
    for (final entity in Directory(bundle.assetsDir).listSync(recursive: true)) {
      if (entity is! File || !textExtensions.contains(p.extension(entity.path))) continue;
      expect(entity.readAsStringSync(), isNot(matches(externalRuntimeImport)), reason: entity.path);
      expect(entity.readAsStringSync(), isNot(matches(forbiddenRuntimeHost)), reason: entity.path);
    }
  });

  test(
    'tauriel.js attaches X-CSRF-Token and X-Tauriel-Request-ID, sets pauseOnBackground false, updates DOM from '
    'SSE under 100 ms, handles reconnect refresh, and preserves scroll focus and data-permanent or records downgrade',
    () {
      // S05 S05: static contract assertions are paired with the localhost browser-runtime validation.
      final source = File(bundle.taurielJs).readAsStringSync();

      expect(source, contains('meta[name="csrf-token"]'));
      expect(source, contains("request.headers['X-CSRF-Token']"));
      expect(source, contains("request.headers['X-Tauriel-Request-ID']"));
      expect(source, contains("new Set(['POST', 'PUT', 'PATCH', 'DELETE'])"));
      expect(source, contains('htmx:config:request'));
      expect(source, contains('pauseOnBackground = false'));
      expect(source, contains('htmx:sse:after:connection'));
      // The browser test dispatches this event itself, so tie the listener to what the vendored bundle emits.
      expect(File(bundle.htmaxJs).readAsStringSync(), contains('"htmx:sse:after:connection"'));
      expect(source, contains("document.addEventListener('refresh'"));
      expect(source, contains("document.addEventListener('stream-action'"));
      expect(source, contains('performance.now()'));
      expect(source, contains('const maxLocalUpdateMs = 100'));
      expect(source, contains("document.querySelectorAll('[data-permanent]')"));
      expect(source, contains('globalThis.scrollTo(snapshot.scrollX, snapshot.scrollY)'));
      expect(source, contains('active.focus({ preventScroll: true })'));
      expect(source, contains('active.setSelectionRange'));
      expect(source, contains('htmx_before_morph_node'));
      expect(source, contains("registerExtension('tauriel-preserve'"));
      expect(source, contains('selfRequestIds.delete(payload.requestId)'));
      expect(source, isNot(contains("'HX-Request': 'true'")));
      expect(source, contains('function fallbackMorph'));
      expect(source, contains("new DOMParser().parseFromString(html, 'text/html')"));
      expect(source, contains("swap: 'outerMorph'"));
      expect(source, isNot(contains("swap: 'morph'")));
    },
  );

  test('tauriel.css exposes light and dark custom properties and is served at /assets/tauriel.css', () {
    // S05 S01/S06: locator and stylesheet share the stable public URL contract.
    final css = File(bundle.taurielCss).readAsStringSync();

    expect(AssetBundle.taurielCssUrl, '/assets/tauriel.css');
    expect(css, contains(':root'));
    expect(css, contains('@media (prefers-color-scheme: dark)'));
    expect(css, contains('--tauriel-color-background'));
    expect(css, contains('--tauriel-color-text'));
    expect(css, contains('--tauriel-color-accent'));
    expect(css, contains('body {\n  color: var(--tauriel-color-text);'));
    expect(css, contains('label,\ninput,\ntextarea,\nselect,\nbutton {\n  color: var(--tauriel-color-text);'));
    expect(css, contains(':focus-visible'));
    expect(css, contains('prefers-reduced-motion'));
  });
}
