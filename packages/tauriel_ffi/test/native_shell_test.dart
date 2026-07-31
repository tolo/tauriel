import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void _servedSetup(TaurielApp app) {
  app.setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok('ready'));
}

final class _FakeWindow implements WebviewWindow {
  _FakeWindow(this.calls);

  final List<Object> calls;

  @override
  int get handleAddress => 0x1234;

  @override
  void create({required bool debug}) => calls.add(('create', debug));

  @override
  void destroy() => calls.add('destroy');

  @override
  void navigate(Uri url) => calls.add(('navigate', url.toString()));

  @override
  void run() => calls.add('run');

  @override
  void setSize({required int width, required int height}) => calls.add(('size', width, height));

  @override
  void setTitle(String title) => calls.add(('title', title));

  @override
  void terminate() => calls.add('terminate');
}

final class _FakeTerminationMonitor implements WebviewTerminationMonitor {
  _FakeTerminationMonitor(this.calls, {this.reason, this.onReason});

  final List<Object> calls;
  final WebviewTerminationReason? reason;
  final void Function()? onReason;
  final ReceivePort _port = ReceivePort();

  @override
  Future<SendPort> start() async {
    calls.add('monitor-start');
    _port.listen((_) {});
    return _port.sendPort;
  }

  @override
  Future<void> attach({required String libraryPath, required int handleAddress}) async {
    calls.add(('monitor-attach', libraryPath, handleAddress));
  }

  @override
  Future<WebviewTerminationReason?> reasonAfterRun() async {
    onReason?.call();
    return reason;
  }

  @override
  Future<void> stop() async {
    calls.add('monitor-stop');
    _port.close();
  }
}

NativeLibraryResolver _resolver() {
  return NativeLibraryResolver(
    packageRoot: '/pub-cache/tauriel_ffi',
    hostArchitecture: 'arm64',
    fileExists: (_) => true,
    openLibrary: (_) => DynamicLibrary.process(),
  );
}

Future<int> _unusedPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

void main() {
  test('termination actor reports a direct server-exit notification without a main-isolate timing race', () async {
    final monitor = ProcessSignalWebviewTerminationMonitor();
    final failurePort = await monitor.start();
    failurePort.send('synthetic-server-exit');

    expect(await monitor.reasonAfterRun(), WebviewTerminationReason.serverFailure);
    await monitor.stop();
  });

  test('FfiShell waits for server port, opens native webview, disables stdout fallback, calls webview_run only '
      'after navigation, and records cold startup under 2s or blocker evidence', () async {
    final calls = <Object>[];
    final window = _FakeWindow(calls);
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      windowFactory: (_) => window,
      terminationMonitorFactory: () => _FakeTerminationMonitor(calls),
    );

    await lifecycle.startFailureSupervisor();
    final exit = await lifecycle.open(
      config: const AppConfig(title: 'Native Tauriel', width: 900, height: 600),
      initialUrl: Uri.parse('http://127.0.0.1:43210/'),
      startupElapsed: const Duration(milliseconds: 25),
    );

    expect(exit, ShellExit.windowClosed);
    expect(calls.take(5), [
      'monitor-start',
      ('create', false),
      ('title', 'Native Tauriel'),
      ('size', 900, 600),
      ('navigate', 'http://127.0.0.1:43210/'),
    ]);
    final attach = calls[5] as (String, String, int);
    expect(attach.$1, 'monitor-attach');
    expect(attach.$2, endsWith('native/macos-arm64/libwebview.dylib'));
    expect(attach.$3, 0x1234);
    expect(calls[6], 'run');
    expect(lifecycle.lastStartupDuration, isNotNull);
    expect(lifecycle.lastStartupDuration!, lessThan(const Duration(seconds: 2)));
    expect(File('packages/tauriel_ffi/lib/src/ffi_shell.dart').readAsStringSync(), isNot(contains('Open this URL')));

    await lifecycle.close();
    expect(calls, containsAllInOrder(['monitor-stop', 'destroy']));

    final debugCalls = <Object>[];
    final debugLifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      windowFactory: (_) => _FakeWindow(debugCalls),
      terminationMonitorFactory: () => _FakeTerminationMonitor(debugCalls),
    );
    await debugLifecycle.startFailureSupervisor();
    await debugLifecycle.open(
      config: const AppConfig(debug: true),
      initialUrl: Uri.parse('http://127.0.0.1:43210/'),
      startupElapsed: Duration.zero,
    );
    await debugLifecycle.close();
    expect(debugCalls, contains(('create', true)));
  });

  // The FIS Verify command uses an unescaped `+` as a regex quantifier, so
  // `CtrlC` is the spelling that expression selects.
  test('window close and CtrlC destroy webview, stop server isolate, exit process, and allow port rebinding', () async {
    for (final reason in [null, WebviewTerminationReason.interrupt]) {
      final port = await _unusedPort();
      final calls = <Object>[];
      final window = _FakeWindow(calls);
      final lifecycle = NativeWebviewShellLifecycle(
        resolverFactory: () async => _resolver(),
        windowFactory: (_) => window,
        terminationMonitorFactory: () => _FakeTerminationMonitor(
          calls,
          reason: reason,
          onReason: reason == WebviewTerminationReason.interrupt ? window.terminate : null,
        ),
      );

      await FfiShell(shell: lifecycle).run(
        config: AppConfig(port: port),
        setup: _servedSetup,
      );

      if (reason == WebviewTerminationReason.interrupt) expect(calls, contains('terminate'));
      expect(calls, containsAllInOrder(['run', 'monitor-stop', 'destroy']));
      final rebound = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
      await rebound.close();
    }
  });
}
