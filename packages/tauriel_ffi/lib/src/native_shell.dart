import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';

import 'package:logging/logging.dart';
import 'package:tauriel_core/tauriel_core.dart';

import 'interrupt_monitor.dart';
import 'native_resolver.dart';
import 'shell_lifecycle.dart';
import 'webview.dart';

final _log = Logger('tauriel_ffi.native_shell');

typedef NativeResolverFactory = Future<NativeLibraryResolver> Function();
typedef WebviewWindowFactory = WebviewWindow Function(DynamicLibrary library);
typedef TerminationMonitorFactory = WebviewTerminationMonitor Function();

/// Production macOS shell that synchronously yields the main thread to Cocoa.
final class NativeWebviewShellLifecycle implements ShellLifecycle, ShellFailureSupervisor {
  NativeWebviewShellLifecycle({
    NativeResolverFactory? resolverFactory,
    WebviewWindowFactory? windowFactory,
    TerminationMonitorFactory? terminationMonitorFactory,
  }) : _resolverFactory = resolverFactory ?? packageNativeLibraryResolver,
       _windowFactory = windowFactory ?? WebviewSession.fromLibrary,
       _terminationMonitorFactory = terminationMonitorFactory ?? ProcessSignalWebviewTerminationMonitor.new;

  final NativeResolverFactory _resolverFactory;
  final WebviewWindowFactory _windowFactory;
  final TerminationMonitorFactory _terminationMonitorFactory;

  WebviewWindow? _window;
  WebviewTerminationMonitor? _terminationMonitor;
  Future<SendPort>? _supervisorPortFuture;
  Duration? _lastStartupDuration;

  /// Process-start-to-navigation evidence for the PRD cold-start threshold.
  Duration? get lastStartupDuration => _lastStartupDuration;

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
    final library = resolver.open();
    final window = _windowFactory(library);
    _window = window;

    window.create(debug: config.debug);
    window.setTitle(config.title);
    window.setSize(width: config.width, height: config.height);
    window.navigate(initialUrl);
    _lastStartupDuration = startupElapsed + nativeClock.elapsed;
    _log.info('Native Webview navigated after ${_lastStartupDuration!.inMilliseconds} ms');

    await startFailureSupervisor();
    await _terminationMonitor!.attach(
      libraryPath: resolver.libraryPathFor(resolver.hostArchitecture),
      handleAddress: window.handleAddress,
    );

    window.run();
    return switch (await _terminationMonitor!.reasonAfterRun()) {
      WebviewTerminationReason.interrupt => ShellExit.interrupt,
      WebviewTerminationReason.serverFailure => ShellExit.serverFailure,
      null => ShellExit.windowClosed,
    };
  }

  @override
  Future<void> close() async {
    try {
      await _terminationMonitor?.stop();
    } finally {
      _terminationMonitor = null;
      _supervisorPortFuture = null;
      final window = _window;
      _window = null;
      window?.destroy();
    }
  }

  @override
  Future<void> terminateApp(ServerIsolateFailure failure) async {
    _log.severe(failure.toString());
    _window?.terminate();
  }
}
