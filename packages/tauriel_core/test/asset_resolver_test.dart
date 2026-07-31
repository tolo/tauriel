import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

Future<File> _writeFile(String path, String contents) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  return file.writeAsString(contents);
}

Future<String> _body(Response response) => response.readAsString();

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('tauriel-assets-');
  });

  tearDown(() async {
    await temp.delete(recursive: true);
  });

  test('AssetResolver resolves web, package_config framework, and bundle assets; traversal returns null/404 '
      'without reading outside roots; Isolate.resolvePackageUri is not used', () async {
    // S05 S01/S02: every resolver uses one traversal-safe logical path contract.
    final web = Directory('${temp.path}/project/web');
    final packageRoot = Directory('${temp.path}/tauriel_components');
    final resources = Directory('${temp.path}/Demo.app/Contents/Resources');
    await _writeFile('${web.path}/index.html', '<h1>App</h1>');
    await _writeFile('${packageRoot.path}/assets/tauriel.js', 'window.Tauriel = {};');
    await _writeFile('${resources.path}/web/bundled.css', ':root {}');
    await _writeFile('${resources.path}/web/assets/tauriel.css', 'shadowed app asset');
    await _writeFile('${resources.path}/assets/tauriel.css', ':root { --framework: true; }');
    final secret = await _writeFile('${temp.path}/secret.txt', 'secret');
    await Link('${web.path}/linked-secret.txt').create(secret.path);

    final packageConfig = await _writeFile(
      '${temp.path}/project/.dart_tool/package_config.json',
      jsonEncode({
        'configVersion': 2,
        'packages': [
          {
            'name': 'tauriel_components',
            'rootUri': packageRoot.absolute.uri.toString(),
            'packageUri': 'lib/',
            'languageVersion': '3.11',
          },
        ],
      }),
    );
    final development = CompositeAssetResolver([
      FileSystemAssetResolver(root: web.path, bundlePrefix: 'web'),
      PackageConfigAssetResolver(packageConfigPath: packageConfig.path),
    ]);
    final production = BundleResourcesResolver(resourcesRoot: resources.path);
    final configuredDevelopment = assetResolverForConfig(
      const AppConfig(debug: true),
      projectRoot: '${temp.path}/project',
    );
    final configuredProduction = assetResolverForConfig(const AppConfig(), resourcesRoot: resources.path);
    final handler = TaurielApp(config: const AppConfig(), assetResolver: development).buildHandler();

    expect(utf8.decode((await development.resolve('index.html'))!.bytes), '<h1>App</h1>');
    expect((await development.resolve('index.html'))!.contentType, 'text/html; charset=utf-8');
    expect(utf8.decode((await development.resolve('assets/tauriel.js'))!.bytes), 'window.Tauriel = {};');
    expect(utf8.decode((await configuredDevelopment.resolve('assets/tauriel.js'))!.bytes), 'window.Tauriel = {};');
    expect((await production.resolve('bundled.css'))!.contentType, 'text/css; charset=utf-8');
    expect(utf8.decode((await production.resolve('assets/tauriel.css'))!.bytes), ':root { --framework: true; }');
    expect(
      utf8.decode((await configuredProduction.resolve('assets/tauriel.css'))!.bytes),
      ':root { --framework: true; }',
    );

    for (final unsafe in [
      '../secret.txt',
      '%2e%2e/secret.txt',
      'assets/../secret.txt',
      r'assets\..\secret.txt',
      'linked-secret.txt',
    ]) {
      expect(await development.resolve(unsafe), isNull, reason: unsafe);
    }
    for (final unsafeUrl in [
      'http://localhost/%2e%2e/secret.txt',
      'http://localhost/assets/%2e%2e/secret.txt',
      'http://localhost/linked-secret.txt',
    ]) {
      expect((await handler(Request('GET', Uri.parse(unsafeUrl)))).statusCode, 404, reason: unsafeUrl);
    }
  });

  test('routing precedence keeps /command/, /events, registered pages before static fallback; GET / falls back '
      'to web/index.html; /assets/ serves framework assets', () async {
    // S05 S01/S02: the S01 route slots remain the only ordering authority.
    final web = Directory('${temp.path}/web');
    final framework = Directory('${temp.path}/framework');
    await _writeFile('${web.path}/index.html', '<h1>Static index</h1>');
    await _writeFile('${web.path}/registered', 'static page collision');
    await _writeFile('${web.path}/command/save', 'static command collision');
    await _writeFile('${web.path}/events', 'static event collision');
    await _writeFile('${web.path}/app.css', 'body {}');
    await _writeFile('${web.path}/assets/tauriel.js', 'window.Tauriel = { shadowed: true };');
    await _writeFile('${framework.path}/tauriel.js', 'window.Tauriel = {};');
    await _writeFile('${framework.path}/tauriel.css', ':root { color-scheme: light dark; }');
    await _writeFile('${framework.path}/htmax.min.js', 'window.htmx = {};');
    final resolver = CompositeAssetResolver([
      FileSystemAssetResolver(root: web.path, bundlePrefix: 'web'),
      FileSystemAssetResolver(root: framework.path, urlPrefix: 'assets', bundlePrefix: 'assets'),
    ]);
    final app = TaurielApp(config: const AppConfig(), assetResolver: resolver)
      ..setRouteHandler(
        TaurielRouteSlot.commands,
        (request) => request.url.path == 'command/save' ? Response.ok('command') : Response.notFound('missing'),
      )
      ..setRouteHandler(
        TaurielRouteSlot.pages,
        (request) => request.url.path == 'registered' ? Response.ok('page') : Response.notFound('missing'),
      )
      ..setRouteHandler(
        TaurielRouteSlot.events,
        (request) => request.url.path == 'events' ? Response.ok('events') : Response.notFound('missing'),
      );
    final handler = app.buildHandler();

    expect(await _body(await handler(Request('GET', Uri.parse('http://localhost/command/save')))), 'command');
    expect(await _body(await handler(Request('GET', Uri.parse('http://localhost/events')))), 'events');
    expect(await _body(await handler(Request('GET', Uri.parse('http://localhost/registered')))), 'page');
    expect(await _body(await handler(Request('GET', Uri.parse('http://localhost/')))), '<h1>Static index</h1>');
    final css = await handler(Request('GET', Uri.parse('http://localhost/app.css')));
    expect(css.headers['content-type'], 'text/css; charset=utf-8');
    expect(await _body(css), 'body {}');
    expect(
      await _body(await handler(Request('GET', Uri.parse('http://localhost/assets/tauriel.js')))),
      'window.Tauriel = {};',
    );
    final frameworkCss = await handler(Request('GET', Uri.parse('http://localhost/assets/tauriel.css')));
    expect(frameworkCss.headers['content-type'], 'text/css; charset=utf-8');
    expect(await _body(frameworkCss), ':root { color-scheme: light dark; }');
    final htmax = await handler(Request('GET', Uri.parse('http://localhost/assets/htmax.min.js')));
    expect(htmax.headers['content-type'], 'text/javascript; charset=utf-8');
    expect(await _body(htmax), 'window.htmx = {};');
    expect((await handler(Request('GET', Uri.parse('http://localhost/assets/missing.js')))).statusCode, 404);
    expect((await handler(Request('POST', Uri.parse('http://localhost/app.css')))).statusCode, 403);
  });

  test('asset enumeration includes web and framework assets for Contents/Resources and excludes templates without '
      'a separate framework copy manifest', () async {
    // S05 S03: build consumes the same resolver instances as runtime resolution.
    final web = Directory('${temp.path}/web');
    final framework = Directory('${temp.path}/framework');
    await _writeFile('${web.path}/index.html', '<h1>App</h1>');
    await _writeFile('${web.path}/assets/tauriel.js', 'shadowed framework asset');
    await _writeFile('${framework.path}/tauriel.js', 'window.Tauriel = {};');
    await _writeFile('${temp.path}/templates/index.html', 'template only');
    final resolver = CompositeAssetResolver([
      FileSystemAssetResolver(root: web.path, bundlePrefix: 'web'),
      FileSystemAssetResolver(root: framework.path, urlPrefix: 'assets', bundlePrefix: 'assets'),
    ]);

    final entries = await resolver.enumerate().toList();
    expect(entries.map((entry) => entry.path), ['index.html', 'assets/tauriel.js']);
    expect(entries.map((entry) => entry.destinationPath), [
      'Contents/Resources/web/index.html',
      'Contents/Resources/assets/tauriel.js',
    ]);
    expect(entries.expand((entry) => entry.destinationPath.split('/')), isNot(contains('templates')));
    expect(entries.map((entry) => entry.path).toSet(), hasLength(entries.length));
    expect(utf8.decode((await resolver.resolve(entries.first.path))!.bytes), '<h1>App</h1>');
  });
}
