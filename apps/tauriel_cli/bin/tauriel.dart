import 'package:args/command_runner.dart';
import 'package:tauriel_cli/src/commands/create_command.dart';
import 'package:tauriel_cli/src/commands/run_command.dart';

Future<void> main(List<String> args) async {
  final runner = CommandRunner<void>(
    'tauriel',
    'Tauriel — build desktop apps with Dart + HTMX.',
  )
    ..addCommand(CreateCommand())
    ..addCommand(RunCommand());

  await runner.run(args);
}
