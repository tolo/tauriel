import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:logging/logging.dart';
import 'package:tauriel_core/tauriel_core.dart';

import 'interrupt_monitor.dart';
import 'native_resolver.dart';
import 'shell_lifecycle.dart';

final _log = Logger('tauriel_ffi.native_shell');

typedef NativeResolverFactory = Future<NativeLibraryResolver> Function();
typedef NativeProcessStarter = Future<Process> Function(String executable, List<String> arguments);
typedef TerminationMonitorFactory = ShellTerminationMonitor Function();

final class NativeShellProcessException implements Exception {
  const NativeShellProcessException({
    required this.path,
    required this.hostArchitecture,
    required this.exitCode,
    required this.stderr,
  });

  final String path;
  final String hostArchitecture;
  final int exitCode;
  final String stderr;

  @override
  String toString() {
    final detail = stderr.isEmpty ? '' : ' Shell detail: $stderr';
    return 'Native tauriel_shell exited unexpectedly with code $exitCode. '
        'Path: $path. Host architecture: $hostArchitecture.$detail';
  }
}

/// Production macOS shell lifecycle backed by a native child process.
final class NativeWebviewShellLifecycle implements ShellLifecycle, ShellFailureSupervisor {
  NativeWebviewShellLifecycle({
    NativeResolverFactory? resolverFactory,
    NativeProcessStarter? processStarter,
    TerminationMonitorFactory? terminationMonitorFactory,
  }) : _resolverFactory = resolverFactory ?? packageNativeLibraryResolver,
       _processStarter = processStarter ?? _startNativeProcess,
       _terminationMonitorFactory = terminationMonitorFactory ?? ProcessSignalShellTerminationMonitor.new;

  final NativeResolverFactory _resolverFactory;
  final NativeProcessStarter _processStarter;
  final TerminationMonitorFactory _terminationMonitorFactory;

  Process? _process;
  ShellTerminationMonitor? _terminationMonitor;
  Future<SendPort>? _supervisorPortFuture;
  Duration? _lastStartupDuration;

  /// Process-start-to-window-ready evidence for the PRD cold-start threshold.
  Duration? get lastStartupDuration => _lastStartupDuration;

  int? get shellProcessId => _process?.pid;

  @override
  Future<SendPort> startFailureSupervisor() {
    return _supervisorPortFuture ??= _startFailureSupervisor();
  }

  Future<SendPort> _startFailureSupervisor() {
    final monitor = _terminationMonitorFactory();
    _terminationMonitor = monitor;
    return monitor.start();
  }

  @override
  Future<ShellExit> open({required AppConfig config, required Uri initialUrl, required Duration startupElapsed}) async {
    final nativeClock = Stopwatch()..start();
    final resolver = await _resolverFactory();
    final shellPath = resolver.resolveShell();
    final arguments = <String>[
      '--url',
      initialUrl.toString(),
      '--title',
      config.title,
      '--width',
      config.width.toString(),
      '--height',
      config.height.toString(),
      if (config.debug) '--debug',
    ];

    late final Process process;
    try {
      process = await _processStarter(shellPath, arguments);
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(resolver.classifyShellLaunchFailure(path: shellPath, cause: error), stackTrace);
    }
    _process = process;

    final stderrLines = <String>[];
    var reachedWindow = false;
    final stdoutDone = process.stdout.drain<void>();
    final stderrDone = process.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
      stderrLines.add(line);
      if (stderrLines.length > 20) {
        stderrLines.removeAt(0);
      }
      if (!reachedWindow && line.startsWith('TAURIEL_SHELL_WINDOW_OPEN ')) {
        reachedWindow = true;
        _lastStartupDuration = startupElapsed + nativeClock.elapsed;
        _log.info('Native Webview opened after ${_lastStartupDuration!.inMilliseconds} ms');
      } else {
        _log.fine(line);
      }
    }).asFuture<void>();

    await startFailureSupervisor();
    await _terminationMonitor!.attach(process);
    final exitCode = await process.exitCode;
    await Future.wait([stdoutDone, stderrDone]);
    final reason = await _terminationMonitor!.reasonAfterExit();
    if (reason == ShellTerminationReason.interrupt) {
      return ShellExit.interrupt;
    }
    if (reason == ShellTerminationReason.serverFailure) {
      return ShellExit.serverFailure;
    }
    if (exitCode == 0 && reachedWindow) {
      return ShellExit.windowClosed;
    }
    throw NativeShellProcessException(
      path: shellPath,
      hostArchitecture: resolver.hostArchitecture,
      exitCode: exitCode,
      stderr: stderrLines.join('\n'),
    );
  }

  @override
  Future<void> close() async {
    try {
      await _terminationMonitor?.stop();
    } finally {
      _terminationMonitor = null;
      _supervisorPortFuture = null;
      final process = _process;
      _process = null;
      if (process != null) {
        await _closeProcess(process);
      }
    }
  }

  @override
  Future<void> terminateApp(ServerIsolateFailure failure) async {
    _log.severe(failure.toString());
    final monitor = _terminationMonitor;
    if (monitor != null) {
      await monitor.terminate(ShellTerminationReason.serverFailure);
    } else {
      _process?.kill(ProcessSignal.sigterm);
    }
  }

  static Future<Process> _startNativeProcess(String executable, List<String> arguments) {
    return Process.start(executable, arguments);
  }

  static Future<void> _closeProcess(Process process) async {
    try {
      await process.stdin.close();
    } on Object catch (error, stackTrace) {
      _log.fine('Unable to close tauriel_shell stdin', error, stackTrace);
    }
    try {
      await process.exitCode.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
    }
  }
}
