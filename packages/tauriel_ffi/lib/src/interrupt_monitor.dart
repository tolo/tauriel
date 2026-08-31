import 'dart:async';
import 'dart:io';
import 'dart:isolate';

enum ShellTerminationReason { interrupt, serverFailure }

/// Routes Ctrl+C and server-isolate failure notifications to the shell child.
abstract interface class ShellTerminationMonitor {
  Future<SendPort> start();

  Future<void> attach(Process process);

  Future<void> terminate(ShellTerminationReason reason);

  Future<ShellTerminationReason?> reasonAfterExit();

  Future<void> stop();
}

final class ProcessSignalShellTerminationMonitor implements ShellTerminationMonitor {
  ProcessSignalShellTerminationMonitor({Stream<ProcessSignal>? interruptSignals})
    : _interruptSignals = interruptSignals ?? ProcessSignal.sigint.watch();

  final Stream<ProcessSignal> _interruptSignals;
  ReceivePort? _serverEvents;
  StreamSubscription<Object?>? _serverSubscription;
  StreamSubscription<ProcessSignal>? _signalSubscription;
  Process? _process;
  ShellTerminationReason? _reason;

  @override
  Future<SendPort> start() async {
    if (_serverEvents != null) {
      throw StateError('Shell termination monitor is already running');
    }
    final events = ReceivePort();
    _serverEvents = events;
    _serverSubscription = events.listen((_) {
      unawaited(terminate(ShellTerminationReason.serverFailure));
    });
    _signalSubscription = _interruptSignals.listen((_) {
      unawaited(terminate(ShellTerminationReason.interrupt));
    });
    return events.sendPort;
  }

  @override
  Future<void> attach(Process process) async {
    if (_serverEvents == null) {
      throw StateError('Shell termination monitor has not started');
    }
    _process = process;
    final reason = _reason;
    if (reason != null) {
      _kill(process, reason);
    }
  }

  @override
  Future<void> terminate(ShellTerminationReason reason) async {
    _reason ??= reason;
    final process = _process;
    if (process != null) {
      _kill(process, _reason!);
    }
  }

  @override
  Future<ShellTerminationReason?> reasonAfterExit() async => _reason;

  @override
  Future<void> stop() async {
    await _signalSubscription?.cancel();
    await _serverSubscription?.cancel();
    _serverEvents?.close();
    _signalSubscription = null;
    _serverSubscription = null;
    _serverEvents = null;
    _process = null;
  }

  static void _kill(Process process, ShellTerminationReason reason) {
    final signal = switch (reason) {
      ShellTerminationReason.interrupt => ProcessSignal.sigint,
      ShellTerminationReason.serverFailure => ProcessSignal.sigterm,
    };
    process.kill(signal);
  }
}
