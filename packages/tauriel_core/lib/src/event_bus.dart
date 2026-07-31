import 'dart:async';
import 'dart:convert';

/// Request header used to suppress a refresh in the client that caused it.
const taurielRequestIdHeader = 'X-Tauriel-Request-ID';

const _streamActions = {'append', 'prepend', 'before', 'after', 'replace', 'update', 'remove', 'morph', 'refresh'};

/// An SSE event with a named type and JSON data payload.
class AppEvent {
  final String type;
  final Object data;
  final DateTime timestamp;

  AppEvent({required String type, required Object data, DateTime? timestamp})
    : type = _validateEventType(type),
      data = _copyJsonPayload(data),
      timestamp = timestamp ?? DateTime.now();

  /// Format as SSE wire format.
  String toSse() {
    final jsonData = jsonEncode(data);
    return 'event: $type\ndata: $jsonData\n\n';
  }
}

/// Broadcast event bus for SSE push to connected webview clients.
class EventBus {
  final StreamController<AppEvent> _controller = StreamController<AppEvent>.broadcast();
  Future<void>? _closeFuture;

  /// Emit an event to all listeners.
  void emit(String event, Object data) {
    _controller.add(AppEvent(type: event, data: data));
  }

  /// Emit the refresh signal consumed by the Tauriel browser runtime.
  void refresh({String? requestId}) {
    emit('refresh', {'requestId': ?requestId});
  }

  /// Emit one action from the capped stream-action vocabulary.
  void streamAction(String action, {String? target, String? html, String? requestId}) {
    if (!_streamActions.contains(action)) {
      throw ArgumentError.value(action, 'action', 'Unsupported stream action');
    }
    if (action == 'refresh') {
      if (target != null || html != null) {
        throw ArgumentError('The refresh stream action does not accept a target or HTML payload');
      }
      refresh(requestId: requestId);
      return;
    }
    if (target == null || target.isEmpty) {
      throw ArgumentError.value(target, 'target', 'Stream actions require a target element id');
    }
    if (action != 'remove' && html == null) {
      throw ArgumentError.value(html, 'html', 'The $action stream action requires an HTML payload');
    }

    emit('stream-action', {'action': action, 'target': target, 'html': ?html});
  }

  /// Stream of future events for an SSE client; disconnected events are not replayed.
  ///
  /// The S05 browser runtime re-fetches and morphs the page after reconnecting.
  Stream<AppEvent> get stream => _controller.stream;

  Future<void> close() => _closeFuture ??= _controller.close();
}

String _validateEventType(String type) {
  if (type.isEmpty || type.contains('\r') || type.contains('\n')) {
    throw ArgumentError.value(type, 'type', 'SSE event names must be non-empty single-line strings');
  }
  return type;
}

Object _copyJsonPayload(Object? value) {
  if (value == null) {
    throw ArgumentError.value(value, 'data', 'SSE data does not support null values');
  }
  if (value is String || value is bool || value is int) {
    return value;
  }
  if (value is double) {
    if (!value.isFinite) {
      throw ArgumentError.value(value, 'data', 'SSE numbers must be finite');
    }
    return value;
  }
  if (value is num) {
    return value;
  }
  if (value is List) {
    return List<Object>.unmodifiable(value.map(_copyJsonPayload));
  }
  if (value is Map) {
    final copy = <String, Object>{};
    for (final entry in value.entries) {
      final key = entry.key;
      final item = entry.value;
      if (key is! String || item == null) {
        throw ArgumentError.value(value, 'data', 'SSE maps require String keys and supported non-null values');
      }
      copy[key] = _copyJsonPayload(item);
    }
    return Map<String, Object>.unmodifiable(copy);
  }
  throw ArgumentError.value(value, 'data', 'SSE data must contain only Map, List, String, num, or bool values');
}
