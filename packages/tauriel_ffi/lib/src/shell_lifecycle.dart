import 'dart:isolate';

import 'package:tauriel_core/tauriel_core.dart';

/// The reasons the shell can return control to the runtime coordinator.
enum ShellExit { windowClosed, interrupt, serverFailure }

/// Shell-facing lifecycle hooks consumed after the server port handshake.
abstract interface class ShellLifecycle {
  Future<ShellExit> open({required AppConfig config, required Uri initialUrl, required Duration startupElapsed});

  Future<void> close();

  Future<void> terminateApp(ServerIsolateFailure failure);
}

/// Optional shell capability that terminates a blocking native run on server failure.
abstract interface class ShellFailureSupervisor {
  Future<SendPort> startFailureSupervisor();
}
