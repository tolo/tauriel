import 'package:args/command_runner.dart';

/// Run a Tauriel project in development mode.
class RunCommand extends Command<void> {
  @override
  final name = 'run';

  @override
  final description = 'Run the current Tauriel project in development mode.';

  RunCommand() {
    argParser.addOption('port', abbr: 'p', defaultsTo: '0', help: 'Port for the Shelf server (0 = auto).');
  }

  @override
  Future<void> run() async {
    // TODO: detect project, start Shelf + webview
    print('Starting Tauriel app in development mode...');
    print('TODO: implement run');
  }
}
