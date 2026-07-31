import 'package:shelf/shelf.dart';

Future<Map<String, String>> csrfHeaders(Handler handler) async {
  final response = await handler(Request('GET', Uri.parse('http://localhost/')));
  final setCookie = response.headers['set-cookie'];
  if (setCookie == null) throw StateError('security middleware did not issue __csrf');
  final signed = setCookie.split(';').first.substring('__csrf='.length);
  final raw = signed.substring(0, signed.indexOf('.'));
  return {'cookie': '__csrf=$signed', 'x-csrf-token': raw};
}

Map<String, String> withCsrf(Map<String, String> csrf, [Map<String, String> headers = const {}]) => {
  ...headers,
  ...csrf,
};
