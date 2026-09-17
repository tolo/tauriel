import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;
import 'package:tauriel_core/tauriel_core.dart';

@Native<Void Function(Pointer<Utf8>)>(symbol: 'StageBReport')
external void _nativeReport(Pointer<Utf8> message);

@Native<Void Function(Bool, Bool)>(symbol: 'StageBReady')
external void _nativeReady(bool aot, bool entropy);

@Native<Void Function(Int64, Int32, Pointer<Utf8>)>(symbol: 'StageBResponse')
external void _nativeResponse(int id, int status, Pointer<Utf8> mime);

@Native<Void Function(Int64, Pointer<Uint8>, IntPtr)>(symbol: 'StageBChunk')
external void _nativeChunk(int id, Pointer<Uint8> bytes, int length);

@Native<Void Function(Int64)>(symbol: 'StageBFinish')
external void _nativeFinish(int id);

@Native<Void Function(Int32, Int32)>(symbol: 'StageBLocalhostPort')
external void _nativeLocalhostPort(int port, int generation);

final _clock = Stopwatch()..start();
final _schemeSubscriptions = <int, StreamSubscription<List<int>>>{};
TaurielApp? _app;
Handler? _handler;
HttpServer? _localhostServer;
String _mode = 'scheme';
int _eventConnections = 0;
int _localhostGeneration = 0;
int _heartbeat = 0;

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
const post = value => webkit.messageHandlers.stageB.postMessage(value);
post('page-rendered');
document.addEventListener('htmx:after:sse:connection', event => {
  post('sse-connected-' + event.detail.connection.attempt);
});
document.addEventListener('probe-event', event => {
  const data = JSON.parse(event.detail.data);
  post('named-event-' + data.connection);
});
document.addEventListener('htmx:sse:error', () => post('sse-error'));
''';

String _pageHtml() =>
    '''
<!doctype html>
<html>
  <head>
    <meta charset="utf-8">
    <meta name="viewport" content="width=device-width, initial-scale=1">
    <script defer src="/assets/htmax.min.js"></script>
    <script defer src="/stage-b.js"></script>
  </head>
  <body hx-ext="sse" hx-sse:connect="/events">
    <main><h1>Stage B device probe</h1><p id="transport">$_mode</p></main>
  </body>
</html>
''';

Future<Response> _assets(Request request) async {
  if (request.method != 'GET') return Response.notFound('Not Found');
  return switch (request.url.path) {
    '' => Response.ok(_pageHtml(), headers: {'content-type': 'text/html; charset=utf-8'}),
    'assets/htmax.min.js' => Response.ok(
      File(_assetPath('htmax.min.js')).openRead(),
      headers: {'content-type': 'text/javascript; charset=utf-8'},
    ),
    'stage-b.js' => Response.ok(_pageScript, headers: {'content-type': 'text/javascript; charset=utf-8'}),
    _ => Response.notFound('Not Found'),
  };
}

@pragma('vm:entry-point', 'call')
void startStageB(String mode) {
  unawaited(_start(mode));
}

Future<void> _start(String mode) async {
  _mode = mode;
  final entropyValue = Random.secure().nextInt(1 << 32);
  _report('B1_ENTROPY VALIDATED value=$entropyValue');

  final app = TaurielApp(config: const AppConfig(title: 'Stage B', debug: true));
  app.mount(_assets, security: MountSecurity.guest);
  _app = app;
  _handler = app.buildHandler();
  _report('B1_HANDLER_READY cached=${identical(_handler, app.buildHandler())}');

  Timer.periodic(const Duration(milliseconds: 250), (_) {
    _heartbeat++;
    _report('B3_DART_HEARTBEAT seq=$_heartbeat monotonicMs=${_clock.elapsedMilliseconds}');
  });

  if (_mode == 'localhost') {
    await _startLocalhost();
  }
  _nativeReady(true, true);
}

@pragma('vm:entry-point', 'call')
void handleSchemeRequest(int id, String method, String uri) {
  unawaited(_handleSchemeRequest(id, method, uri));
}

Future<void> _handleSchemeRequest(int id, String method, String uri) async {
  final handler = _handler;
  if (handler == null) {
    _report('B2_REQUEST_ERROR id=$id detail=handler-not-ready');
    return;
  }
  final requestUri = Uri.parse(uri);
  final response = await handler(Request(method, requestUri));
  final mime = (response.headers['content-type'] ?? 'application/octet-stream').toNativeUtf8();
  try {
    _nativeResponse(id, response.statusCode, mime);
  } finally {
    malloc.free(mime);
  }

  final isEvents = requestUri.path == '/events';
  final connection = isEvents ? ++_eventConnections : 0;
  if (isEvents) {
    _report('B2_SSE_DART_CONNECTED id=$id connection=$connection');
    Timer(const Duration(milliseconds: 300), () {
      _app?.emit('probe-event', {'connection': connection});
    });
  }

  late StreamSubscription<List<int>> subscription;
  var forcedFinish = false;
  subscription = response.read().listen(
    (chunk) {
      final bytes = calloc<Uint8>(chunk.length);
      try {
        bytes.asTypedList(chunk.length).setAll(0, chunk);
        _nativeChunk(id, bytes, chunk.length);
      } finally {
        calloc.free(bytes);
      }
      if (isEvents && connection == 1 && !forcedFinish && utf8.decode(chunk).contains('event: probe-event')) {
        forcedFinish = true;
        _report('B2_SSE_DART_FORCE_RECONNECT id=$id connection=1');
        Timer(const Duration(milliseconds: 100), () async {
          await subscription.cancel();
          _schemeSubscriptions.remove(id);
          _nativeFinish(id);
        });
      }
    },
    onError: (Object error, StackTrace stackTrace) {
      _report('B2_STREAM_ERROR id=$id detail=$error');
      _schemeSubscriptions.remove(id);
      _nativeFinish(id);
    },
    onDone: () {
      if (!forcedFinish) {
        _schemeSubscriptions.remove(id);
        _nativeFinish(id);
      }
    },
  );
  _schemeSubscriptions[id] = subscription;
}

@pragma('vm:entry-point', 'call')
void cancelSchemeRequest(int id) {
  final subscription = _schemeSubscriptions.remove(id);
  if (subscription != null) {
    unawaited(subscription.cancel());
    _report('B3_SCHEME_DART_CANCELLED id=$id lifecycle=true');
  }
}

@pragma('vm:entry-point', 'call')
void handleLifecycle(int state) {
  _report('B3_DART_LIFECYCLE state=$state seq=$_heartbeat monotonicMs=${_clock.elapsedMilliseconds}');
  if (_mode != 'localhost') return;
  if (state == 1) {
    final server = _localhostServer;
    _localhostServer = null;
    if (server != null) {
      final port = server.port;
      unawaited(server.close(force: true).then((_) => _report('B3_LOCALHOST_CLOSED port=$port')));
    }
  } else if (state == 2 && _localhostServer == null) {
    unawaited(_startLocalhost());
  }
}

Future<void> _startLocalhost() async {
  final handler = _handler;
  if (handler == null) return;
  final server = await shelf_io.serve(handler, InternetAddress.loopbackIPv4, 0);
  _localhostServer = server;
  _localhostGeneration++;
  _report('B3_LOCALHOST_BOUND port=${server.port} generation=$_localhostGeneration');
  _nativeLocalhostPort(server.port, _localhostGeneration);
  Timer.periodic(const Duration(milliseconds: 500), (timer) {
    if (!identical(server, _localhostServer)) {
      timer.cancel();
      return;
    }
    _app?.emit('probe-event', {'connection': _localhostGeneration});
  });
}

void main() {}
