import 'dart:io';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

const _testSecret = '0123456789abcdef0123456789abcdef';
const _csrfTemplate = '''
<!doctype html>
<html>
  <head><meta name="csrf-token" tl:attr="content=\${csrfToken}" content=""></head>
  <body><p>secured</p></body>
</html>
''';

Future<File> _writeFile(String path, String contents) async {
  final file = File(path);
  await file.parent.create(recursive: true);
  return file.writeAsString(contents);
}

Request _request(String method, String path, {Map<String, String>? headers, Object? body}) {
  return Request(method, Uri.parse('http://localhost$path'), headers: headers, body: body);
}

Future<String> _body(Response response) => response.readAsString();

String _signedCookie(Response response) {
  final setCookie = response.headers['set-cookie'];
  if (setCookie == null) throw StateError('response did not set __csrf');
  return setCookie.split(';').first.substring('__csrf='.length);
}

String _rawToken(String signedCookie) => signedCookie.substring(0, signedCookie.indexOf('.'));

Map<String, String> _validHeaders(String signedCookie) => {
  'cookie': '__csrf=$signedCookie',
  'x-csrf-token': _rawToken(signedCookie),
};

Future<({TaurielApp app, Handler handler})> _pageApp({bool debug = true}) async {
  final templates = await Directory.systemTemp.createTemp('tauriel-security-pages-');
  await _writeFile('${templates.path}/secured.html', _csrfTemplate);
  final app = TaurielApp(
    config: AppConfig(debug: debug, csrfSecret: _testSecret),
    renderer: TrellisRenderer.development(templatesPath: templates.path),
  )..page('/secured', template: 'secured');
  addTearDown(() async {
    await app.close();
    await templates.delete(recursive: true);
  });
  return (app: app, handler: app.buildHandler());
}

void _expectSecurityHeaders(Response response) {
  expect(response.headers['x-content-type-options'], 'nosniff');
  expect(response.headers['x-frame-options'], 'DENY');
  expect(response.headers['referrer-policy'], isNotNull);
  expect(response.headers['content-security-policy'], contains("default-src 'self'"));
  expect(response.headers['content-security-policy'], contains("connect-src 'self'"));
}

void main() {
  test('csrf token mode cookie mode is documented, sets and reuses __csrf, and renders csrfToken', () async {
    final decision = File('docs/security-token-mode.md').readAsStringSync();
    expect(decision, allOf(contains('WKWebView'), contains('COOKIE_OK'), contains('cookie mode')));

    final secured = await _pageApp();
    final first = await secured.handler(_request('GET', '/secured'));
    final firstBody = await _body(first);
    final signedCookie = _signedCookie(first);
    final rawToken = _rawToken(signedCookie);
    expect(firstBody, contains(rawToken));

    final second = await secured.handler(_request('GET', '/secured', headers: {'cookie': '__csrf=$signedCookie'}));
    expect(second.headers['set-cookie'], isNull);
    expect(await _body(second), contains(rawToken));
  });

  test('csrf token delivery safe page includes security headers cookie and meta', () async {
    final secured = await _pageApp();
    final response = await secured.handler(_request('GET', '/secured'));
    final body = await _body(response);

    expect(response.statusCode, 200);
    _expectSecurityHeaders(response);
    expect(response.headers['set-cookie'], startsWith('__csrf='));
    expect(body, contains('<meta name="csrf-token" content="'));
    expect(body, isNot(contains(r'${csrfToken}')));
  });

  test('csrf protects mutating methods before handlers and composes baseline and guest mounts', () async {
    var calls = 0;
    final app = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..setRouteHandler(TaurielRouteSlot.pages, (request) {
        calls += 1;
        return Response.ok(request.method);
      });
    final handler = app.buildHandler();
    addTearDown(app.close);

    for (final method in ['POST', 'PUT', 'PATCH', 'DELETE', 'CONNECT', 'post', 'put', 'patch', 'delete']) {
      final response = await handler(_request(method, '/mutation'));
      expect(response.statusCode, 403, reason: method);
    }
    expect(calls, 0);

    for (final method in ['GET', 'HEAD', 'OPTIONS']) {
      final response = await handler(_request(method, '/safe'));
      expect(response.statusCode, 200, reason: method);
    }
    expect(calls, 3);

    final tokenSource = await handler(_request('GET', '/'));
    final signedCookie = _signedCookie(tokenSource);
    for (final method in ['POST', 'PUT', 'PATCH', 'DELETE', 'CONNECT', 'post', 'put', 'patch', 'delete']) {
      final response = await handler(_request(method, '/mutation', headers: _validHeaders(signedCookie)));
      expect(response.statusCode, 200, reason: method);
      expect(await _body(response), method, reason: 'downstream method must be preserved');
    }

    var baselineCalls = 0;
    final baseline = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..mount((request) {
        baselineCalls += 1;
        if (request.url.path == 'boom') throw StateError('baseline failure');
        return Response.ok('baseline');
      });
    final baselineHandler = baseline.buildHandler();
    addTearDown(baseline.close);
    expect((await baselineHandler(_request('POST', '/mounted'))).statusCode, 403);
    expect(baselineCalls, 0);
    final baselineToken = _signedCookie(await baselineHandler(_request('GET', '/')));
    final validBaseline = await baselineHandler(_request('POST', '/mounted', headers: _validHeaders(baselineToken)));
    expect(validBaseline.statusCode, 200);
    expect(baselineCalls, 2, reason: 'the safe token request and valid mutation reach the baseline mount');
    _expectSecurityHeaders(validBaseline);
    final baselineFailure = await baselineHandler(_request('POST', '/boom', headers: _validHeaders(baselineToken)));
    expect(baselineFailure.statusCode, 500);
    expect(await _body(baselineFailure), contains('baseline failure'));
    _expectSecurityHeaders(baselineFailure);

    final records = <LogRecord>[];
    final subscription = Logger.root.onRecord.listen(records.add);
    addTearDown(subscription.cancel);
    var guestCalls = 0;
    final guest = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..command('owned', (request) => const HtmlResponse('owned'))
      ..mount((request) {
        guestCalls += 1;
        if (request.url.path == 'boom') throw StateError('guest failure');
        return Response.ok('guest');
      }, security: MountSecurity.guest);
    final guestHandler = guest.buildHandler();
    final guestResponse = await guestHandler(_request('POST', '/mounted'));
    addTearDown(guest.close);
    expect(guestResponse.statusCode, 200);
    expect(guestCalls, 1);
    expect(guestResponse.headers['content-security-policy'], isNull);
    expect(records.any((record) => record.message.contains('guest owns CSRF, headers, and errors')), isTrue);

    for (final path in ['/events', '/assets/owned']) {
      final response = await guestHandler(_request('POST', path));
      expect(response.statusCode, 403, reason: path);
    }
    expect(guestCalls, 1, reason: 'guest cannot intercept reserved Tauriel route slots');

    final ownedResponse = await guest.buildHandler()(_request('POST', '/command/owned'));
    expect(ownedResponse.statusCode, 403);
    expect(guestCalls, 1, reason: 'guest cannot intercept Tauriel-owned command routes');
    _expectSecurityHeaders(ownedResponse);
    expect(() => guestHandler(_request('POST', '/boom')), throwsA(isA<StateError>()));

    var pageCalls = 0;
    var eventCalls = 0;
    var frameworkAssetCalls = 0;
    var collisionGuestCalls = 0;
    final collisionApp = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..setRouteHandler(TaurielRouteSlot.pages, (request) {
        if (request.method == 'GET' && request.url.path.isEmpty) return Response.ok('token source');
        if (request.url.path == 'owned-page') {
          pageCalls += 1;
          return Response.ok('owned page');
        }
        return Response.notFound('page miss');
      }, ownsUnsafeRequest: (request) => request.url.path == 'owned-page')
      ..setRouteHandler(TaurielRouteSlot.events, (request) {
        if (request.url.path == 'events') {
          eventCalls += 1;
          return Response.ok('owned events');
        }
        return Response.notFound('event miss');
      }, ownsUnsafeRequest: (request) => request.url.path == 'events')
      ..setRouteHandler(TaurielRouteSlot.frameworkAssets, (request) {
        if (request.url.path == 'assets/owned') {
          frameworkAssetCalls += 1;
          return Response.ok('owned framework asset');
        }
        return Response.notFound('framework asset miss');
      }, ownsUnsafeRequest: (request) => request.url.path == 'assets/owned')
      ..mount((request) {
        collisionGuestCalls += 1;
        return Response.ok('catch-all guest');
      }, security: MountSecurity.guest);
    final collisionHandler = collisionApp.buildHandler();
    addTearDown(collisionApp.close);

    final unrelatedGuest = await collisionHandler(_request('POST', '/mounted'));
    expect(unrelatedGuest.statusCode, 200);
    expect(unrelatedGuest.headers['content-security-policy'], isNull);
    expect(collisionGuestCalls, 1);

    for (final path in ['/owned-page', '/events', '/assets/owned']) {
      final response = await collisionHandler(_request('POST', path));
      expect(response.statusCode, 403, reason: path);
    }
    expect([pageCalls, eventCalls, frameworkAssetCalls], everyElement(0));
    expect(collisionGuestCalls, 1);

    final collisionToken = _signedCookie(await collisionHandler(_request('GET', '/')));
    for (final path in ['/owned-page', '/events', '/assets/owned']) {
      final response = await collisionHandler(_request('POST', path, headers: _validHeaders(collisionToken)));
      expect(response.statusCode, 200, reason: path);
      _expectSecurityHeaders(response);
    }
    expect(pageCalls, 1);
    expect(eventCalls, 1);
    expect(frameworkAssetCalls, 1);
    expect(collisionGuestCalls, 1);

    final ambiguousApp = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..setRouteHandler(TaurielRouteSlot.pages, (request) => Response.notFound('miss'))
      ..mount((request) => Response.ok('guest'), security: MountSecurity.guest);
    addTearDown(ambiguousApp.close);
    expect(
      ambiguousApp.buildHandler,
      throwsA(isA<StateError>().having((error) => error.message, 'message', contains('ownsUnsafeRequest'))),
    );
  });

  test('csrf htmx header compatibility accepts X-CSRF-Token and rejects missing invalid tokens', () async {
    var calls = 0;
    final app = TaurielApp(config: const AppConfig(debug: true, csrfSecret: _testSecret))
      ..setRouteHandler(TaurielRouteSlot.pages, (request) {
        calls += 1;
        return Response.ok('mutated');
      });
    final handler = app.buildHandler();
    addTearDown(app.close);
    final tokenSource = await handler(_request('GET', '/'));
    final signedCookie = _signedCookie(tokenSource);

    expect((await handler(_request('POST', '/mutation'))).statusCode, 403);
    expect(
      (await handler(
        _request('POST', '/mutation', headers: {'cookie': '__csrf=$signedCookie', 'x-csrf-token': 'invalid'}),
      )).statusCode,
      403,
    );
    final malformedBody = await handler(
      _request(
        'POST',
        '/mutation',
        headers: {'cookie': '__csrf=$signedCookie', 'content-type': 'application/x-www-form-urlencoded'},
        body: '%ZZ',
      ),
    );
    expect(malformedBody.statusCode, 403);
    expect(calls, 1, reason: 'only the safe token-source request reached the handler');

    final valid = await handler(_request('POST', '/mutation', headers: _validHeaders(signedCookie)));
    expect(valid.statusCode, 200);
    expect(calls, 2);
  });

  test('security debug production errors are actionable without leaking sensitive values', () async {
    for (final debug in [true, false]) {
      final app = TaurielApp(
        config: AppConfig(debug: debug, csrfSecret: _testSecret),
      )..setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok('unreachable'));
      final response = await app.buildHandler()(
        _request('POST', '/mutation', headers: {'cookie': '__csrf=secret.cookie', 'x-csrf-token': 'secret-token'}),
      );
      addTearDown(app.close);
      final body = await _body(response);
      expect(response.statusCode, 403);
      expect(body, debug ? contains('CSRF') : equals('Forbidden'));
      expect(body, isNot(anyOf(contains('secret.cookie'), contains('secret-token'), contains(_testSecret))));
      expect(body, isNot(anyOf(contains('StackTrace'), contains('trellis_shelf'))));
    }
  });

  test('loopback transport blind security keeps events and assets safe and token-free', () async {
    final assets = await Directory.systemTemp.createTemp('tauriel-security-assets-');
    await _writeFile('${assets.path}/tauriel.css', ':root {}');
    final app = TaurielApp(
      config: const AppConfig(debug: true, csrfSecret: _testSecret),
      assetResolver: FileSystemAssetResolver(root: assets.path, urlPrefix: 'assets', bundlePrefix: 'assets'),
    );
    addTearDown(() async {
      await app.close();
      await assets.delete(recursive: true);
    });
    final handler = app.buildHandler();

    final eventResponse = await handler(_request('GET', '/events'));
    final assetResponse = await handler(_request('GET', '/assets/tauriel.css'));
    expect(eventResponse.statusCode, 200);
    expect(assetResponse.statusCode, 200);
    expect(eventResponse.headers['set-cookie'], isNull);
    expect(assetResponse.headers['set-cookie'], isNull);
    _expectSecurityHeaders(eventResponse);
    _expectSecurityHeaders(assetResponse);
    expect(app.config.host, '127.0.0.1');
    expect(() => const AppConfig(host: '0.0.0.0').validate(), throwsArgumentError);
  });
}
