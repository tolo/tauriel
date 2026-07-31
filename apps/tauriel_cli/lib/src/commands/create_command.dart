import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;

/// Runs `dart pub get` in a generated project directory.
typedef PubGetRunner = Future<ProcessResult> Function(String workingDirectory);

/// Test seam used to synchronize target-acquisition race scenarios.
typedef BeforeTargetCreate = Future<void> Function(String target);

const _dartKeywords = {
  'abstract',
  'as',
  'assert',
  'async',
  'await',
  'base',
  'break',
  'case',
  'catch',
  'class',
  'const',
  'continue',
  'covariant',
  'default',
  'deferred',
  'do',
  'dynamic',
  'else',
  'enum',
  'export',
  'extends',
  'extension',
  'external',
  'factory',
  'false',
  'final',
  'finally',
  'for',
  'Function',
  'get',
  'hide',
  'if',
  'implements',
  'import',
  'in',
  'interface',
  'is',
  'late',
  'library',
  'mixin',
  'new',
  'null',
  'of',
  'on',
  'operator',
  'part',
  'required',
  'rethrow',
  'return',
  'sealed',
  'set',
  'show',
  'static',
  'super',
  'switch',
  'sync',
  'this',
  'throw',
  'true',
  'try',
  'typedef',
  'var',
  'void',
  'when',
  'while',
  'with',
  'yield',
};

final _packageName = RegExp(r'^[a-z][a-z0-9_]*$');

/// Scaffold a new Tauriel project from a bundled template.
class CreateCommand extends Command<void> {
  @override
  final name = 'create';

  @override
  final description = 'Create a new Tauriel project.';

  final String? _templateRoot;
  final String? _workspaceRoot;
  final String _workingDirectory;
  final void Function(String) _stdout;
  final void Function(String) _stderr;
  final PubGetRunner _runPubGet;
  final BeforeTargetCreate _beforeTargetCreate;

  CreateCommand({
    String? templateRoot,
    String? workspaceRoot,
    String? workingDirectory,
    void Function(String)? stdout,
    void Function(String)? stderr,
    PubGetRunner? runPubGet,
    BeforeTargetCreate? beforeTargetCreate,
  }) : _templateRoot = templateRoot,
       _workspaceRoot = workspaceRoot,
       _workingDirectory = p.absolute(workingDirectory ?? Directory.current.path),
       _stdout = stdout ?? print,
       _stderr = stderr ?? _defaultStderr,
       _runPubGet = runPubGet ?? _defaultPubGet,
       _beforeTargetCreate = beforeTargetCreate ?? _beforeTargetCreateNoop {
    argParser.addOption('template', abbr: 't', defaultsTo: 'default', help: 'Project template to use.');
  }

  @override
  Future<void> run() async {
    final positional = argResults!.rest;
    if (positional.length != 1) {
      usageException('Provide exactly one project name: tauriel create <name>');
    }

    final projectName = positional.single;
    if (!_packageName.hasMatch(projectName) || _dartKeywords.contains(projectName)) {
      usageException(
        '"$projectName" is not a valid Dart package name. '
        'Use lowercase letters, numbers, and underscores, starting with a letter.',
      );
    }

    final templateName = argResults!['template'] as String;
    if (templateName != 'default') {
      usageException('Unknown template "$templateName". The available template is "default".');
    }

    final target = p.normalize(p.join(_workingDirectory, projectName));
    if (FileSystemEntity.typeSync(target, followLinks: false) != FileSystemEntityType.notFound) {
      usageException('Cannot create "$projectName": $target already exists. Choose a new name or location.');
    }

    final templates = await _resolveTemplateRoot();
    final source = Directory(p.join(templates, templateName));
    if (!source.existsSync()) {
      throw StateError('The Tauriel "$templateName" project template was not found at ${source.path}.');
    }
    _validateTemplate(source);

    final targetDirectory = Directory(target);
    _stdout('Creating $projectName...');
    await _beforeTargetCreate(target);
    await _createTargetDirectory(target);
    try {
      await _copyDirectory(source, targetDirectory);
      await _substituteProjectTokens(targetDirectory, projectName);
      await _writeLocalOverridesIfAvailable(targetDirectory, templates);
    } catch (_) {
      if (targetDirectory.existsSync()) {
        targetDirectory.deleteSync(recursive: true);
      }
      rethrow;
    }

    try {
      final pubGet = await _runPubGet(target);
      if (pubGet.exitCode != 0) {
        _printPubGetRecovery(target, pubGet.stderr.toString());
      }
    } on Object catch (error) {
      _printPubGetRecovery(target, error.toString());
    }

    _stdout('Created $projectName at $target.');
    _stdout('Next: cd $projectName && tauriel run');
  }

  Future<void> _createTargetDirectory(String target) async {
    const mkdir = '/bin/mkdir';
    if (!File(mkdir).existsSync()) {
      throw UnsupportedError('Atomic project creation requires $mkdir on the v0.1 macOS target.');
    }
    final result = await Process.run(mkdir, [target]);
    if (result.exitCode == 0) return;
    if (FileSystemEntity.typeSync(target, followLinks: false) != FileSystemEntityType.notFound) {
      usageException('Cannot create project: $target appeared while scaffolding. Its contents were not changed.');
    }
    throw FileSystemException('Could not create the project directory: ${result.stderr}', target);
  }

  void _printPubGetRecovery(String target, String details) {
    final suffix = details.trim();
    _stderr(
      'The project was created, but `dart pub get` failed${suffix.isEmpty ? '.' : ': $suffix'}\n'
      'Run `dart pub get` manually from $target when dependencies are available.',
    );
  }

  Future<String> _resolveTemplateRoot() async {
    if (_templateRoot case final root?) return p.absolute(root);

    final packageUri = await Isolate.resolvePackageUri(
      Uri.parse('package:tauriel_cli/src/commands/create_command.dart'),
    );
    if (packageUri?.scheme != 'file') {
      throw StateError('Could not resolve the installed tauriel_cli package.');
    }

    final packageRoot = p.normalize(p.join(p.dirname(packageUri!.toFilePath()), '..', '..', '..'));
    final templates = p.join(packageRoot, 'templates');
    if (Directory(p.join(templates, 'default')).existsSync()) return templates;

    throw StateError('Could not locate the bundled Tauriel project templates in $packageRoot.');
  }

  Future<void> _writeLocalOverridesIfAvailable(Directory target, String templatesRoot) async {
    final workspace = _workspaceRoot ?? _findWorkspaceRoot(p.dirname(templatesRoot));
    if (workspace == null) return;

    final packagePaths = {
      for (final name in const ['tauriel_core', 'tauriel_ffi', 'tauriel_components'])
        name: p.join(workspace, 'packages', name),
    };
    if (packagePaths.values.any((path) => !Directory(path).existsSync())) return;

    final buffer = StringBuffer('dependency_overrides:\n');
    for (final entry in packagePaths.entries) {
      buffer
        ..writeln('  ${entry.key}:')
        ..writeln("    path: '${entry.value.replaceAll("'", "''")}'");
    }
    await File(p.join(target.path, 'pubspec_overrides.yaml')).writeAsString(buffer.toString());
  }

  String? _findWorkspaceRoot(String start) {
    String? directory = p.absolute(start);
    while (directory != null) {
      if (File(p.join(directory, 'pubspec.yaml')).existsSync() &&
          Directory(p.join(directory, 'packages', 'tauriel_core')).existsSync()) {
        return directory;
      }
      final parent = p.dirname(directory);
      directory = parent == directory ? null : parent;
    }
    return null;
  }
}

void _validateTemplate(Directory source) {
  final requiredFiles = ['pubspec.yaml', p.join('lib', 'main.dart')];
  final requiredDirectories = ['templates', 'web'];
  final missing = <String>[
    for (final relative in requiredFiles)
      if (!File(p.join(source.path, relative)).existsSync()) relative,
    for (final relative in requiredDirectories)
      if (!Directory(p.join(source.path, relative)).existsSync()) '$relative/',
  ];
  if (missing.isNotEmpty) {
    throw StateError('The Tauriel project template at ${source.path} is incomplete; missing ${missing.join(', ')}.');
  }
}

Future<ProcessResult> _defaultPubGet(String workingDirectory) {
  return Process.run(Platform.resolvedExecutable, const ['pub', 'get'], workingDirectory: workingDirectory);
}

void _defaultStderr(String message) => stderr.writeln(message);

Future<void> _beforeTargetCreateNoop(String target) async {}

Future<void> _copyDirectory(Directory source, Directory target) async {
  final entities = source.listSync(followLinks: false)..sort((a, b) => a.path.compareTo(b.path));
  for (final entity in entities) {
    final basename = p.basename(entity.path);
    if (_shouldSkipTemplateEntry(basename)) continue;
    final destination = p.join(target.path, basename);
    switch (FileSystemEntity.typeSync(entity.path, followLinks: false)) {
      case FileSystemEntityType.directory:
        final child = Directory(destination)..createSync();
        await _copyDirectory(Directory(entity.path), child);
      case FileSystemEntityType.file:
        await File(entity.path).copy(destination);
      case FileSystemEntityType.link:
        throw FileSystemException('Project templates may not contain symbolic links', entity.path);
      case FileSystemEntityType.notFound:
      case FileSystemEntityType.pipe:
      case FileSystemEntityType.unixDomainSock:
        throw FileSystemException('Unsupported project template entry', entity.path);
    }
  }
}

bool _shouldSkipTemplateEntry(String basename) {
  return basename == '.DS_Store' ||
      basename == '.dart_tool' ||
      basename == 'build' ||
      basename == 'pubspec.lock' ||
      basename == 'pubspec_overrides.yaml';
}

Future<void> _substituteProjectTokens(Directory target, String projectName) async {
  final title = projectName
      .split('_')
      .where((word) => word.isNotEmpty)
      .map((word) => '${word[0].toUpperCase()}${word.substring(1)}')
      .join(' ');
  await for (final entity in target.list(recursive: true, followLinks: false)) {
    if (entity is! File) continue;
    final bytes = await entity.readAsBytes();
    String source;
    try {
      source = const Utf8Decoder().convert(bytes);
    } on FormatException {
      continue;
    }
    final substituted = source
        .replaceAll('tauriel_project_name', projectName)
        .replaceAll('{{project_name}}', projectName)
        .replaceAll('{{project_title}}', title);
    if (substituted != source) await entity.writeAsString(substituted);
  }
}
