import 'dart:async';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

import 'support/security_test_support.dart';

TaurielResponse _ok(CommandContext context) => const HtmlResponse('ok');

Request _request(String method, String path, {Object? body, Map<String, String>? headers}) {
  return Request(method, Uri.parse('http://localhost$path'), body: body, headers: headers);
}

void main() {
  group('command registration', () {
    test('S05 accepts valid names and rejects invalid, duplicate, and late registration', () {
      final app = TaurielApp(config: const AppConfig());
      app.command('greet', _ok);
      final CommandRegistry registry = app.commands;

      expect(() => app.command('', _ok), throwsArgumentError);
      expect(() => app.command('bad_name', _ok), throwsArgumentError);
      expect(() => app.command('greet', _ok), throwsArgumentError);

      app.buildHandler();
      expect(() => app.command('late-command', _ok), throwsArgumentError);
      expect(registry.names, contains('greet'));
    });
  });

  group('command route dispatch', () {
    test('S01 and S04 dispatch POST once and return 404 for unknown or non-POST commands', () async {
      var calls = 0;
      final app = TaurielApp(config: const AppConfig());
      app.command('greet', (context) {
        calls++;
        return const HtmlResponse('hello');
      });
      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);

      final found = await handler(_request('POST', '/command/greet', headers: csrf));
      final missing = await handler(_request('POST', '/command/missing', headers: csrf));
      final wrongMethod = await handler(_request('GET', '/command/greet'));

      expect(found.statusCode, 200);
      expect(await found.readAsString(), 'hello');
      expect(missing.statusCode, 404);
      expect(wrongMethod.statusCode, 404);
      expect(calls, 1);
    });

    test('S01 command slot does not claim page, event, or asset paths', () async {
      Handler namedHandler(String path, String body) {
        return (request) => request.url.path == path ? Response.ok(body) : Response.notFound('not $body');
      }

      final app = TaurielApp(config: const AppConfig());
      app
        ..command('greet', _ok)
        ..setRouteHandler(TaurielRouteSlot.pages, namedHandler('page', 'page'))
        ..setRouteHandler(TaurielRouteSlot.events, namedHandler('events', 'events'))
        ..setRouteHandler(TaurielRouteSlot.frameworkAssets, namedHandler('assets/tauriel.css', 'asset'));
      final handler = app.buildHandler();

      for (final expectation in <(String, String)>[
        ('/page', 'page'),
        ('/events', 'events'),
        ('/assets/tauriel.css', 'asset'),
      ]) {
        final response = await handler(_request('GET', expectation.$1));
        expect(await response.readAsString(), expectation.$2);
      }
    });
  });

  group('command context', () {
    test('S01 exposes form parameters to the command', () async {
      late String name;
      final app = TaurielApp(config: const AppConfig());
      app.command('greet', (context) {
        name = context.param('name');
        return HtmlResponse('<p>Hello, $name!</p>');
      });

      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);
      final response = await handler(
        _request(
          'POST',
          '/command/greet',
          body: 'name=Tauriel',
          headers: withCsrf(csrf, {'content-type': 'application/x-www-form-urlencoded'}),
        ),
      );

      expect(name, 'Tauriel');
      expect(await response.readAsString(), '<p>Hello, Tauriel!</p>');
    });

    test('S02 exposes parsed JSON, the raw body, and request headers', () async {
      late CommandContext captured;
      final app = TaurielApp(config: const AppConfig());
      app.command('inspect', (context) {
        captured = context;
        return const JsonResponse({'ok': true});
      });

      const rawBody = '{"name":"Tauriel"}';
      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);
      await handler(
        _request(
          'POST',
          '/command/inspect',
          body: rawBody,
          headers: withCsrf(csrf, {'content-type': 'application/json', 'x-tauriel-test': 'yes'}),
        ),
      );

      expect(captured.jsonBody, {'name': 'Tauriel'});
      expect(captured.rawBody, rawBody);
      expect(captured.headers['x-tauriel-test'], 'yes');
    });
  });

  group('command response conversion', () {
    test('S01 and S03 map public HTML, JSON, and redirect responses to Shelf', () async {
      final app = TaurielApp(config: const AppConfig());
      app
        ..command('html', (context) => const HtmlResponse('<p>Tauriel</p>'))
        ..command('html-created', (context) => const HtmlResponse('<p>Created</p>', status: 201))
        ..command('json', (context) => const JsonResponse({'ok': true}))
        ..command('json-accepted', (context) => const JsonResponse({'ok': true}, status: 202))
        ..command('redirect', (context) => const RedirectResponse('/done'));
      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);

      final html = await handler(_request('POST', '/command/html', headers: csrf));
      expect(html.statusCode, 200);
      expect(html.headers['content-type'], 'text/html; charset=utf-8');
      expect(await html.readAsString(), '<p>Tauriel</p>');

      final htmlCreated = await handler(_request('POST', '/command/html-created', headers: csrf));
      expect(htmlCreated.statusCode, 201);

      final json = await handler(_request('POST', '/command/json', headers: csrf));
      expect(json.statusCode, 200);
      expect(json.headers['content-type'], 'application/json; charset=utf-8');
      expect(await json.readAsString(), '{"ok":true}');

      final jsonAccepted = await handler(_request('POST', '/command/json-accepted', headers: csrf));
      expect(jsonAccepted.statusCode, 202);

      final redirect = await handler(_request('POST', '/command/redirect', headers: csrf));
      expect(redirect.statusCode, 302);
      expect(redirect.headers['content-type'], 'text/plain; charset=utf-8');
      expect(redirect.headers['location'], '/done');
      expect(await redirect.readAsString(), isEmpty);
    });

    test('TI06 records no-I/O command dispatch below 50 ms', () async {
      final app = TaurielApp(config: const AppConfig())..command('ping', _ok);
      final handler = app.buildHandler();
      final csrf = await csrfHeaders(handler);
      await handler(_request('POST', '/command/ping', headers: csrf));

      final stopwatch = Stopwatch()..start();
      final response = await handler(_request('POST', '/command/ping', headers: csrf));
      stopwatch.stop();

      expect(response.statusCode, 200);
      expect(stopwatch.elapsed, lessThan(const Duration(milliseconds: 50)));
    });
  });

  group('command errors', () {
    test('S04 includes handler details in debug mode and hides them in production', () async {
      FutureOr<TaurielResponse> throwing(CommandContext context) => throw StateError('boom');
      final records = <LogRecord>[];
      final logSubscription = Logger.root.onRecord.listen(records.add);

      try {
        for (final debug in [true, false]) {
          final app = TaurielApp(config: AppConfig(debug: debug))..command('fail', throwing);
          final handler = app.buildHandler();
          final csrf = await csrfHeaders(handler);
          final response = await handler(_request('POST', '/command/fail', headers: csrf));
          final body = await response.readAsString();

          expect(response.statusCode, 500);
          expect(body.contains('boom'), debug);
        }
      } finally {
        await logSubscription.cancel();
      }

      expect(records, hasLength(2));
      expect(records, everyElement(isA<LogRecord>().having((record) => record.error, 'error', isA<StateError>())));
    });
  });
}
