import 'package:path/path.dart' as p;

/// Provides paths to vendored frontend assets (HTMX, Shoelace, base CSS).
class AssetBundle {
  /// Root directory containing vendored assets.
  final String assetsDir;

  const AssetBundle({required this.assetsDir});

  String get htmxJs => p.join(assetsDir, 'htmx.min.js');
  String get shoelaceDir => p.join(assetsDir, 'shoelace');
  String get baseCss => p.join(assetsDir, 'tauriel.css');
}
