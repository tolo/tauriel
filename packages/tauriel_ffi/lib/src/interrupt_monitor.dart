import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

import 'webview.dart';

enum WebviewTerminationReason { interrupt, serverFailure }

/// Terminates `webview_run()` from another isolate on Ctrl+C or server failure.
abstract interface class WebviewTerminationMonitor {
  Future<SendPort> start();

  Future<void> attach({required String libraryPath, required int handleAddress});

  Future<WebviewTerminationReason?> reasonAfterRun();

  Future<void> stop();
}

/// A background actor that calls the thread-safe `webview_terminate()` API.
final class ProcessSignalWebviewTerminationMonitor implements WebviewTerminationMonitor {
  final ReceivePort _events = ReceivePort();
  final Completer<SendPort> _ready = Completer<SendPort>();
  final Completer<void> _attached = Completer<void>();
  final Completer<void> _done = Completer<void>();
  final Completer<WebviewTerminationReason?> _reasonAfterRun = Completer<WebviewTerminationReason?>();
  StreamSubscription<Object?>? _eventSubscription;
  SendPort? _controlPort;
  Isolate? _isolate;

  @override
  Future<SendPort> start() async {
    if (_isolate != null) throw StateError('Webview termination monitor is already running');
    _eventSubscription = _events.listen(_handleEvent);
    _isolate = await Isolate.spawn<SendPort>(
      _terminationMonitorMain,
      _events.sendPort,
      debugName: 'tauriel-webview-termination',
    );
    _controlPort = await _ready.future;
    return _controlPort!;
  }

  @override
  Future<void> attach({required String libraryPath, required int handleAddress}) async {
    final controlPort = _controlPort;
    if (controlPort == null) throw StateError('Webview termination monitor has not started');
    controlPort.send(<Object>[_attachMessage, libraryPath, handleAddress]);
    await _attached.future;
  }

  @override
  Future<WebviewTerminationReason?> reasonAfterRun() {
    _controlPort?.send(_reasonQueryMessage);
    return _reasonAfterRun.future;
  }

  @override
  Future<void> stop() async {
    final isolate = _isolate;
    if (isolate == null) return;
    _controlPort?.send(_stopMessage);
    try {
      await _done.future.timeout(const Duration(seconds: 2));
    } on TimeoutException {
      isolate.kill(priority: Isolate.immediate);
    } finally {
      await _eventSubscription?.cancel();
      _events.close();
      _isolate = null;
    }
  }

  void _handleEvent(Object? message) {
    switch (message) {
      case SendPort():
        if (!_ready.isCompleted) _ready.complete(message);
      case [_errorMessage, final String detail]:
        final error = StateError('Unable to run Webview termination monitor: $detail');
        if (!_ready.isCompleted) {
          _ready.completeError(error);
        } else if (!_attached.isCompleted) {
          _attached.completeError(error);
        }
      case _attachedMessage:
        if (!_attached.isCompleted) _attached.complete();
      case [_reasonMessage, final String reason]:
        if (!_reasonAfterRun.isCompleted) {
          _reasonAfterRun.complete(switch (reason) {
            'interrupt' => WebviewTerminationReason.interrupt,
            'serverFailure' => WebviewTerminationReason.serverFailure,
            _ => null,
          });
        }
      case _doneMessage:
        if (!_done.isCompleted) _done.complete();
    }
  }
}

const _stopMessage = 'stop';
const _attachMessage = 'attach';
const _attachedMessage = 'attached';
const _doneMessage = 'done';
const _errorMessage = 'error';
const _reasonQueryMessage = 'reason-query';
const _reasonMessage = 'reason';

void _terminationMonitorMain(SendPort parent) async {
  final control = ReceivePort();
  StreamSubscription<ProcessSignal>? signalSubscription;
  GeneratedWebviewNativeApi? api;
  Pointer<Void>? handle;
  WebviewTerminationReason? reason;
  var terminationPending = false;

  void terminate() {
    final currentApi = api;
    final currentHandle = handle;
    if (currentApi == null || currentHandle == null) {
      terminationPending = true;
      return;
    }
    currentApi.terminate(currentHandle);
  }

  try {
    signalSubscription = ProcessSignal.sigint.watch().listen((_) {
      reason = WebviewTerminationReason.interrupt;
      terminate();
    });
    parent.send(control.sendPort);
    await for (final message in control) {
      if (message == _stopMessage) break;
      if (message case [_attachMessage, final String libraryPath, final int handleAddress]) {
        api = GeneratedWebviewNativeApi(DynamicLibrary.open(libraryPath));
        handle = Pointer<Void>.fromAddress(handleAddress);
        if (terminationPending) terminate();
        parent.send(_attachedMessage);
      } else if (message == _reasonQueryMessage) {
        parent.send(<Object>[_reasonMessage, reason?.name ?? 'none']);
      } else {
        // Isolate error/exit listeners send their native messages directly here.
        reason = WebviewTerminationReason.serverFailure;
        terminate();
      }
    }
  } catch (error) {
    parent.send(<Object>[_errorMessage, error.toString()]);
  } finally {
    await signalSubscription?.cancel();
    control.close();
    parent.send(_doneMessage);
  }
}
