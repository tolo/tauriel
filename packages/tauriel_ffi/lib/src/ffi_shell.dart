import 'dart:io';
import 'dart:isolate';

import 'package:logging/logging.dart';
import 'package:tauriel_core/tauriel_core.dart';

final _log = Logger('tauriel_ffi');

/// Pure Dart FFI shell using the webview C library.
///
/// Architecture:
/// - Main thread: Dart main() -> spawn Shelf isolate -> call webview_run() -> Cocoa owns main thread
/// - Background isolate: Shelf server on 127.0.0.1:PORT
/// - WebView: loads localhost:PORT
class FfiShell {
  final TaurielApp app;

  FfiShell({required this.app});

  /// Run the app with native webview.
  ///
  /// This method blocks the main thread (webview event loop).
  /// The Shelf server runs in a background isolate.
  Future<void> run() async {
    // 1. Start Shelf server in background isolate
    final portReceiver = ReceivePort();
    await Isolate.spawn(
      _shelfIsolateMain,
      _ShelfConfig(sendPort: portReceiver.sendPort, app: app),
    );
    final serverPort = await portReceiver.first as int;
    _log.info('Shelf server started on port $serverPort');

    // 2. Load webview dylib and launch
    // TODO: load libwebview.dylib via DynamicLibrary.open()
    // TODO: create webview, set title/size, navigate to localhost:PORT
    // TODO: call webview_run() (blocks main thread)

    _log.warning('FFI shell not yet implemented — falling back to stdout');
    print('Tauriel server running at http://127.0.0.1:$serverPort');
    print('Open this URL in your browser. Press Ctrl+C to quit.');

    // Keep main isolate alive until signal
    await ProcessSignal.sigint.watch().first;
    exit(0);
  }
}

/// Configuration passed to the Shelf server isolate.
class _ShelfConfig {
  final SendPort sendPort;
  final TaurielApp app;

  _ShelfConfig({required this.sendPort, required this.app});
}

/// Entry point for the Shelf server isolate.
Future<void> _shelfIsolateMain(_ShelfConfig config) async {
  final port = await config.app.serve();
  config.sendPort.send(port);
}
