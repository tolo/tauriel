import 'dart:convert';

/// One `<hx-partial>` region for a multi-region browser update.
class HxPartial {
  const HxPartial({this.id, this.target, this.swap = 'innerHTML', required this.html})
    : assert(id != null || target != null, 'An hx-partial requires id or target');

  final String? id;
  final String? target;
  final String swap;

  /// Raw HTML applied after the wrapper is discarded by the browser runtime.
  final String html;

  /// The browser target, with `hx-target` taking precedence over `id`.
  String get resolvedTarget {
    final explicitTarget = target;
    if (explicitTarget != null && explicitTarget.isNotEmpty) {
      return explicitTarget;
    }
    final elementId = id;
    if (elementId != null && elementId.isNotEmpty) {
      return '#$elementId';
    }
    throw ArgumentError('An hx-partial requires a non-empty id or hx-target');
  }

  String toHtml() {
    resolvedTarget;
    final attributes = <String>[
      if (id case final id? when id.isNotEmpty) 'id="${htmlEscape.convert(id)}"',
      if (target case final target? when target.isNotEmpty) 'hx-target="${htmlEscape.convert(target)}"',
      if (swap != 'innerHTML') 'hx-swap="${htmlEscape.convert(swap)}"',
    ];
    return '<hx-partial ${attributes.join(' ')}>$html</hx-partial>';
  }
}

/// Ordered `<hx-partial>` payload serialized for the S05 browser runtime.
class HxPartialPayload {
  HxPartialPayload(Iterable<HxPartial> partials) : partials = _copyPartials(partials);

  final List<HxPartial> partials;

  String toHtml() => partials.map((partial) => partial.toHtml()).join();

  static List<HxPartial> _copyPartials(Iterable<HxPartial> partials) {
    final copy = List<HxPartial>.unmodifiable(partials);
    if (copy.isEmpty) {
      throw ArgumentError.value(partials, 'partials', 'An hx-partial payload requires at least one region');
    }
    return copy;
  }
}
