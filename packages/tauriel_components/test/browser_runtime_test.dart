@TestOn('browser')
library;

import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:test/test.dart';
import 'package:web/web.dart';

JSAny? _property(JSObject object, String name) => object.getProperty<JSAny?>(name.toJS);

JSObject _objectProperty(JSObject object, String name) => _property(object, name)! as JSObject;

String _stringProperty(JSObject object, String name) => (_property(object, name)! as JSString).toDart;

num _numberProperty(JSObject object, String name) => (_property(object, name)! as JSNumber).toDartDouble;

Future<JSAny?> _promise(JSObject object, String method, [List<JSAny?> arguments = const []]) {
  final promise = object.callMethodVarArgs<JSPromise<JSAny?>>(method.toJS, arguments);
  return promise.toDart;
}

JSObject _jsObject(Map<String, Object?> value) => value.jsify()! as JSObject;

void main() {
  test('tauriel.js browser hooks update and preserve the DOM without fragment refresh headers', () async {
    final htmx = _objectProperty(window, 'htmx');
    final tauriel = _objectProperty(window, 'Tauriel');

    final request = _jsObject({'method': 'POST', 'headers': <String, String>{}});
    document.dispatchEvent(
      CustomEvent(
        'htmx:config:request',
        CustomEventInit(
          detail: _jsObject({
            'ctx': {'request': request},
          }),
        ),
      ),
    );
    final headers = _objectProperty(request, 'headers');
    final requestId = _stringProperty(headers, 'X-Tauriel-Request-ID');
    expect(_stringProperty(headers, 'X-CSRF-Token'), 'browser-test-csrf');
    expect(requestId, isNot(isEmpty));
    final config = _objectProperty(htmx, 'config');
    final sse = _objectProperty(config, 'sse');
    expect((_property(sse, 'pauseOnBackground')! as JSBoolean).toDart, isFalse);
    expect(_property(_objectProperty(htmx, 'live'), 'q'), isNotNull);

    final suppressed = await _promise(tauriel, 'refreshPage', [
      _jsObject({'requestId': requestId}),
    ]);
    expect((suppressed! as JSBoolean).toDart, isFalse);

    final update = Completer<JSObject>();
    document.addEventListener(
      'tauriel:dom-updated',
      ((Event event) {
        if (!update.isCompleted) update.complete(_objectProperty(event, 'detail'));
      }).toJS,
    );
    document.dispatchEvent(
      CustomEvent(
        'stream-action',
        CustomEventInit(
          detail: _jsObject({
            'value': jsonEncode({'action': 'append', 'target': 'items', 'html': '<li id="streamed">Streamed</li>'}),
          }),
        ),
      ),
    );
    final updateDetail = await update.future.timeout(const Duration(seconds: 2));
    expect(document.querySelector('#streamed'), isNotNull);
    expect(_numberProperty(updateDetail, 'elapsedMs'), lessThan(100));

    window.scrollTo(0.toJS, 500);
    final permanentBefore = document.querySelector('#permanent');
    final inputBefore = document.querySelector('#filter')! as HTMLInputElement;
    inputBefore.focus();
    inputBefore.setSelectionRange(1, 4);
    final scrollBefore = window.scrollY;
    await _promise(tauriel, 'applyStreamAction', [
      _jsObject({
        'action': 'morph',
        'target': 'morph-target',
        'html':
            '<section id="morph-target"><div id="permanent" data-permanent><input id="filter" '
            'value="server replacement"></div><p id="morph-copy">After morph</p></section>',
      }),
    ]);
    final inputAfter = document.querySelector('#filter')! as HTMLInputElement;
    expect(document.querySelector('#morph-copy')!.textContent, 'After morph');
    expect(document.querySelector('#permanent'), permanentBefore);
    expect(document.activeElement, inputAfter);
    expect(inputAfter.value, 'browser state');
    expect(inputAfter.selectionStart, 1);
    expect(inputAfter.selectionEnd, 4);
    expect(window.scrollY, scrollBefore);

    window.callMethod<JSAny?>('__installTaurielReconnectMock'.toJS);
    document.dispatchEvent(
      CustomEvent(
        'htmx:sse:after:connection',
        CustomEventInit(
          detail: _jsObject({
            'connection': {'attempt': 1},
          }),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    final reconnect = _objectProperty(window, '__taurielReconnectState');
    expect(_numberProperty(reconnect, 'fetches'), 1);
    expect(_numberProperty(reconnect, 'swaps'), 1);
    expect(_objectProperty(reconnect, 'headers').has('HX-Request'), isFalse);
    window.callMethod<JSAny?>('__restoreTaurielReconnectMock'.toJS);

    await Future.any([
      window.customElements.whenDefined('wa-icon').toDart,
      Future<void>.delayed(
        const Duration(seconds: 2),
        () => throw StateError('Web Awesome wa-icon did not load from vendored assets'),
      ),
    ]);
    await Future<void>.delayed(const Duration(milliseconds: 30));
    expect(_numberProperty(_objectProperty(window, '__taurielExternalFetches'), 'length'), 0);
  });
}
