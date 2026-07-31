import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

Handler _recordingHandler(List<String> calls, String name, {String? handles}) {
  return (request) {
    calls.add(name);
    if (request.url.path == handles) {
      return Response.ok(name);
    }
    return Response.notFound('not handled by $name');
  };
}

Future<String> _get(Uri uri) async {
  final client = HttpClient();
  try {
    final request = await client.getUrl(uri);
    final response = await request.close();
    return await response.transform(utf8.decoder).join();
  } finally {
    client.close(force: true);
  }
}

void main() {
  group('transport blind route slots', () {
    test('uses one ordered cascade with mounted-handler fall-through', () async {
      final calls = <String>[];
      final app = TaurielApp(config: const AppConfig());
      app.setSecurityMiddleware((inner) {
        return (request) {
          calls.add('security');
          return inner(request);
        };
      });
      app
        ..setRouteHandler(TaurielRouteSlot.commands, _recordingHandler(calls, 'commands'))
        ..setRouteHandler(TaurielRouteSlot.pages, _recordingHandler(calls, 'pages'))
        ..setRouteHandler(TaurielRouteSlot.events, _recordingHandler(calls, 'events'))
        ..setRouteHandler(TaurielRouteSlot.frameworkAssets, _recordingHandler(calls, 'framework-assets'))
        ..mount(_recordingHandler(calls, 'mounted'))
        ..setRouteHandler(TaurielRouteSlot.appAssets, _recordingHandler(calls, 'app-assets', handles: 'fallback'));

      final response = await app.buildHandler()(Request('GET', Uri.parse('http://localhost/fallback')));

      expect(await response.readAsString(), 'app-assets');
      expect(calls, ['security', 'commands', 'pages', 'events', 'framework-assets', 'mounted', 'app-assets']);
    });

    test('mounted handler serves its routes before app assets', () async {
      final calls = <String>[];
      final app = TaurielApp(config: const AppConfig());
      app
        ..mount(_recordingHandler(calls, 'mounted', handles: 'external'), security: MountSecurity.guest)
        ..setRouteHandler(TaurielRouteSlot.appAssets, _recordingHandler(calls, 'app-assets', handles: 'external'));

      final response = await app.buildHandler()(Request('GET', Uri.parse('http://localhost/external')));

      expect(await response.readAsString(), 'mounted');
      expect(calls, ['mounted']);
      expect(app.mountedHandlerSecurity, MountSecurity.guest);
    });

    test('direct invocation and loopback serving consume the same handler', () async {
      final app = TaurielApp(config: const AppConfig());
      app.setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok('shared'));
      final handler = app.buildHandler();

      final direct = await handler(Request('GET', Uri.parse('http://localhost/')));
      expect(await direct.readAsString(), 'shared');
      expect(identical(handler, app.buildHandler()), isTrue);

      final port = await app.serve();
      try {
        expect(await _get(Uri.parse('http://127.0.0.1:$port/')), 'shared');
      } finally {
        await app.close();
      }
    });

    test('returns a final 404 when every configured slot falls through', () async {
      final app = TaurielApp(config: const AppConfig());
      final response = await app.buildHandler()(Request('GET', Uri.parse('http://localhost/missing')));
      expect(response.statusCode, HttpStatus.notFound);
    });
  });
}
