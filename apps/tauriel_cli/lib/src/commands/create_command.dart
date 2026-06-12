import 'package:args/command_runner.dart';

/// Scaffold a new Tauriel project from template.
class CreateCommand extends Command<void> {
  @override
  final name = 'create';

  @override
  final description = 'Create a new Tauriel project.';

  CreateCommand() {
    argParser.addOption('template', abbr: 't', defaultsTo: 'default', help: 'Project template to use.');
  }

  @override
  Future<void> run() async {
    final projectName = argResults!.rest.firstOrNull;
    if (projectName == null) {
      usageException('Please provide a project name: tauriel create <name>');
    }

    // TODO: copy template directory, rename, update pubspec
    print('Creating project "$projectName"...');
    print('TODO: scaffold from template');
  }
}
