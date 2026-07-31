import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';

import 'todo_app.dart';

Future<void> main() => Tauriel.run(
  config: const AppConfig(title: '{{project_title}}', width: 980, height: 760, initialPage: '/', debug: true),
  setup: setup,
);

/// Runs inside Tauriel's server isolate so app state stays isolate-local.
void setup(TaurielApp app) {
  configureTodoApp(app);
}
