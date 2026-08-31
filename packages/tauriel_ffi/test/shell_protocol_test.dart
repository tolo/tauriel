import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void _servedSetup(TaurielApp app) {
  app.setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok('ready'));
}

void _failingSetup(TaurielApp app) {
  throw StateError('startup failed');
}

void _crashingSetup(TaurielApp app) {
  Timer(const Duration(milliseconds: 100), () {
    throw StateError('server crashed');
  });
}

class _FakeShell implements ShellLifecycle {
  _FakeShell({this.exitReason = ShellExit.windowClosed, this.onOpen, this.holdOpen = false, this.closeError});

  final ShellExit exitReason;
  final Future<void> Function(Uri uri)? onOpen;
  final bool holdOpen;
  final Object? closeError;
  final Completer<void> opened = Completer<void>();
  final Completer<ShellExit> _heldOpen = Completer<ShellExit>();

  Uri? navigatedTo;
  bool closed = false;
  ServerIsolateFailure? terminationFailure;

  @override
  Future<ShellExit> open({required AppConfig config, required Uri initialUrl, required Duration startupElapsed}) async {
    navigatedTo = initialUrl;
    if (!opened.isCompleted) {
      opened.complete();
    }
    await onOpen?.call(initialUrl);
    if (holdOpen) {
      return _heldOpen.future;
    }
    return exitReason;
  }

  @override
  Future<void> close() async {
    closed = true;
    if (!_heldOpen.isCompleted) {
      _heldOpen.complete(exitReason);
    }
    final error = closeError;
    if (error != null) {
      throw error;
    }
  }

  @override
  Future<void> terminateApp(ServerIsolateFailure failure) async {
    terminationFailure = failure;
  }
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

Future<int> _unusedPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

Future<void> _expectPortReleased(int port) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (true) {
    try {
      final rebound = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
      return;
    } on SocketException {
      if (DateTime.now().isAfter(deadline)) rethrow;
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }
}

void main() {
  group('shell protocol waits for server handshake', () {
    test('navigates only after the loopback handler is serving', () async {
      var servedBody = '';
      final shell = _FakeShell(
        onOpen: (uri) async {
          servedBody = await _get(uri);
        },
      );

      await Tauriel.run(config: const AppConfig(), setup: _servedSetup, shell: shell);

      expect(shell.navigatedTo?.host, '127.0.0.1');
      expect(servedBody, 'ready');
    });

    test('does not open a window when setup fails', () async {
      final shell = _FakeShell();

      await expectLater(
        Tauriel.run(config: const AppConfig(), setup: _failingSetup, shell: shell),
        throwsA(isA<TaurielStartupException>()),
      );

      expect(shell.navigatedTo, isNull);
    });

    test('startup failure remains primary when shell cleanup also fails', () async {
      final shell = _FakeShell(closeError: StateError('shell close failed'));

      try {
        await Tauriel.run(config: const AppConfig(), setup: _failingSetup, shell: shell);
        fail('Expected server startup to fail');
      } catch (error, stackTrace) {
        expect(error, isA<TaurielStartupException>());
        expect(error.toString(), contains('startup failed'));
        expect(error.toString(), isNot(contains('shell close failed')));
        expect(stackTrace.toString(), contains('_failingSetup'));
      }

      expect(shell.closed, isTrue);
      expect(shell.navigatedTo, isNull);
    });

    test(
      'S06 clean shutdown turns an unexpected server-isolate crash into terminate-app and releases the port',
      () async {
        final port = await _unusedPort();
        final shell = _FakeShell(holdOpen: true);

        await expectLater(
          Tauriel.run(
            config: AppConfig(port: port),
            setup: _crashingSetup,
            shell: shell,
          ).timeout(const Duration(seconds: 5)),
          throwsA(isA<ServerIsolateFailure>()),
        );

        expect(shell.terminationFailure.toString(), contains('server crashed'));
        expect(shell.closed, isTrue);
        await _expectPortReleased(port);
      },
    );

    test('S06 runtime failure remains primary when shell cleanup also fails', () async {
      final port = await _unusedPort();
      final shell = _FakeShell(holdOpen: true, closeError: StateError('shell close failed'));

      try {
        await Tauriel.run(
          config: AppConfig(port: port),
          setup: _crashingSetup,
          shell: shell,
        ).timeout(const Duration(seconds: 5));
        fail('Expected the server isolate to fail');
      } catch (error) {
        expect(error, isA<ServerIsolateFailure>());
        expect(error.toString(), contains('server crashed'));
        expect(error.toString(), isNot(contains('shell close failed')));
      }

      expect(shell.closed, isTrue);
      await _expectPortReleased(port);
    });

    test(
      'S06 clean shutdown preserves a server failure reported by a blocking native shell and releases the port',
      () async {
        final port = await _unusedPort();
        final shell = _FakeShell(exitReason: ShellExit.serverFailure);

        await expectLater(
          Tauriel.run(
            config: AppConfig(port: port),
            setup: _crashingSetup,
            shell: shell,
          ).timeout(const Duration(seconds: 5)),
          throwsA(isA<ServerIsolateFailure>()),
        );

        expect(shell.terminationFailure.toString(), contains('server crashed'));
        await _expectPortReleased(port);
      },
    );
  });

  group('runtime protocol clean shutdown', () {
    test('shell close failure still releases the server port', () async {
      final port = await _unusedPort();
      final shell = _FakeShell(closeError: StateError('shell close failed'));

      await expectLater(
        Tauriel.run(
          config: AppConfig(port: port),
          setup: _servedSetup,
          shell: shell,
        ),
        throwsA(isA<StateError>().having((error) => error.message, 'message', 'shell close failed')),
      );

      final rebound = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
    });

    for (final reason in [ShellExit.windowClosed, ShellExit.interrupt]) {
      test('$reason releases the bound port and closes the shell', () async {
        final port = await _unusedPort();
        final shell = _FakeShell(exitReason: reason);

        await Tauriel.run(
          config: AppConfig(port: port),
          setup: _servedSetup,
          shell: shell,
        );

        expect(shell.closed, isTrue);
        final rebound = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
        await rebound.close();
      });
    }
  });
}
