import 'dart:io';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

import 'support/security_test_support.dart';

const _pageTemplate = '''
<!doctype html>
<html>
  <body data-shell="full-page">
    <h1 tl:text="\${title}">Todos</h1>
    <ul tl:fragment="todo-list">
      <li tl:text="\${item}">Fallback</li>
    </ul>
    <p tl:fragment="todo-count" tl:text="\${count}">0</p>
  </body>
</html>
''';

Future<void> _writeTemplate(Directory root, String name, String source) async {
  final file = File('${root.path}/$name.html');
  await file.parent.create(recursive: true);
  await file.writeAsString(source);
}

Request _request(String path, {Map<String, String>? headers}) {
  return Request('GET', Uri.parse('http://localhost$path'), headers: headers);
}

void main() {
  group('Trellis pages and fragments', () {
    test('S01 registered page route renders full HTML', () async {
      final templates = await Directory.systemTemp.createTemp('tauriel-s03-pages-');
      await _writeTemplate(templates, 'todos', _pageTemplate);
      final app = TaurielApp(
        config: const AppConfig(debug: true),
        renderer: TrellisRenderer.development(templatesPath: templates.path),
      );
      addTearDown(() async {
        await app.close();
        await templates.delete(recursive: true);
      });
      app.page(
        '/todos',
        template: 'todos',
        htmxFragment: 'todo-list',
        model: (request) => {'title': 'Todos', 'item': 'Ship S03'},
      );

      final response = await app.buildHandler()(_request('/todos'));
      final body = await response.readAsString();

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], 'text/html; charset=utf-8');
      expect(body, contains('Ship S03'));
      expect(body, contains('data-shell="full-page"'));
    });

    test('S02 HTMX navigation receives the matching fragment', () async {
      final templates = await Directory.systemTemp.createTemp('tauriel-s03-htmx-');
      await _writeTemplate(templates, 'todos', _pageTemplate);
      final app = TaurielApp(
        config: const AppConfig(debug: true),
        renderer: TrellisRenderer.development(templatesPath: templates.path),
      );
      addTearDown(() async {
        await app.close();
        await templates.delete(recursive: true);
      });
      app.page(
        '/todos',
        template: 'todos',
        htmxFragment: 'todo-list',
        model: (request) => {'title': 'Todos', 'item': 'Ship S03'},
      );

      final response = await app.buildHandler()(_request('/todos', headers: {'hx-request': 'true'}));
      final body = await response.readAsString();

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], 'text/html; charset=utf-8');
      expect(body, contains('Ship S03'));
      expect(body, isNot(contains('data-shell="full-page"')));
    });

    test('S03 command handler can return a rendered fragment', () async {
      final templates = await Directory.systemTemp.createTemp('tauriel-s03-command-');
      await _writeTemplate(templates, 'todos', _pageTemplate);
      final app = TaurielApp(
        config: const AppConfig(debug: true),
        renderer: TrellisRenderer.development(templatesPath: templates.path),
      );
      addTearDown(() async {
        await app.close();
        await templates.delete(recursive: true);
      });
      app.command(
        'fragment',
        (context) => app.renderer.renderFragment(
          context.request,
          template: 'todos',
          fragment: 'todo-list',
          model: const {'item': 'Ship S03'},
        ),
      );

      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);
      final response = await handler(Request('POST', Uri.parse('http://localhost/command/fragment'), headers: csrf));

      expect(response.statusCode, 200);
      expect(response.headers['content-type'], 'text/html; charset=utf-8');
      expect(await response.readAsString(), contains('Ship S03'));

      final oob = await app.renderer.renderOobFragments(
        _request('/command/fragment'),
        template: 'todos',
        fragments: const ['todo-list', 'todo-count'],
        model: const {'item': 'Ship S03', 'count': 1},
      );
      expect(oob.body, allOf(contains('Ship S03'), contains('1')));
    });

    test('S04 runtime mode selects development and production filesystem loaders', () async {
      final development = await Directory.systemTemp.createTemp('tauriel-s03-dev-');
      final bundle = await Directory.systemTemp.createTemp('tauriel-s03-bundle-');
      final resources = Directory('${bundle.path}/Resources');
      final productionTemplates = Directory('${resources.path}/templates');
      await _writeTemplate(development, 'mode', '<p>dev-one</p>');
      await _writeTemplate(productionTemplates, 'mode', '<p tl:text="\${value}">production</p>');
      final developmentRenderer = TrellisRenderer.development(templatesPath: development.path);
      final productionRenderer = TrellisRenderer.production(resourcesPath: resources.path);
      addTearDown(() async {
        await developmentRenderer.close();
        await productionRenderer.close();
        await development.delete(recursive: true);
        await bundle.delete(recursive: true);
      });

      final first = await developmentRenderer.renderPage(_request('/mode'), template: 'mode', model: const {});
      expect(await first.readAsString(), contains('dev-one'));

      await _writeTemplate(development, 'mode', '<p>dev-two</p>');
      final changed = await developmentRenderer.renderPage(_request('/mode'), template: 'mode', model: const {});
      expect(await changed.readAsString(), contains('dev-two'));

      final bundled = await productionRenderer.renderPage(
        _request('/mode'),
        template: 'mode',
        model: const {'value': 'Ship S03 production'},
      );
      expect(await bundled.readAsString(), contains('Ship S03 production'));
      expect(productionRenderer.templatesPath, productionTemplates.path);
    });

    test('S05 page routing preserves sibling route namespaces', () async {
      final templates = await Directory.systemTemp.createTemp('tauriel-s03-namespaces-');
      await _writeTemplate(templates, 'todos', _pageTemplate);
      final app = TaurielApp(
        config: const AppConfig(debug: true),
        renderer: TrellisRenderer.development(templatesPath: templates.path),
      );
      addTearDown(() async {
        await app.close();
        await templates.delete(recursive: true);
      });
      app.page('/todos', template: 'todos', model: (request) => {'title': 'Todos', 'item': 'Ship S03'});

      for (final reservedPath in ['/command/demo', '/events', '/assets/tauriel.css']) {
        expect(() => app.page(reservedPath, template: 'todos'), throwsA(isA<ArgumentError>()), reason: reservedPath);
      }

      final handler = app.buildHandler();
      expect((await handler(_request('/command/demo'))).statusCode, 404);
      expect((await handler(_request('/assets/tauriel.css'))).statusCode, 200);
      expect((await handler(_request('/events'))).headers['content-type'], 'text/event-stream; charset=utf-8');
      expect((await handler(_request('/todos'))).statusCode, 200);
    });

    test('S05 render errors are detailed in debug and safe in production', () async {
      final records = <LogRecord>[];
      final logSubscription = Logger.root.onRecord.listen(records.add);
      final development = await Directory.systemTemp.createTemp('tauriel-s03-errors-dev-');
      final bundle = await Directory.systemTemp.createTemp('tauriel-s03-errors-bundle-');
      final resources = Directory('${bundle.path}/Resources');
      final productionTemplates = Directory('${resources.path}/templates');
      const broken = '<ul><li tl:each="item in items">Broken</li></ul>';
      await _writeTemplate(development, 'broken', broken);
      await _writeTemplate(productionTemplates, 'broken', broken);
      final debugApp =
          TaurielApp(
              config: const AppConfig(debug: true),
              renderer: TrellisRenderer.development(templatesPath: development.path),
            )
            ..page('/missing', template: 'missing')
            ..page('/broken', template: 'broken')
            ..page('/model', template: 'broken', model: (request) => throw StateError('model failed'));
      final productionApp =
          TaurielApp(
              config: const AppConfig(),
              renderer: TrellisRenderer.production(resourcesPath: resources.path),
            )
            ..page('/missing', template: 'missing')
            ..page('/broken', template: 'broken')
            ..page('/model', template: 'broken', model: (request) => throw StateError('model failed'));
      addTearDown(() async {
        await logSubscription.cancel();
        await debugApp.close();
        await productionApp.close();
        await development.delete(recursive: true);
        await bundle.delete(recursive: true);
      });

      for (final path in ['/missing', '/broken']) {
        final debugResponse = await debugApp.buildHandler()(_request(path));
        final debugBody = await debugResponse.readAsString();
        expect(debugResponse.statusCode, 500);
        expect(debugBody, contains(path.substring(1)));
        expect(debugBody, contains(development.path));

        final productionResponse = await productionApp.buildHandler()(_request(path));
        final productionBody = await productionResponse.readAsString();
        expect(productionResponse.statusCode, 500);
        expect(productionBody, 'Internal Server Error');
        expect(productionBody, isNot(contains(resources.path)));
        expect(productionBody, isNot(contains('line')));
        expect(productionBody, isNot(contains('StackTrace')));
      }

      final debugModelResponse = await debugApp.buildHandler()(_request('/model'));
      expect(await debugModelResponse.readAsString(), contains('model failed'));
      final productionModelResponse = await productionApp.buildHandler()(_request('/model'));
      expect(await productionModelResponse.readAsString(), 'Internal Server Error');

      expect(records, hasLength(6));
      expect(records, everyElement(isA<LogRecord>().having((record) => record.error, 'error', isNotNull)));
      expect(records, everyElement(isA<LogRecord>().having((record) => record.stackTrace, 'stackTrace', isNotNull)));
      expect(records.where((record) => record.error is StateError), hasLength(2));
    });
  });
}
