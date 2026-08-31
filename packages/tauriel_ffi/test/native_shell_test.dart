import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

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

final class _FakeProcess implements Process {
  _FakeProcess({int? exitCode, String stderrText = ''})
    : _stderr = stderrText.isEmpty ? const Stream.empty() : Stream.value(utf8.encode(stderrText)),
      stdin = IOSink(StreamController<List<int>>.broadcast().sink) {
    if (exitCode != null) {
      _exitCode.complete(exitCode);
    }
  }

  final Completer<int> _exitCode = Completer<int>();
  final Stream<List<int>> _stderr;
  final List<ProcessSignal> killedWith = [];

  @override
  final IOSink stdin;

  @override
  Future<int> get exitCode => _exitCode.future;

  @override
  int get pid => 4242;

  @override
  Stream<List<int>> get stderr => _stderr;

  @override
  Stream<List<int>> get stdout => const Stream.empty();

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    killedWith.add(signal);
    if (!_exitCode.isCompleted) {
      _exitCode.complete(signal == ProcessSignal.sigint ? -2 : -15);
    }
    return true;
  }
}

final class _FakeTerminationMonitor implements ShellTerminationMonitor {
  final ReceivePort _events = ReceivePort();
  Process? process;
  ShellTerminationReason? reason;

  @override
  Future<void> attach(Process process) async {
    this.process = process;
  }

  @override
  Future<ShellTerminationReason?> reasonAfterExit() async => reason;

  @override
  Future<SendPort> start() async => _events.sendPort;

  @override
  Future<void> stop() async {
    _events.close();
  }

  @override
  Future<void> terminate(ShellTerminationReason reason) async {
    this.reason ??= reason;
    process?.kill(reason == ShellTerminationReason.interrupt ? ProcessSignal.sigint : ProcessSignal.sigterm);
  }
}

NativeLibraryResolver _resolver() {
  return NativeLibraryResolver(
    packageRoot: '/pub-cache/tauriel_ffi',
    hostArchitecture: 'arm64',
    fileExists: (_) => true,
  );
}

void main() {
  test('S01/S07 shell protocol passes URL, AppConfig, and debug argv then maps a clean child exit', () async {
    final process = _FakeProcess(
      exitCode: 0,
      stderrText: 'TAURIEL_SHELL_WINDOW_OPEN pid=4242 parent=1 url=http://127.0.0.1:43210/\n',
    );
    String? executable;
    List<String>? arguments;
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      processStarter: (path, args) async {
        executable = path;
        arguments = args;
        return process;
      },
      terminationMonitorFactory: _FakeTerminationMonitor.new,
    );

    await lifecycle.startFailureSupervisor();
    final exit = await lifecycle.open(
      config: const AppConfig(title: 'Native Tauriel', width: 900, height: 600, debug: true),
      initialUrl: Uri.parse('http://127.0.0.1:43210/'),
      startupElapsed: const Duration(milliseconds: 25),
    );

    expect(exit, ShellExit.windowClosed);
    expect(executable, endsWith('native/macos-arm64/tauriel_shell'));
    expect(arguments, [
      '--url',
      'http://127.0.0.1:43210/',
      '--title',
      'Native Tauriel',
      '--width',
      '900',
      '--height',
      '600',
      '--debug',
    ]);
    expect(lifecycle.lastStartupDuration, isNotNull);
    expect(lifecycle.lastStartupDuration!, lessThan(const Duration(seconds: 2)));
    await lifecycle.close();
  });

  test('S07 shell protocol omits debug argv when the inspector is disabled', () async {
    final process = _FakeProcess(
      exitCode: 0,
      stderrText: 'TAURIEL_SHELL_WINDOW_OPEN pid=4242 parent=1 url=http://127.0.0.1:43210/\n',
    );
    List<String>? arguments;
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      processStarter: (_, args) async {
        arguments = args;
        return process;
      },
      terminationMonitorFactory: _FakeTerminationMonitor.new,
    );

    await lifecycle.startFailureSupervisor();
    expect(
      await lifecycle.open(
        config: const AppConfig(debug: false),
        initialUrl: Uri.parse('http://127.0.0.1:43210/'),
        startupElapsed: Duration.zero,
      ),
      ShellExit.windowClosed,
    );

    expect(arguments, isNot(contains('--debug')));
    await lifecycle.close();
  });

  test('S02 shell protocol does not start a child when server setup fails', () async {
    var starts = 0;
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      processStarter: (_, _) async {
        starts++;
        return _FakeProcess(exitCode: 0);
      },
      terminationMonitorFactory: _FakeTerminationMonitor.new,
    );

    await expectLater(
      FfiShell(shell: lifecycle).run(config: const AppConfig(), setup: _failingSetup),
      throwsA(
        isA<TaurielStartupException>().having((error) => error.toString(), 'message', contains('startup failed')),
      ),
    );
    expect(starts, 0);
  });

  test('S04 clean shutdown Ctrl+C kills the child and records interrupt', () async {
    final signals = StreamController<ProcessSignal>();
    final monitor = ProcessSignalShellTerminationMonitor(interruptSignals: signals.stream);
    final process = _FakeProcess();
    await monitor.start();
    await monitor.attach(process);

    signals.add(ProcessSignal.sigint);
    await process.exitCode;

    expect(process.killedWith, [ProcessSignal.sigint]);
    expect(await monitor.reasonAfterExit(), ShellTerminationReason.interrupt);
    await monitor.stop();
    await signals.close();
  });

  test('S06 clean shutdown server failure kills the child and records serverFailure', () async {
    final monitor = ProcessSignalShellTerminationMonitor(interruptSignals: const Stream.empty());
    final process = _FakeProcess();
    final failurePort = await monitor.start();
    await monitor.attach(process);

    failurePort.send('synthetic-server-exit');
    await process.exitCode;

    expect(process.killedWith, [ProcessSignal.sigterm]);
    expect(await monitor.reasonAfterExit(), ShellTerminationReason.serverFailure);
    await monitor.stop();
  });

  test('S05 shell protocol reports a non-zero child exit and does not treat it as window close', () async {
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      processStarter: (_, _) async => _FakeProcess(exitCode: -9, stderrText: 'killed'),
      terminationMonitorFactory: _FakeTerminationMonitor.new,
    );

    await lifecycle.startFailureSupervisor();
    await expectLater(
      lifecycle.open(
        config: const AppConfig(),
        initialUrl: Uri.parse('http://127.0.0.1:43210/'),
        startupElapsed: Duration.zero,
      ),
      throwsA(
        isA<NativeShellProcessException>()
            .having((error) => error.exitCode, 'exitCode', -9)
            .having((error) => error.toString(), 'message', contains('tauriel_shell')),
      ),
    );
    await lifecycle.close();
  });

  test('Structural Criterion: Tauriel.run public setup contract remains callable', () async {
    final lifecycle = NativeWebviewShellLifecycle(
      resolverFactory: () async => _resolver(),
      processStarter: (_, _) async =>
          _FakeProcess(exitCode: 0, stderrText: 'TAURIEL_SHELL_WINDOW_OPEN pid=4242 parent=1 url=http://127.0.0.1/\n'),
      terminationMonitorFactory: _FakeTerminationMonitor.new,
    );

    await Tauriel.run(config: const AppConfig(), setup: _servedSetup, shell: lifecycle);
  });
}
