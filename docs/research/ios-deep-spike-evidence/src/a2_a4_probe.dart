import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';
import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';

@Native<Void Function(Pointer<Utf8>)>(symbol: 'TaurielProbeReport')
external void _nativeReport(Pointer<Utf8> message);

@Native<Void Function()>(symbol: 'TaurielProbeWaitForCancel')
external void _nativeWaitForCancel();

void _report(String message) {
  final pointer = message.toNativeUtf8();
  try {
    _nativeReport(pointer);
  } finally {
    malloc.free(pointer);
  }
}

String _assetPath(String name) => '${File(Platform.resolvedExecutable).parent.path}/$name';

const _pageScript = r'''
const post = value => webkit.messageHandlers.a4.postMessage(value);
post('page-loaded');
document.addEventListener('htmx:after:sse:connection', event => {
  post('sse-connected-' + event.detail.connection.attempt);
});
document.addEventListener('probe-event', event => {
  post('named-event-' + JSON.parse(event.detail.data).source);
});
document.addEventListener('htmx:sse:error', () => post('sse-error'));
''';

String _pageHtml(Request _) => '''
<!doctype html>
<html>
  <head>
    <meta charset="utf-8">
    <script defer src="/assets/htmax.min.js"></script>
    <script defer src="/probe.js"></script>
  </head>
  <body hx-ext="sse" hx-sse:connect="/events">
    <main id="probe">A4 localhost fallback</main>
  </body>
</html>
''';

Future<Response> _mountedAssets(Request request) async {
  if (request.method != 'GET') return Response.notFound('Not Found');
  switch (request.url.path) {
    case '':
      return Response.ok(_pageHtml(request), headers: {'content-type': 'text/html; charset=utf-8'});
    case 'assets/htmax.min.js':
      return Response.ok(
        File(_assetPath('htmax.min.js')).openRead(),
        headers: {'content-type': 'text/javascript; charset=utf-8'},
      );
    case 'probe.js':
      return Response.ok(_pageScript, headers: {'content-type': 'text/javascript; charset=utf-8'});
    default:
      return Response.notFound('Not Found');
  }
}

@pragma('vm:entry-point', 'call')
Future<void> runStageA(
  String commandMethod,
  String commandUri,
  String eventsUri,
  String cookieHeader,
  String csrfHeader,
) async {
  final app = TaurielApp(
    config: const AppConfig(
      title: 'Stage A',
      debug: true,
      csrfSecret: 'stage-a-spike-secret-0123456789abcdef',
    ),
  );
  app.command('probe', (context) {
    app.emit('probe-event', {'source': 'command'});
    return const HtmlResponse('<span id="command-result">A2 command ok</span>');
  });
  app.mount(_mountedAssets, security: MountSecurity.guest);
  final handler = app.buildHandler();

  final events = await handler(Request('GET', Uri.parse(eventsUri)));
  final sseFrame = Completer<String>();
  final sseBuffer = StringBuffer();
  final subscription = events.read().transform(utf8.decoder).listen((chunk) {
    sseBuffer.write(chunk);
    final value = sseBuffer.toString();
    if (!sseFrame.isCompleted && value.contains('event: probe-event') && value.contains('"source":"command"')) {
      sseFrame.complete(value);
    }
  });

  final commandResponse = await handler(
    Request(
      commandMethod,
      Uri.parse(commandUri),
      headers: {'cookie': cookieHeader, 'x-csrf-token': csrfHeader},
    ),
  );
  final commandBody = await commandResponse.readAsString();
  final frame = await sseFrame.future.timeout(const Duration(seconds: 5));
  _report('A2_COMMAND_RESPONSE status=${commandResponse.statusCode} body=$commandBody');
  _report('A2_SSE_CHUNK base64=${base64Encode(utf8.encode(frame))}');
  _nativeWaitForCancel();
  await subscription.cancel();
  _report('A2_SSE_CANCELLED hostRequested=true');
  final directPass =
      identical(handler, app.buildHandler()) &&
      commandResponse.statusCode == 200 &&
      commandBody.contains('A2 command ok') &&
      frame.contains('event: probe-event');
  _report(
    'A2_DIRECT ${directPass ? 'VALIDATED' : 'REFUTED'} '
    'handlerCached=${identical(handler, app.buildHandler())} commandStatus=${commandResponse.statusCode} '
    'namedSse=${frame.contains('event: probe-event')} '
    'hostMarshalled=true fields=method,commandUri,eventsUri,cookie,csrf '
    'responseMarshalled=true cancellationMarshalled=true',
  );

  final port = await app.serve();
  _report('A4_PORT $port host=${app.config.host} sameHandler=${identical(handler, app.buildHandler())}');
  Timer.periodic(const Duration(milliseconds: 250), (_) {
    app.emit('probe-event', {'source': 'command'});
  });
}

void main() {}
