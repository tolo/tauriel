import 'dart:io';

Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8876);
  stdout.writeln('READY');
  await for (final request in server) {
    if (request.method == 'GET' && request.uri.path == '/') {
      request.response.headers
        ..contentType = ContentType.html
        ..add('set-cookie', '__probe=wk-ok; Path=/; HttpOnly; SameSite=Strict');
      request.response.write('''<!doctype html><script>
        fetch('/check', {method: 'POST', credentials: 'same-origin'})
          .then((response) => response.text())
          .then((result) => window.webkit.messageHandlers.probe.postMessage(result))
          .catch((error) => window.webkit.messageHandlers.probe.postMessage('ERROR:' + error));
      </script>''');
    } else if (request.method == 'POST' && request.uri.path == '/check') {
      final cookie = request.headers.value('cookie') ?? '';
      request.response.write(cookie.contains('__probe=wk-ok') ? 'COOKIE_OK' : 'COOKIE_MISSING:$cookie');
    } else {
      request.response.statusCode = HttpStatus.notFound;
    }
    await request.response.close();
  }
}
