import 'dart:async';

import 'package:shelf/shelf.dart';

import 'response.dart';

/// Context passed to command handlers.
class CommandContext {
  final Request request;
  final Map<String, String> params;

  CommandContext({required this.request, required this.params});

  /// Get a parameter value by name.
  String param(String name) => params[name] ?? '';
}

/// A function that handles a command invocation.
typedef CommandHandler = FutureOr<TaurielResponse> Function(CommandContext ctx);

/// Registry of named commands, auto-routed as `POST /command/{name}`.
class CommandRegistry {
  final Map<String, CommandHandler> _handlers = {};

  void register(String name, CommandHandler handler) {
    _handlers[name] = handler;
  }

  CommandHandler? get(String name) => _handlers[name];

  Iterable<String> get names => _handlers.keys;
}
