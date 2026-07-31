import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:logging/logging.dart';
import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'asset_resolver.dart';
import 'command.dart';
import 'config.dart';
import 'event_bus.dart';
import 'route_slots.dart';
import 'security.dart';
import 'trellis_renderer.dart';

final _log = Logger('tauriel_core');

/// Builds the template model for one registered page request.
typedef PageModel = FutureOr<Map<String, dynamic>> Function(Request request);

/// Side-effect-free ownership check for unsafe requests to a custom route slot.
typedef UnsafeRouteMatcher = bool Function(Request request);

/// Main Tauriel application.
///
/// Manages the Shelf HTTP server, command registry, SSE event bus,
/// and static asset serving.
///
/// Commands are auto-routed as `POST /command/{name}`.
class TaurielApp {
  final AppConfig config;
  final CommandRegistry _commands = CommandRegistry();
  final EventBus _events = EventBus();
  final Map<TaurielRouteSlot, Handler> _routeHandlers = {};
  final Set<TaurielRouteSlot> _customRouteSlots = {};
  final Map<TaurielRouteSlot, UnsafeRouteMatcher> _unsafeRouteMatchers = {};
  final Map<String, _PageRegistration> _pages = {};
  final AssetResolver _assetResolver;
  final TaurielSecurity _security;

  Handler? _mountedHandler;
  MountSecurity _mountedHandlerSecurity = MountSecurity.baseline;
  Middleware? _securityMiddleware;
  TrellisRenderer? _renderer;
  Handler? _builtHandler;
  HttpServer? _server;
  Future<void>? _closeFuture;

  TaurielApp({required this.config, TrellisRenderer? renderer, AssetResolver? assetResolver})
    : _renderer = renderer,
      _assetResolver = assetResolver ?? assetResolverForConfig(config),
      _security = TaurielSecurity(secret: config.csrfSecret ?? _generateCsrfSecret(), debug: config.debug);

  /// Register a command callable from HTMX via `POST /command/{name}`.
  void command(String name, CommandHandler handler) {
    _commands.register(name, handler);
  }

  /// Emit an event to all connected SSE clients.
  void emit(String event, Object data) {
    _events.emit(event, data);
  }

  /// Ask connected clients to refresh, preserving the originating request id.
  ///
  /// The S05 browser runtime owns re-fetch/morph, scroll and focus restoration,
  /// and `data-permanent` preservation after receiving this signal.
  void refresh({Request? request}) {
    _events.refresh(requestId: _requestId(request));
  }

  /// Emit one action from Tauriel's capped stream-action vocabulary.
  void streamAction(String action, {String? target, String? html, Request? request}) {
    _events.streamAction(action, target: target, html: html, requestId: _requestId(request));
  }

  void append({required String target, required String html}) => streamAction('append', target: target, html: html);

  void prepend({required String target, required String html}) => streamAction('prepend', target: target, html: html);

  void before({required String target, required String html}) => streamAction('before', target: target, html: html);

  void after({required String target, required String html}) => streamAction('after', target: target, html: html);

  void replace({required String target, required String html}) => streamAction('replace', target: target, html: html);

  void update({required String target, required String html}) => streamAction('update', target: target, html: html);

  void remove({required String target}) => streamAction('remove', target: target);

  void morph({required String target, required String html}) => streamAction('morph', target: target, html: html);

  /// The SSE event stream for clients.
  EventBus get events => _events;

  /// The command registry.
  CommandRegistry get commands => _commands;

  /// App-scoped rendering surface shared by pages and command handlers.
  TrellisRenderer get renderer => _renderer ??= TrellisRenderer.forConfig(config);

  /// Register an exact `GET` page route backed by one Trellis template.
  void page(String path, {required String template, String? htmxFragment, PageModel? model}) {
    _ensureHandlerIsMutable();
    _validatePagePath(path);
    if (template.isEmpty) {
      throw ArgumentError.value(template, 'template', 'must not be empty');
    }
    if (htmxFragment != null && htmxFragment.isEmpty) {
      throw ArgumentError.value(htmxFragment, 'htmxFragment', 'must not be empty');
    }
    if (_pages.containsKey(path)) {
      throw ArgumentError.value(path, 'path', 'is already registered');
    }
    _pages[path] = _PageRegistration(template: template, htmxFragment: htmxFragment, model: model);
  }

  /// Register the handler for a framework-owned route slot.
  ///
  /// A custom slot before a [MountSecurity.guest] mount must provide
  /// [ownsUnsafeRequest] so Tauriel can validate owned mutations before the
  /// handler runs while letting unrelated guest mutations reach the mount.
  void setRouteHandler(TaurielRouteSlot slot, Handler handler, {UnsafeRouteMatcher? ownsUnsafeRequest}) {
    _ensureHandlerIsMutable();
    _routeHandlers[slot] = handler;
    _customRouteSlots.add(slot);
    if (ownsUnsafeRequest == null) {
      _unsafeRouteMatchers.remove(slot);
    } else {
      _unsafeRouteMatchers[slot] = ownsUnsafeRequest;
    }
  }

  /// Set the security middleware that wraps the complete route cascade.
  void setSecurityMiddleware(Middleware middleware) {
    _ensureHandlerIsMutable();
    _securityMiddleware = middleware;
  }

  /// Mount one externally-built Shelf handler before the app asset fallback.
  void mount(Handler handler, {MountSecurity security = MountSecurity.baseline}) {
    _ensureHandlerIsMutable();
    _mountedHandler = handler;
    _mountedHandlerSecurity = security;
  }

  /// The declared security profile for the mounted handler.
  MountSecurity get mountedHandlerSecurity => _mountedHandlerSecurity;

  /// Build the single transport-blind Shelf handler for this app.
  Handler buildHandler() {
    final existing = _builtHandler;
    if (existing != null) {
      return existing;
    }

    _commands.freeze();
    _routeHandlers.putIfAbsent(TaurielRouteSlot.commands, () => _handleCommand);
    _routeHandlers.putIfAbsent(TaurielRouteSlot.events, () => _handleEvents);
    _routeHandlers.putIfAbsent(TaurielRouteSlot.frameworkAssets, () => _handleFrameworkAsset);
    _routeHandlers.putIfAbsent(TaurielRouteSlot.appAssets, () => _handleAppAsset);

    final handler = _mountedHandlerSecurity == MountSecurity.guest && _mountedHandler != null
        ? _buildGuestSecurityHandler()
        : _buildBaselineSecurityHandler();
    _builtHandler = handler;
    return handler;
  }

  Handler _buildBaselineSecurityHandler() {
    var handler = _buildRawCascade(includeMount: true, tokenAwareBaselineMount: true);
    handler = _securityMiddleware?.call(handler) ?? handler;
    handler = _security.applyCsrf(
      handler,
      when: (request) => !isSafeHttpMethod(request.method) || _isTokenDeliveryPath(request),
    );
    return _security.withHeadersAndErrors(handler);
  }

  Handler _buildGuestSecurityHandler() {
    _validateGuestRouteOwnership();
    _log.warning(
      'Mounted handler uses MountSecurity.guest; guest owns CSRF, headers, and errors. '
      'Tauriel still enforces loopback binding.',
    );

    var cascade = Cascade();
    for (final slot in TaurielRouteSlot.values) {
      if (slot == TaurielRouteSlot.pages && _pages.isNotEmpty) {
        cascade = cascade.add(
          _secureGuestOwnedSlot(_handlePage, ownsUnsafe: _isRegisteredPageRequest, deliverToken: true),
        );
      }

      if (slot == TaurielRouteSlot.appAssets) {
        cascade = cascade.add(_mountedHandler!);
      }

      final routeHandler = _routeHandlers[slot];
      if (routeHandler != null) {
        cascade = cascade.add(
          _secureGuestOwnedSlot(
            routeHandler,
            ownsUnsafe: (request) => _slotOwnsUnsafeRequest(slot, request),
            deliverToken: slot == TaurielRouteSlot.pages || slot == TaurielRouteSlot.appAssets,
          ),
        );
      }
    }
    cascade = cascade.add(_secureGuestOwnedSlot((request) => Response.notFound('Not Found'), ownsUnsafe: (_) => true));
    return cascade.handler;
  }

  Handler _buildRawCascade({required bool includeMount, bool tokenAwareBaselineMount = false}) {
    var cascade = Cascade();
    for (final slot in TaurielRouteSlot.values) {
      if (slot == TaurielRouteSlot.pages && _pages.isNotEmpty) {
        cascade = cascade.add(_handlePage);
      }

      if (slot == TaurielRouteSlot.appAssets) {
        var mountedHandler = includeMount ? _mountedHandler : null;
        if (mountedHandler != null) {
          if (tokenAwareBaselineMount) {
            mountedHandler = _security.applyCsrf(
              mountedHandler,
              when: (request) => isSafeHttpMethod(request.method) && !_isTokenDeliveryPath(request),
            );
          }
          cascade = cascade.add(mountedHandler);
        }
      }

      final routeHandler = _routeHandlers[slot];
      if (routeHandler != null) {
        cascade = cascade.add(routeHandler);
      }
    }
    cascade = cascade.add((request) => Response.notFound('Not Found'));
    return cascade.handler;
  }

  Handler _secureGuestOwnedSlot(
    Handler handler, {
    required bool Function(Request request) ownsUnsafe,
    bool deliverToken = false,
  }) {
    var secured = handler;
    secured = _security.applyCsrf(
      secured,
      when: (request) =>
          isSafeHttpMethod(request.method) ? deliverToken && _isTokenDeliveryPath(request) : ownsUnsafe(request),
    );
    secured = _securityMiddleware?.call(secured) ?? secured;
    return _security.withHeadersAndErrors(secured);
  }

  bool _slotOwnsUnsafeRequest(TaurielRouteSlot slot, Request request) {
    if (slot == TaurielRouteSlot.appAssets) return true;
    if (_customRouteSlots.contains(slot)) return _unsafeRouteMatchers[slot]!(request);
    final pathSegments = request.url.pathSegments;
    return switch (slot) {
      TaurielRouteSlot.commands => pathSegments.firstOrNull == 'command',
      TaurielRouteSlot.pages => _isRegisteredPageRequest(request),
      TaurielRouteSlot.events => request.url.path == 'events',
      TaurielRouteSlot.frameworkAssets => pathSegments.firstOrNull == 'assets',
      TaurielRouteSlot.appAssets => true,
    };
  }

  void _validateGuestRouteOwnership() {
    final ambiguous = _customRouteSlots
        .where((slot) => slot != TaurielRouteSlot.appAssets && !_unsafeRouteMatchers.containsKey(slot))
        .toList();
    if (ambiguous.isEmpty) return;
    throw StateError(
      'MountSecurity.guest requires ownsUnsafeRequest for custom pre-mount route slots: '
      '${ambiguous.map((slot) => slot.name).join(', ')}',
    );
  }

  bool _isRegisteredPageRequest(Request request) {
    final path = request.url.path.isEmpty ? '/' : '/${request.url.path}';
    return _pages.containsKey(path);
  }

  bool _isTokenDeliveryPath(Request request) {
    if (!isSafeHttpMethod(request.method)) return false;
    final path = request.url.path.isEmpty ? '/' : '/${request.url.path}';
    return path == '/' || _pages.containsKey(path);
  }

  /// Start the HTTP server. Returns the assigned port.
  Future<int> serve() async {
    config.validate();
    if (_server != null) {
      throw StateError('TaurielApp is already serving');
    }

    final handler = buildHandler();
    final server = await shelf_io.serve(handler, config.host, config.bindPort);
    _server = server;
    return server.port;
  }

  /// Close server and event resources. Repeated calls share one cleanup.
  Future<void> close() => _closeFuture ??= _close();

  Future<void> _close() async {
    final server = _server;
    _server = null;
    final renderer = _renderer;
    await Future.wait([
      if (server != null) server.close(force: true),
      _events.close(),
      if (renderer != null) renderer.close(),
    ]);
  }

  Future<Response> _handlePage(Request request) async {
    if (request.method != 'GET') {
      return Response.notFound('Not Found');
    }

    final path = request.url.path.isEmpty ? '/' : '/${request.url.path}';
    final registration = _pages[path];
    if (registration == null) {
      return Response.notFound('Not Found');
    }

    try {
      final model = await registration.model?.call(request) ?? const <String, dynamic>{};
      return await renderer.renderPage(
        request,
        template: registration.template,
        model: model,
        htmxFragment: registration.htmxFragment,
      );
    } catch (error, stackTrace) {
      _log.severe('Page model for template "${registration.template}" failed', error, stackTrace);
      final body = config.debug ? 'Page template "${registration.template}" failed: $error' : 'Internal Server Error';
      return Response.internalServerError(body: body, headers: {'content-type': 'text/html; charset=utf-8'});
    }
  }

  Future<Response> _handleCommand(Request request) async {
    final pathSegments = request.url.pathSegments;
    if (request.method != 'POST' || pathSegments.length != 2 || pathSegments.first != 'command') {
      return Response.notFound('Not Found');
    }

    final handler = _commands.get(pathSegments[1]);
    if (handler == null) {
      return Response.notFound('Not Found');
    }

    try {
      final rawBody = await request.readAsString();
      final contentType = request.headers['content-type']?.split(';').first.trim().toLowerCase();
      final params = contentType == 'application/x-www-form-urlencoded'
          ? Uri.splitQueryString(rawBody, encoding: utf8)
          : const <String, String>{};
      final jsonBody = contentType == 'application/json' && rawBody.isNotEmpty ? jsonDecode(rawBody) : null;
      final context = CommandContext(
        request: request,
        params: params,
        jsonBody: jsonBody,
        rawBody: rawBody,
        headers: request.headers,
      );
      final response = await handler(context);
      return Response(
        response.status,
        body: response.body,
        headers: {'content-type': response.contentType, ...response.headers},
      );
    } catch (error, stackTrace) {
      _log.severe('Command "${pathSegments[1]}" failed', error, stackTrace);
      return Response.internalServerError(body: config.debug ? error.toString() : 'Internal Server Error');
    }
  }

  Response _handleEvents(Request request) {
    if (request.method != 'GET' || request.url.path != 'events') {
      return Response.notFound('Not Found');
    }

    late StreamSubscription<AppEvent> subscription;
    late StreamController<List<int>> controller;
    controller = StreamController<List<int>>(
      onListen: () {
        subscription = _events.stream.listen(
          (event) => controller.add(utf8.encode(event.toSse())),
          onError: controller.addError,
          onDone: controller.close,
        );
        controller.add(utf8.encode(': connected\n\n'));
      },
      onPause: () => subscription.pause(),
      onResume: () => subscription.resume(),
      onCancel: () => subscription.cancel(),
    );
    return Response.ok(
      controller.stream,
      headers: {'content-type': 'text/event-stream; charset=utf-8', 'cache-control': 'no-cache'},
      context: const {'shelf.io.buffer_output': false},
    );
  }

  Future<Response> _handleFrameworkAsset(Request request) async {
    if (request.method != 'GET' || !request.url.path.startsWith('assets/')) {
      return Response.notFound('Not Found');
    }
    return _assetResponse(request.url.path);
  }

  Future<Response> _handleAppAsset(Request request) async {
    if (request.method != 'GET') {
      return Response.notFound('Not Found');
    }
    final segments = request.url.pathSegments;
    if (segments.isNotEmpty && const {'assets', 'command', 'events'}.contains(segments.first)) {
      return Response.notFound('Not Found');
    }
    final path = request.url.path.isEmpty ? 'index.html' : request.url.path;
    return _assetResponse(path);
  }

  Future<Response> _assetResponse(String path) async {
    final asset = await _assetResolver.resolve(path);
    return asset == null
        ? Response.notFound('Not Found')
        : Response.ok(asset.bytes, headers: {'content-type': asset.contentType});
  }

  String? _requestId(Request? request) {
    if (request == null) {
      return null;
    }
    for (final entry in request.headers.entries) {
      if (entry.key.toLowerCase() == taurielRequestIdHeader.toLowerCase()) {
        return entry.value;
      }
    }
    return null;
  }

  void _ensureHandlerIsMutable() {
    if (_builtHandler != null) {
      throw StateError('Route slots cannot change after buildHandler()');
    }
  }

  void _validatePagePath(String path) {
    if (!path.startsWith('/') || path.contains('?') || path.contains('#') || path.contains('*')) {
      throw ArgumentError.value(path, 'path', 'must be an exact absolute path');
    }
    const reserved = ['/command', '/events', '/assets'];
    if (reserved.any((prefix) => path == prefix || path.startsWith('$prefix/'))) {
      throw ArgumentError.value(path, 'path', 'is reserved by Tauriel');
    }
  }
}

class _PageRegistration {
  const _PageRegistration({required this.template, required this.htmxFragment, required this.model});

  final String template;
  final String? htmxFragment;
  final PageModel? model;
}

String _generateCsrfSecret() {
  final random = Random.secure();
  return List<int>.generate(
    32,
    (_) => random.nextInt(256),
  ).map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
}
