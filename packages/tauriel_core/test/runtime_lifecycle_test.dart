import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:test/test.dart';

void _noopSetup(TaurielApp app) {}

void _statefulSetup(TaurielApp app) {
  final state = <String, Object?>{'isolate': Isolate.current.debugName, 'count': 1};

  app.setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok(jsonEncode(state)));
}

void _throwingSetup(TaurielApp app) {
  throw StateError('setup exploded');
}

void _exitDuringSetup(TaurielApp app) {
  Isolate.exit();
}

class _StaticSetup {
  static void configure(TaurielApp app) {}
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
  group('Tauriel.run setup contract', () {
    test('accepts top-level and static setup functions', () async {
      for (final setup in <AppSetup>[_noopSetup, _StaticSetup.configure]) {
        final process = await TaurielServerProcess.start(config: const AppConfig(), setup: setup);
        await process.shutdown();
      }
    });

    test('rejects an unsendable setup before startup with actionable guidance', () async {
      final receivePort = ReceivePort();
      try {
        void setup(TaurielApp app) {
          receivePort.sendPort.send(app.config.title);
        }

        await expectLater(
          TaurielServerProcess.start(config: const AppConfig(), setup: setup),
          throwsA(
            isA<TaurielStartupException>().having(
              (error) => error.toString(),
              'message',
              contains('top-level or static'),
            ),
          ),
        );
      } finally {
        receivePort.close();
      }
    });
  });

  group('AppConfig lifecycle validation', () {
    test('accepts absent, null, and zero ports as auto-assignment', () {
      const AppConfig().validate();
      const AppConfig(port: null).validate();
      const AppConfig(port: 0).validate();
    });

    test('rejects fixed ports outside 1024-65535', () {
      expect(
        () => const AppConfig(port: 1023).validate(),
        throwsA(isA<ArgumentError>().having((error) => error.message, 'message', contains('1024-65535'))),
      );
      expect(
        () => const AppConfig(port: 65536).validate(),
        throwsA(isA<ArgumentError>().having((error) => error.message, 'message', contains('1024-65535'))),
      );
    });

    test('rejects non-loopback hosts', () {
      expect(
        () => const AppConfig(host: '0.0.0.0').validate(),
        throwsA(isA<ArgumentError>().having((error) => error.message, 'message', contains('127.0.0.1'))),
      );
    });

    test('successful auto-assignment serves on loopback', () async {
      final app = TaurielApp(config: const AppConfig());
      final port = await app.serve();
      try {
        expect(await _get(Uri.parse('http://127.0.0.1:$port/')), 'Not Found');
      } finally {
        await app.close();
      }
    });
  });

  group('server isolate bootstrap', () {
    test('installs the debug asset resolver for public server-isolate startup', () async {
      final process = await TaurielServerProcess.start(config: const AppConfig(debug: true), setup: _noopSetup);
      try {
        final css = await _get(Uri.parse('http://127.0.0.1:${process.port}/assets/tauriel.css'));
        expect(css, contains('--tauriel-color-background'));
      } finally {
        await process.shutdown();
      }
    });

    test('constructs captured setup state in the named server isolate', () async {
      final process = await TaurielServerProcess.start(config: const AppConfig(), setup: _statefulSetup);
      try {
        final body = await Future.any<String>([
          _get(Uri.parse('http://127.0.0.1:${process.port}/')),
          process.unexpectedExit.then((failure) => throw failure),
        ]);
        expect(jsonDecode(body), {'isolate': 'tauriel-server', 'count': 1});
      } finally {
        await process.shutdown();
      }
    });

    test('always reports the detailed setup failure before startup completes', () async {
      for (var attempt = 0; attempt < 20; attempt++) {
        await expectLater(
          TaurielServerProcess.start(config: const AppConfig(), setup: _throwingSetup),
          throwsA(
            isA<TaurielStartupException>().having(
              (error) => error.toString(),
              'message',
              'Tauriel startup failed: Bad state: setup exploded',
            ),
          ),
        );
      }
    });

    test('bounds the generic fallback when an isolate exits without startup status', () async {
      final elapsed = Stopwatch()..start();
      await expectLater(
        TaurielServerProcess.start(
          config: const AppConfig(),
          setup: _exitDuringSetup,
        ).timeout(const Duration(seconds: 2)),
        throwsA(
          isA<TaurielStartupException>().having(
            (error) => error.toString(),
            'message',
            'Tauriel startup failed: Server isolate exited before startup completed',
          ),
        ),
      );
      elapsed.stop();

      expect(elapsed.elapsed, greaterThanOrEqualTo(const Duration(milliseconds: 50)));
      expect(elapsed.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('reports fixed-port bind failures before startup completes', () async {
      final occupied = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      try {
        for (var attempt = 0; attempt < 10; attempt++) {
          await expectLater(
            TaurielServerProcess.start(
              config: AppConfig(port: occupied.port),
              setup: _noopSetup,
            ),
            throwsA(
              isA<TaurielStartupException>()
                  .having((error) => error.toString(), 'message', contains('${occupied.port}'))
                  .having((error) => error.toString(), 'message', contains('AppConfig(port: null)'))
                  .having((error) => error.toString(), 'message', contains('AppConfig(port: 0)'))
                  .having((error) => error.toString(), 'message', contains('SocketException')),
            ),
          );
        }
      } finally {
        await occupied.close();
      }
    });
  });

  group('runtime clean shutdown', () {
    test('closes EventBus resources idempotently', () async {
      final app = TaurielApp(config: const AppConfig());
      final events = app.events.stream.toList();

      await app.close();
      await app.close();

      expect(await events, isEmpty);
    });

    test('is idempotent and releases the server port', () async {
      final process = await TaurielServerProcess.start(config: const AppConfig(), setup: _noopSetup);
      final port = process.port;

      await process.shutdown();
      await process.shutdown();

      final rebound = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
    });
  });
}
