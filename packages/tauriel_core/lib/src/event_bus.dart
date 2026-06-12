import 'dart:async';
import 'dart:convert';

/// An SSE event with a named type and JSON data payload.
class AppEvent {
  final String type;
  final Map<String, dynamic> data;
  final DateTime timestamp;

  AppEvent({
    required this.type,
    required this.data,
    DateTime? timestamp,
  }) : timestamp = timestamp ?? DateTime.now();

  /// Format as SSE wire format.
  String toSse() {
    final jsonData = jsonEncode(data);
    return 'event: $type\ndata: $jsonData\n\n';
  }
}

/// Broadcast event bus for SSE push to connected webview clients.
class EventBus {
  final StreamController<AppEvent> _controller = StreamController<AppEvent>.broadcast();

  /// Emit an event to all listeners.
  void emit(String event, Map<String, dynamic> data) {
    _controller.add(AppEvent(type: event, data: data));
  }

  /// Stream of events for SSE endpoint.
  Stream<AppEvent> get stream => _controller.stream;

  Future<void> close() => _controller.close();
}
