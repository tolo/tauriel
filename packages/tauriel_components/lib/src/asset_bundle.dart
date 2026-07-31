import 'package:path/path.dart' as p;

/// Stable URL and filesystem locators for Tauriel's vendored frontend bundle.
class AssetBundle {
  static const htmaxUrl = '/assets/htmax.min.js';
  static const taurielJsUrl = '/assets/tauriel.js';
  static const taurielCssUrl = '/assets/tauriel.css';
  static const webAwesomeLoaderUrl = '/assets/webawesome/webawesome.loader.js';
  static const webAwesomeCssUrl = '/assets/webawesome/styles/webawesome.css';
  static const webAwesomeThemeUrl = '/assets/webawesome/styles/themes/default.css';

  /// Root directory containing the vendored package assets.
  final String assetsDir;

  const AssetBundle({required this.assetsDir});

  String get htmaxJs => p.join(assetsDir, 'htmax.min.js');
  String get taurielJs => p.join(assetsDir, 'tauriel.js');
  String get taurielCss => p.join(assetsDir, 'tauriel.css');
  String get webAwesomeDir => p.join(assetsDir, 'webawesome');
  String get webAwesomeLoader => p.join(webAwesomeDir, 'webawesome.loader.js');
  String get webAwesomeCss => p.join(webAwesomeDir, 'styles', 'webawesome.css');
  String get webAwesomeTheme => p.join(webAwesomeDir, 'styles', 'themes', 'default.css');
}
