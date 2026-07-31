import 'dart:async';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:shelf/shelf.dart';
import 'package:trellis/trellis.dart';
import 'package:trellis_shelf/trellis_shelf.dart' as trellis_shelf;

import 'config.dart';
import 'response.dart';

final _log = Logger('tauriel_core.trellis');

/// App-scoped Trellis rendering surface shared by pages and commands.
final class TrellisRenderer {
  TrellisRenderer._({required this.templatesPath, required bool devMode})
    : _debug = devMode,
      _engine = Trellis(
        loader: FileSystemLoader(templatesPath, devMode: devMode),
        devMode: devMode,
      );

  /// Use source templates with file watching and cache invalidation.
  factory TrellisRenderer.development({String templatesPath = 'templates'}) {
    return TrellisRenderer._(templatesPath: templatesPath, devMode: true);
  }

  /// Use `Resources/templates` from an application bundle.
  factory TrellisRenderer.production({String? resourcesPath}) {
    final resources = resourcesPath ?? _defaultResourcesPath();
    return TrellisRenderer._(templatesPath: p.join(resources, 'templates'), devMode: false);
  }

  /// Select the loader rooted for the configured runtime mode.
  factory TrellisRenderer.forConfig(AppConfig config) {
    return config.debug ? TrellisRenderer.development() : TrellisRenderer.production();
  }

  /// Filesystem root used by the Trellis loader.
  final String templatesPath;

  final bool _debug;
  final Trellis _engine;
  Future<void>? _closeFuture;

  /// Render a full page, or [htmxFragment] when Trellis detects an HTMX request.
  Future<Response> renderPage(
    Request request, {
    required String template,
    required Map<String, dynamic> model,
    String? htmxFragment,
  }) {
    return _render(
      request,
      template,
      (boundRequest) => trellis_shelf.renderPage(boundRequest, template, model, htmxFragment: htmxFragment),
    );
  }

  /// Render one named fragment as a command-compatible HTML response.
  Future<HtmlResponse> renderFragment(
    Request request, {
    required String template,
    required String fragment,
    required Map<String, dynamic> model,
  }) async {
    final response = await _render(
      request,
      template,
      (boundRequest) => trellis_shelf.renderFragment(boundRequest, template, fragment, model),
    );
    return HtmlResponse(await response.readAsString(), status: response.statusCode);
  }

  /// Render named fragments in order as a command-compatible HTML response.
  Future<HtmlResponse> renderOobFragments(
    Request request, {
    required String template,
    required List<String> fragments,
    required Map<String, dynamic> model,
  }) async {
    final response = await _render(
      request,
      template,
      (boundRequest) => trellis_shelf.renderOobFragments(boundRequest, template, fragments, model),
    );
    return HtmlResponse(await response.readAsString(), status: response.statusCode);
  }

  /// Release loader watchers and render caches. Safe to call repeatedly.
  Future<void> close() => _closeFuture ??= _engine.close();

  Future<Response> _render(Request request, String template, Future<Response> Function(Request request) render) async {
    try {
      final handler = trellis_shelf.trellisEngine(_engine)(render);
      return await handler(request);
    } catch (error, stackTrace) {
      _log.severe('Template "$template" rendering failed', error, stackTrace);
      final body = _debug
          ? 'Template "$template" failed at "${_resolvedTemplatePath(template)}": $error'
          : 'Internal Server Error';
      return Response.internalServerError(body: body, headers: {'content-type': 'text/html; charset=utf-8'});
    }
  }

  String _resolvedTemplatePath(String template) {
    final fileName = template.endsWith('.html') ? template : '$template.html';
    return p.normalize(p.join(templatesPath, fileName));
  }

  static String _defaultResourcesPath() {
    final contents = p.dirname(p.dirname(Platform.resolvedExecutable));
    return p.join(contents, 'Resources');
  }
}
