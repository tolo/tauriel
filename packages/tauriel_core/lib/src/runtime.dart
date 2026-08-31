import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'app.dart';
import 'config.dart';

/// Configures a [TaurielApp] inside the server isolate.
typedef AppSetup = FutureOr<void> Function(TaurielApp app);

/// A failure that prevented the server isolate from completing startup.
class TaurielStartupException implements Exception {
  TaurielStartupException(this.message);

  final String message;

  @override
  String toString() => 'Tauriel startup failed: $message';
}

/// An unexpected server-isolate error or exit after startup.
class ServerIsolateFailure implements Exception {
  ServerIsolateFailure(this.message, {this.stackTrace});

  final String message;
  final String? stackTrace;

  @override
  String toString() => 'Server isolate failed: $message';
}

/// Main-isolate handle for one running Tauriel server isolate.
class TaurielServerProcess {
  TaurielServerProcess._({
    required this.port,
    required Isolate isolate,
    required SendPort controlPort,
    required _ServerMonitor monitor,
  }) : _isolate = isolate,
       _controlPort = controlPort,
       _monitor = monitor;

  final int port;
  final Isolate _isolate;
  final SendPort _controlPort;
  final _ServerMonitor _monitor;
  Future<void>? _shutdownFuture;

  /// Completes only when the server isolate fails or exits unexpectedly.
  Future<ServerIsolateFailure> get unexpectedExit => _monitor.unexpectedFailure;

  /// Spawn the server isolate and wait until its loopback server has bound.
  static Future<TaurielServerProcess> start({
    required AppConfig config,
    required AppSetup setup,
    SendPort? unexpectedExitPort,
  }) async {
    config.validate();

    final monitor = _ServerMonitor();
    monitor.listen();
    late final Isolate isolate;
    try {
      isolate = await Isolate.spawn<_ServerBootstrap>(
        _serverIsolateMain,
        _ServerBootstrap(
          config: config,
          setup: setup,
          statusPort: monitor.statusPort.sendPort,
          unexpectedExitPort: unexpectedExitPort,
        ),
        onError: monitor.errorPort.sendPort,
        onExit: monitor.exitPort.sendPort,
        errorsAreFatal: true,
        debugName: 'tauriel-server',
      );
      if (unexpectedExitPort != null) {
        isolate
          ..addErrorListener(unexpectedExitPort)
          ..addOnExitListener(unexpectedExitPort, response: 'tauriel-server-exit');
      }
    } catch (error) {
      await monitor.dispose();
      throw TaurielStartupException(
        'Unable to send setup to the server isolate. setup must be a top-level or static function: $error',
      );
    }

    try {
      final started = await monitor.started;
      return TaurielServerProcess._(
        port: started.port,
        isolate: isolate,
        controlPort: started.controlPort,
        monitor: monitor,
      );
    } catch (_) {
      monitor.beginShutdown();
      if (!monitor.hasExited) {
        try {
          await monitor.exited.timeout(_startupFailureExitTimeout);
        } on TimeoutException {
          isolate.kill(priority: Isolate.immediate);
        }
      }
      await monitor.dispose();
      rethrow;
    }
  }

  /// Request graceful shutdown. Safe to call repeatedly.
  Future<void> shutdown() => _shutdownFuture ??= _shutdown();

  Future<void> _shutdown() async {
    _monitor.beginShutdown();
    if (!_monitor.hasExited) {
      _controlPort.send(_shutdownMessage);
      try {
        await _monitor.exited.timeout(const Duration(seconds: 5));
      } on TimeoutException {
        _isolate.kill(priority: Isolate.immediate);
        await _monitor.exited.timeout(const Duration(seconds: 1));
      }
    }
    await _monitor.dispose();
  }
}

const _shutdownMessage = 'shutdown';

class _ServerBootstrap {
  const _ServerBootstrap({
    required this.config,
    required this.setup,
    required this.statusPort,
    required this.unexpectedExitPort,
  });

  final AppConfig config;
  final AppSetup setup;
  final SendPort statusPort;
  final SendPort? unexpectedExitPort;
}

class _ServerStarted {
  const _ServerStarted({required this.port, required this.controlPort});

  final int port;
  final SendPort controlPort;
}

class _ServerStartFailed {
  const _ServerStartFailed({required this.error, required this.stackTrace, required this.acknowledgementPort});

  final String error;
  final String stackTrace;
  final SendPort acknowledgementPort;
}

class _ServerRuntimeFailed {
  const _ServerRuntimeFailed({required this.error, required this.stackTrace, required this.acknowledgementPort});

  final String error;
  final String stackTrace;
  final SendPort acknowledgementPort;
}

class _AsyncServerFailure {
  const _AsyncServerFailure(this.error, this.stackTrace);

  final Object error;
  final StackTrace stackTrace;
}

const _startupAcknowledgementTimeout = Duration(seconds: 1);
const _startupFailureExitTimeout = Duration(seconds: 1);
const _startupFallbackDelay = Duration(milliseconds: 100);

void _serverIsolateMain(_ServerBootstrap bootstrap) {
  final asynchronousFailure = Completer<_AsyncServerFailure>();
  runZonedGuarded(() => _runServerIsolate(bootstrap, asynchronousFailure.future), (error, stackTrace) {
    if (!asynchronousFailure.isCompleted) {
      asynchronousFailure.complete(_AsyncServerFailure(error, stackTrace));
    }
  });
}

Future<void> _runServerIsolate(_ServerBootstrap bootstrap, Future<_AsyncServerFailure> asynchronousFailure) async {
  final controlPort = ReceivePort();
  TaurielApp? app;
  var started = false;
  _AsyncServerFailure? runtimeFailure;
  try {
    app = TaurielApp(config: bootstrap.config);
    await Future<void>.sync(() => bootstrap.setup(app!));
    late final int port;
    try {
      port = await app.serve();
    } on SocketException catch (error, stackTrace) {
      final fixedPort = bootstrap.config.port;
      if (fixedPort == null || fixedPort == 0) {
        rethrow;
      }
      Error.throwWithStackTrace(_FixedPortBindFailure(fixedPort, error), stackTrace);
    }
    started = true;
    bootstrap.statusPort.send(_ServerStarted(port: port, controlPort: controlPort.sendPort));

    final event = await Future.any<Object?>([
      controlPort.firstWhere((message) => message == _shutdownMessage),
      asynchronousFailure,
    ]);
    if (event case _AsyncServerFailure()) {
      runtimeFailure = event;
    }
  } catch (error, stackTrace) {
    if (!started) {
      final acknowledgementPort = ReceivePort();
      bootstrap.statusPort.send(
        _ServerStartFailed(
          error: error.toString(),
          stackTrace: stackTrace.toString(),
          acknowledgementPort: acknowledgementPort.sendPort,
        ),
      );
      try {
        await acknowledgementPort.first.timeout(_startupAcknowledgementTimeout);
      } on TimeoutException {
        // The monitor may have terminated; allow this isolate to exit instead of hanging.
      } finally {
        acknowledgementPort.close();
      }
    } else {
      rethrow;
    }
  } finally {
    controlPort.close();
    await app?.close();
  }
  if (runtimeFailure case _AsyncServerFailure(:final error, :final stackTrace)) {
    final acknowledgementPort = ReceivePort();
    bootstrap.unexpectedExitPort?.send(<Object>[error.toString(), stackTrace.toString()]);
    bootstrap.statusPort.send(
      _ServerRuntimeFailed(
        error: error.toString(),
        stackTrace: stackTrace.toString(),
        acknowledgementPort: acknowledgementPort.sendPort,
      ),
    );
    try {
      await acknowledgementPort.first.timeout(_startupAcknowledgementTimeout);
    } on TimeoutException {
      // The parent monitor may already be gone; allow the isolate to exit.
    } finally {
      acknowledgementPort.close();
    }
  }
}

class _FixedPortBindFailure implements Exception {
  const _FixedPortBindFailure(this.port, this.cause);

  final int port;
  final SocketException cause;

  @override
  String toString() {
    return 'Unable to bind fixed port $port. Use AppConfig(port: null) or AppConfig(port: 0) '
        'to auto-assign a port. Underlying error: $cause';
  }
}

class _ServerMonitor {
  final ReceivePort statusPort = ReceivePort();
  final ReceivePort errorPort = ReceivePort();
  final ReceivePort exitPort = ReceivePort();
  final Completer<_ServerStarted> _started = Completer<_ServerStarted>();
  final Completer<ServerIsolateFailure> _unexpectedFailure = Completer<ServerIsolateFailure>();
  final Completer<void> _exited = Completer<void>();

  StreamSubscription<Object?>? _statusSubscription;
  StreamSubscription<Object?>? _errorSubscription;
  StreamSubscription<Object?>? _exitSubscription;
  bool _intentionalShutdown = false;
  bool _exitedBeforeStartup = false;
  ServerIsolateFailure? _startupError;
  Timer? _startupFallbackTimer;
  Future<void>? _disposeFuture;

  Future<_ServerStarted> get started => _started.future;
  Future<ServerIsolateFailure> get unexpectedFailure => _unexpectedFailure.future;
  Future<void> get exited => _exited.future;
  bool get hasExited => _exited.isCompleted;

  void listen() {
    _statusSubscription = statusPort.listen(_handleStatus);
    _errorSubscription = errorPort.listen(_handleError);
    _exitSubscription = exitPort.listen(_handleExit);
  }

  void beginShutdown() {
    _intentionalShutdown = true;
  }

  void _handleStatus(Object? message) {
    switch (message) {
      case _ServerStarted():
        _startupFallbackTimer?.cancel();
        if (!_started.isCompleted) {
          if (_exitedBeforeStartup) {
            _started.completeError(TaurielStartupException('Server isolate exited immediately after startup'));
          } else {
            _started.complete(message);
          }
        }
      case _ServerStartFailed():
        message.acknowledgementPort.send(null);
        _startupFallbackTimer?.cancel();
        if (!_started.isCompleted) {
          _started.completeError(TaurielStartupException(message.error), StackTrace.fromString(message.stackTrace));
        }
      case _ServerRuntimeFailed():
        message.acknowledgementPort.send(null);
        if (!_intentionalShutdown && !_unexpectedFailure.isCompleted) {
          _unexpectedFailure.complete(ServerIsolateFailure(message.error, stackTrace: message.stackTrace));
        }
    }
  }

  void _handleError(Object? message) {
    final failure = _failureFromErrorMessage(message);
    if (!_started.isCompleted) {
      _startupError ??= failure;
      _scheduleStartupFallback();
    } else if (!_intentionalShutdown && !_unexpectedFailure.isCompleted) {
      _unexpectedFailure.complete(failure);
    }
  }

  void _handleExit(Object? _) {
    if (!_exited.isCompleted) {
      _exited.complete();
    }
    if (!_started.isCompleted) {
      _exitedBeforeStartup = true;
      _scheduleStartupFallback();
    } else if (!_intentionalShutdown && !_unexpectedFailure.isCompleted) {
      _unexpectedFailure.complete(ServerIsolateFailure('Server isolate exited unexpectedly'));
    }
  }

  void _scheduleStartupFallback() {
    _startupFallbackTimer ??= Timer(_startupFallbackDelay, () {
      if (_started.isCompleted) {
        return;
      }
      final failure = _startupError;
      if (failure != null) {
        _started.completeError(
          TaurielStartupException(failure.message),
          StackTrace.fromString(failure.stackTrace ?? ''),
        );
      } else if (_exitedBeforeStartup) {
        _started.completeError(TaurielStartupException('Server isolate exited before startup completed'));
      }
    });
  }

  ServerIsolateFailure _failureFromErrorMessage(Object? message) {
    if (message case [final Object? error, final Object? stackTrace]) {
      return ServerIsolateFailure(error.toString(), stackTrace: stackTrace.toString());
    }
    return ServerIsolateFailure(message.toString());
  }

  Future<void> dispose() => _disposeFuture ??= _dispose();

  Future<void> _dispose() async {
    _startupFallbackTimer?.cancel();
    await Future.wait([
      if (_statusSubscription != null) _statusSubscription!.cancel(),
      if (_errorSubscription != null) _errorSubscription!.cancel(),
      if (_exitSubscription != null) _exitSubscription!.cancel(),
    ]);
    statusPort.close();
    errorPort.close();
    exitPort.close();
  }
}
