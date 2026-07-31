import 'dart:async';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:trellis_shelf/trellis_shelf.dart';

const csrfCookieName = '__csrf';
const csrfHeaderName = 'X-CSRF-Token';

const _safeMethods = {'GET', 'HEAD', 'OPTIONS'};
const _trellisProtectedMethods = {'POST', 'PUT', 'PATCH', 'DELETE'};

final _log = Logger('tauriel_core.security');

/// Whether [method] is exempt from CSRF validation by the FR7 contract.
bool isSafeHttpMethod(String method) => _safeMethods.contains(method.toUpperCase());

/// Transport-blind composition over the upstream `trellis_shelf` baseline.
final class TaurielSecurity {
  TaurielSecurity({required this.secret, required this.debug});

  final String secret;
  final bool debug;

  Handler applyCsrf(Handler inner, {required bool Function(Request request) when}) {
    return (request) {
      if (!when(request)) return inner(request);
      return _csrfForRequest(inner, request);
    };
  }

  Handler withHeadersAndErrors(Handler inner) {
    final errors = _errorBoundary(inner);
    return trellisSecurityHeaders(
      csp: const CspBuilder(connectSrc: "'self'", fontSrc: "'self' data:"),
    )(errors);
  }

  Future<Response> _csrfForRequest(Handler inner, Request request) async {
    final downstreamMethod = request.method;
    final canonicalMethod = downstreamMethod.toUpperCase();
    final csrfMethod = isSafeHttpMethod(canonicalMethod)
        ? canonicalMethod
        : _trellisProtectedMethods.contains(canonicalMethod)
        ? canonicalMethod
        : 'POST';
    final adaptMethod = downstreamMethod != csrfMethod;
    var reachedInner = false;
    final secured = trellisCsrf(secret: secret, cookieName: csrfCookieName, headerName: csrfHeaderName)((
      securedRequest,
    ) {
      reachedInner = true;
      return inner(adaptMethod ? _withMethod(securedRequest, downstreamMethod) : securedRequest);
    });

    var csrfRequest = adaptMethod ? _withMethod(request, csrfMethod) : request;
    if (!isSafeHttpMethod(canonicalMethod) && csrfRequest.headers[csrfHeaderName] == null) {
      // Tauriel's sole submitted-token contract is the header. Supplying an
      // empty value keeps upstream validation deterministic and avoids its
      // optional form-body parser for a missing header.
      csrfRequest = csrfRequest.change(headers: {csrfHeaderName: ''});
    }
    final response = await secured(csrfRequest);
    if (!reachedInner && response.statusCode == 403) {
      final body = debug ? 'CSRF validation failed. Reload the page to refresh the security token.' : 'Forbidden';
      return response.change(body: body, headers: {'content-type': 'text/plain; charset=utf-8'});
    }
    return response;
  }

  Handler _errorBoundary(Handler inner) {
    return (request) async {
      try {
        return await inner(request);
      } on HijackException {
        rethrow;
      } catch (error, stackTrace) {
        _log.severe('Security-wrapped handler failed', error, stackTrace);
        return Response.internalServerError(
          body: debug ? 'Request handler failed: $error' : 'Internal Server Error',
          headers: {'content-type': 'text/plain; charset=utf-8'},
        );
      }
    };
  }
}

Request _withMethod(Request request, String method) {
  return Request(
    method,
    request.requestedUri,
    protocolVersion: request.protocolVersion,
    headers: request.headersAll,
    handlerPath: request.handlerPath,
    url: request.url,
    body: request.read(),
    context: request.context,
  );
}
