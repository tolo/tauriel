import 'dart:async';

import 'package:logging/logging.dart';
import 'package:tauriel_core/tauriel_core.dart';

import 'native_shell.dart';
import 'shell_lifecycle.dart';

final _log = Logger('tauriel_ffi');

/// Coordinates the native-capable shell with the core server isolate.
class FfiShell {
  FfiShell({ShellLifecycle? shell}) : _shell = shell ?? NativeWebviewShellLifecycle();

  final ShellLifecycle _shell;

  Future<void> run({required AppConfig config, required AppSetup setup}) async {
    final startupClock = Stopwatch()..start();
    config.validate();
    final failurePort = switch (_shell) {
      ShellFailureSupervisor supervisor => await supervisor.startFailureSupervisor(),
      _ => null,
    };
    late final TaurielServerProcess server;
    try {
      server = await TaurielServerProcess.start(config: config, setup: setup, unexpectedExitPort: failurePort);
    } catch (error, stackTrace) {
      try {
        await _shell.close();
      } catch (cleanupError, cleanupStackTrace) {
        _log.warning('Native shell cleanup failed after server startup failed', cleanupError, cleanupStackTrace);
      }
      Error.throwWithStackTrace(error, stackTrace);
    }
    Object? primaryError;
    StackTrace? primaryStackTrace;
    try {
      final initialUrl = Uri.parse('http://${AppConfig.loopbackHost}:${server.port}/');
      final outcome = await Future.any<_RuntimeOutcome>([
        _shell
            .open(config: config, initialUrl: initialUrl, startupElapsed: startupClock.elapsed)
            .then<_RuntimeOutcome>(_ShellStopped.new),
        server.unexpectedExit.then<_RuntimeOutcome>(_ServerStopped.new),
      ]);

      if (outcome case _ServerStopped(:final failure)) {
        await _shell.terminateApp(failure);
        throw failure;
      }
      if (outcome case _ShellStopped(reason: ShellExit.serverFailure)) {
        final failure = await server.unexpectedExit.timeout(const Duration(seconds: 2));
        await _shell.terminateApp(failure);
        throw failure;
      }
    } catch (error, stackTrace) {
      primaryError = error;
      primaryStackTrace = stackTrace;
    }
    try {
      await _shell.close();
    } catch (error, stackTrace) {
      if (primaryError == null) {
        primaryError = error;
        primaryStackTrace = stackTrace;
      } else {
        _log.warning('Native shell cleanup failed after runtime failed', error, stackTrace);
      }
    }
    try {
      await server.shutdown();
    } catch (error, stackTrace) {
      if (primaryError == null) {
        primaryError = error;
        primaryStackTrace = stackTrace;
      } else {
        _log.warning('Server cleanup failed after runtime failed', error, stackTrace);
      }
    }
    if (primaryError != null) {
      Error.throwWithStackTrace(primaryError, primaryStackTrace!);
    }
  }
}

/// Public runtime entrypoint for native-capable Tauriel apps.
abstract final class Tauriel {
  static Future<void> run({required AppConfig config, required AppSetup setup, ShellLifecycle? shell}) {
    return FfiShell(shell: shell).run(config: config, setup: setup);
  }
}

sealed class _RuntimeOutcome {
  const _RuntimeOutcome();
}

class _ShellStopped extends _RuntimeOutcome {
  const _ShellStopped(this.reason);

  final ShellExit reason;
}

class _ServerStopped extends _RuntimeOutcome {
  const _ServerStopped(this.failure);

  final ServerIsolateFailure failure;
}
