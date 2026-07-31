import 'dart:ffi';

import 'package:ffi/ffi.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

final class _FakeWebviewNativeApi implements WebviewNativeApi {
  final calls = <Object>[];
  Pointer<Void> createdHandle = Pointer<Void>.fromAddress(0x1234);
  int result = 0;

  @override
  Pointer<Void> create(int debug, Pointer<Void> window) {
    calls.add(('create', debug, window.address));
    return createdHandle;
  }

  @override
  int destroy(Pointer<Void> handle) {
    calls.add(('destroy', handle.address));
    return result;
  }

  @override
  int navigate(Pointer<Void> handle, Pointer<Char> url) {
    calls.add(('navigate', handle.address, url.cast<Utf8>().toDartString()));
    return result;
  }

  @override
  int run(Pointer<Void> handle) {
    calls.add(('run', handle.address));
    return result;
  }

  @override
  int setSize(Pointer<Void> handle, int width, int height, int hint) {
    calls.add(('size', handle.address, width, height, hint));
    return result;
  }

  @override
  int setTitle(Pointer<Void> handle, Pointer<Char> title) {
    calls.add(('title', handle.address, title.cast<Utf8>().toDartString()));
    return result;
  }

  @override
  int terminate(Pointer<Void> handle) {
    calls.add(('terminate', handle.address));
    return result;
  }
}

void main() {
  test('webview wrapper creates, configures title/size/debug, navigates to http://127.0.0.1:PORT/, '
      'runs, destroys, and maps native error codes', () {
    final api = _FakeWebviewNativeApi();
    final webview = WebviewSession(api);

    webview.create(debug: false);
    webview.setTitle('Tauriel – native');
    webview.setSize(width: 1200, height: 800);
    webview.navigate(Uri.parse('http://127.0.0.1:43210/'));
    webview.run();
    webview.destroy();

    expect(api.calls, [
      ('create', 0, 0),
      ('title', 0x1234, 'Tauriel – native'),
      ('size', 0x1234, 1200, 800, 0),
      ('navigate', 0x1234, 'http://127.0.0.1:43210/'),
      ('run', 0x1234),
      ('destroy', 0x1234),
    ]);

    final debugApi = _FakeWebviewNativeApi();
    WebviewSession(debugApi).create(debug: true);
    expect(debugApi.calls.single, ('create', 1, 0));

    final nullApi = _FakeWebviewNativeApi()..createdHandle = nullptr;
    expect(
      () => WebviewSession(nullApi).create(debug: false),
      throwsA(
        isA<WebviewException>()
            .having((error) => error.operation, 'operation', 'webview_create')
            .having((error) => error.code, 'code', -1),
      ),
    );

    final failingApi = _FakeWebviewNativeApi()..result = -2;
    final failing = WebviewSession(failingApi)..create(debug: false);
    expect(
      () => failing.setTitle('failure'),
      throwsA(
        isA<WebviewException>()
            .having((error) => error.operation, 'operation', 'webview_set_title')
            .having((error) => error.code, 'code', -2)
            .having((error) => error.toString(), 'message', contains('invalid-argument')),
      ),
    );

    final informationalApi = _FakeWebviewNativeApi()..result = 1;
    final informational = WebviewSession(informationalApi)..create(debug: false);
    expect(informational.run, returnsNormally, reason: 'non-negative Webview codes are not failures');
  });
}
