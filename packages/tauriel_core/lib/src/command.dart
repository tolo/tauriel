import 'dart:async';

import 'package:shelf/shelf.dart';

import 'response.dart';

/// Context passed to command handlers.
class CommandContext {
  final Request request;
  final Map<String, String> params;
  final Object? jsonBody;
  final String rawBody;
  final Map<String, String> headers;

  CommandContext({
    required this.request,
    required Map<String, String> params,
    this.jsonBody,
    this.rawBody = '',
    Map<String, String>? headers,
  }) : params = Map.unmodifiable(params),
       headers = Map.unmodifiable(headers ?? request.headers);

  /// Get a parameter value by name.
  String param(String name) => params[name] ?? '';
}

/// A function that handles a command invocation.
typedef CommandHandler = FutureOr<TaurielResponse> Function(CommandContext ctx);

/// Registry of named commands, auto-routed as `POST /command/{name}`.
class CommandRegistry {
  static final RegExp _validName = RegExp(r'^[A-Za-z0-9-]+$');

  final Map<String, CommandHandler> _handlers = {};
  bool _frozen = false;

  void register(String name, CommandHandler handler) {
    if (_frozen) {
      throw ArgumentError('Commands cannot be registered after buildHandler()');
    }
    if (!_validName.hasMatch(name)) {
      throw ArgumentError.value(name, 'name', 'must be non-empty and contain only letters, numbers, and hyphens');
    }
    if (_handlers.containsKey(name)) {
      throw ArgumentError.value(name, 'name', 'is already registered');
    }
    _handlers[name] = handler;
  }

  /// Close registration before the app starts serving requests.
  void freeze() {
    _frozen = true;
  }

  CommandHandler? get(String name) => _handlers[name];

  Iterable<String> get names => _handlers.keys;
}
