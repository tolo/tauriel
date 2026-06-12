import 'dart:async';

import 'package:shelf/shelf.dart';
import 'package:shelf/shelf_io.dart' as shelf_io;

import 'command.dart';
import 'config.dart';
import 'event_bus.dart';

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

  TaurielApp({required this.config});

  /// Register a command callable from HTMX via `POST /command/{name}`.
  void command(String name, CommandHandler handler) {
    _commands.register(name, handler);
  }

  /// Emit an event to all connected SSE clients.
  void emit(String event, Map<String, dynamic> data) {
    _events.emit(event, data);
  }

  /// The SSE event stream for clients.
  EventBus get events => _events;

  /// The command registry.
  CommandRegistry get commands => _commands;

  /// Build the Shelf handler (commands + SSE + static assets).
  Handler buildHandler() {
    // TODO: wire up command routes, SSE endpoint, static assets
    return (Request request) => Response.ok('Tauriel is running');
  }

  /// Start the HTTP server. Returns the assigned port.
  Future<int> serve() async {
    final handler = buildHandler();
    final server = await shelf_io.serve(
      handler,
      config.host,
      config.port,
    );
    return server.port;
  }
}
