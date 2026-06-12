import 'dart:convert';

/// Base response type for Tauriel command handlers.
sealed class TaurielResponse {
  int get status;
  String get contentType;
  String get body;
}

/// HTML fragment response (most common with HTMX).
class HtmlResponse implements TaurielResponse {
  @override
  final int status;
  final String html;

  const HtmlResponse(this.html, {this.status = 200});

  @override
  String get contentType => 'text/html; charset=utf-8';

  @override
  String get body => html;
}

/// JSON response for API-style commands.
class JsonResponse implements TaurielResponse {
  @override
  final int status;
  final Map<String, dynamic> data;

  const JsonResponse(this.data, {this.status = 200});

  @override
  String get contentType => 'application/json; charset=utf-8';

  @override
  String get body => jsonEncode(data);
}

/// Redirect response.
class RedirectResponse implements TaurielResponse {
  final String url;

  const RedirectResponse(this.url);

  @override
  int get status => 302;

  @override
  String get contentType => 'text/plain';

  @override
  String get body => '';
}
