import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'webview.g.dart';

/// Narrow native API seam backed by the generated Webview bindings.
abstract interface class WebviewNativeApi {
  Pointer<Void> create(int debug, Pointer<Void> window);

  int destroy(Pointer<Void> handle);

  int run(Pointer<Void> handle);

  int terminate(Pointer<Void> handle);

  int setTitle(Pointer<Void> handle, Pointer<Char> title);

  int setSize(Pointer<Void> handle, int width, int height, int hint);

  int navigate(Pointer<Void> handle, Pointer<Char> url);
}

/// Generated-binding adapter used by the production shell and native probes.
final class GeneratedWebviewNativeApi implements WebviewNativeApi {
  GeneratedWebviewNativeApi(DynamicLibrary library) : _bindings = WebviewBindings(library);

  final WebviewBindings _bindings;

  @override
  Pointer<Void> create(int debug, Pointer<Void> window) => _bindings.webview_create(debug, window);

  @override
  int destroy(Pointer<Void> handle) => _bindings.webview_destroy(handle).value;

  @override
  int navigate(Pointer<Void> handle, Pointer<Char> url) => _bindings.webview_navigate(handle, url).value;

  @override
  int run(Pointer<Void> handle) => _bindings.webview_run(handle).value;

  @override
  int setSize(Pointer<Void> handle, int width, int height, int hint) =>
      _bindings.webview_set_size(handle, width, height, webview_hint_t.fromValue(hint)).value;

  @override
  int setTitle(Pointer<Void> handle, Pointer<Char> title) => _bindings.webview_set_title(handle, title).value;

  @override
  int terminate(Pointer<Void> handle) => _bindings.webview_terminate(handle).value;
}

/// Operations required by the macOS shell lifecycle.
abstract interface class WebviewWindow {
  int get handleAddress;

  void create({required bool debug});

  void setTitle(String title);

  void setSize({required int width, required int height});

  void navigate(Uri url);

  void run();

  void terminate();

  void destroy();
}

/// Dart-friendly, ownership-safe wrapper over the generated C bindings.
final class WebviewSession implements WebviewWindow {
  WebviewSession(this._api);

  factory WebviewSession.fromLibrary(DynamicLibrary library) {
    return WebviewSession(GeneratedWebviewNativeApi(library));
  }

  final WebviewNativeApi _api;
  Pointer<Void>? _handle;

  @override
  int get handleAddress => _requireHandle().address;

  @override
  void create({required bool debug}) {
    if (_handle != null) {
      throw const WebviewException(operation: 'webview_create', code: -3);
    }
    final handle = _api.create(debug ? 1 : 0, nullptr);
    if (handle == nullptr) {
      throw const WebviewException(operation: 'webview_create', code: -1);
    }
    _handle = handle;
  }

  @override
  void setTitle(String title) {
    _withNativeString(title, (pointer) {
      _check('webview_set_title', _api.setTitle(_requireHandle(), pointer));
    });
  }

  @override
  void setSize({required int width, required int height}) {
    _check('webview_set_size', _api.setSize(_requireHandle(), width, height, 0));
  }

  @override
  void navigate(Uri url) {
    _withNativeString(url.toString(), (pointer) {
      _check('webview_navigate', _api.navigate(_requireHandle(), pointer));
    });
  }

  @override
  void run() {
    _check('webview_run', _api.run(_requireHandle()));
  }

  @override
  void terminate() {
    final handle = _handle;
    if (handle != null) {
      _check('webview_terminate', _api.terminate(handle));
    }
  }

  @override
  void destroy() {
    final handle = _handle;
    if (handle == null) return;
    _handle = null;
    _check('webview_destroy', _api.destroy(handle));
  }

  Pointer<Void> _requireHandle() {
    final handle = _handle;
    if (handle == null) {
      throw const WebviewException(operation: 'webview_handle', code: -3);
    }
    return handle;
  }
}

/// One failed Webview C operation with its stable upstream error code.
final class WebviewException implements Exception {
  const WebviewException({required this.operation, required this.code});

  final String operation;
  final int code;

  @override
  String toString() => '$operation failed with ${_errorLabel(code)} ($code)';
}

void _check(String operation, int result) {
  if (result < 0) {
    throw WebviewException(operation: operation, code: result);
  }
}

void _withNativeString(String value, void Function(Pointer<Char> pointer) use) {
  final pointer = value.toNativeUtf8();
  try {
    use(pointer.cast());
  } finally {
    calloc.free(pointer);
  }
}

String _errorLabel(int code) {
  return switch (code) {
    -5 => 'missing-dependency',
    -4 => 'canceled',
    -3 => 'invalid-state',
    -2 => 'invalid-argument',
    -1 => 'unspecified-error',
    0 => 'ok',
    1 => 'duplicate',
    2 => 'not-found',
    _ => 'unknown-error',
  };
}
