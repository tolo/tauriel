import 'dart:async';
import 'dart:io';

import 'package:args/command_runner.dart';
import 'package:path/path.dart' as p;
import 'package:tauriel_cli/src/commands/create_command.dart';
import 'package:test/test.dart';

typedef _RunResult = ({List<String> stdout, List<String> stderr, List<String> pubGetDirectories});

String get _cliRoot {
  final current = Directory.current.path;
  final workspacePackage = p.join(current, 'apps', 'tauriel_cli');
  if (File(p.join(workspacePackage, 'pubspec.yaml')).existsSync()) return workspacePackage;
  if (File(p.join(current, 'pubspec.yaml')).existsSync() &&
      Directory(p.join(current, 'templates', 'default')).existsSync()) {
    return current;
  }
  throw StateError('Could not locate the tauriel_cli package from $current.');
}

String get _repositoryRoot => p.dirname(p.dirname(_cliRoot));

Future<_RunResult> _runCreate(
  Directory workingDirectory,
  List<String> arguments, {
  int pubGetExitCode = 0,
  Object? pubGetError,
  BeforeTargetCreate? beforeTargetCreate,
}) async {
  final stdout = <String>[];
  final stderr = <String>[];
  final pubGetDirectories = <String>[];
  final runner = CommandRunner<void>('tauriel', 'test runner')
    ..addCommand(
      CreateCommand(
        templateRoot: p.join(_cliRoot, 'templates'),
        workspaceRoot: _repositoryRoot,
        workingDirectory: workingDirectory.path,
        stdout: stdout.add,
        stderr: stderr.add,
        runPubGet: (directory) async {
          pubGetDirectories.add(directory);
          if (pubGetError != null) throw pubGetError;
          return ProcessResult(1, pubGetExitCode, '', pubGetExitCode == 0 ? '' : 'offline');
        },
        beforeTargetCreate: beforeTargetCreate,
      ),
    );

  await runner.run(['create', ...arguments]);
  return (stdout: stdout, stderr: stderr, pubGetDirectories: pubGetDirectories);
}

Future<void> _archiveAndUnpackPackage({
  required String source,
  required String archive,
  required String destination,
  required List<String> entries,
}) async {
  final create = await Process.run('tar', [
    '-czf',
    archive,
    '--exclude=.DS_Store',
    '--exclude=.dart_tool',
    '--exclude=build',
    '--exclude=pubspec.lock',
    '--exclude=pubspec_overrides.yaml',
    ...entries,
  ], workingDirectory: source);
  expect(create.exitCode, 0, reason: '${create.stdout}\n${create.stderr}');

  Directory(destination).createSync(recursive: true);
  final unpack = await Process.run('tar', ['-xzf', archive, '-C', destination]);
  expect(unpack.exitCode, 0, reason: '${unpack.stdout}\n${unpack.stderr}');
}

List<String> _pubSelectedFiles(String publishOutput) {
  final pathAtDepth = <String>[];
  final files = <String>[];
  for (final line in publishOutput.split('\n')) {
    final branchIndex = [line.indexOf('├── '), line.indexOf('└── ')].where((index) => index >= 0).firstOrNull;
    if (branchIndex == null || branchIndex % 4 != 0) continue;

    final depth = branchIndex ~/ 4;
    final label = line.substring(branchIndex + 4);
    final sizeStart = label.lastIndexOf(' (');
    final name = sizeStart < 0 ? label : label.substring(0, sizeStart);
    if (pathAtDepth.length > depth) pathAtDepth.removeRange(depth, pathAtDepth.length);
    pathAtDepth.add(name);
    if (sizeStart >= 0) files.add(p.joinAll(pathAtDepth));
  }
  return files;
}

void main() {
  late Directory sandbox;

  setUp(() async {
    sandbox = await Directory.systemTemp.createTemp('tauriel-create-test-');
  });

  tearDown(() async {
    if (sandbox.existsSync()) await sandbox.delete(recursive: true);
  });

  test('create rejects invalid package names and existing directories without partial output', () async {
    for (final invalidName in ['', 'Todo App', 'todo-app', '1todo', '_todo', 'class']) {
      final future = _runCreate(sandbox, invalidName.isEmpty ? const [] : [invalidName]);
      await expectLater(future, throwsA(isA<UsageException>()), reason: invalidName);
      if (invalidName.isNotEmpty) {
        expect(FileSystemEntity.typeSync(p.join(sandbox.path, invalidName)), FileSystemEntityType.notFound);
      }
    }

    final existing = Directory(p.join(sandbox.path, 'existing_app'))..createSync();
    File(p.join(existing.path, 'keep.txt')).writeAsStringSync('mine');
    await expectLater(_runCreate(sandbox, const ['existing_app']), throwsA(isA<UsageException>()));
    expect(File(p.join(existing.path, 'keep.txt')).readAsStringSync(), 'mine');

    final existingFile = File(p.join(sandbox.path, 'existing_file'))..writeAsStringSync('mine');
    await expectLater(_runCreate(sandbox, const ['existing_file']), throwsA(isA<UsageException>()));
    expect(existingFile.readAsStringSync(), 'mine');

    var arrivals = 0;
    final bothReady = Completer<void>();
    Future<void> raceBarrier(String target) async {
      arrivals += 1;
      if (arrivals == 2) bothReady.complete();
      await bothReady.future;
    }

    Future<Object?> capture(Future<_RunResult> operation) async {
      try {
        await operation;
        return null;
      } on Object catch (error) {
        return error;
      }
    }

    final outcomes = await Future.wait([
      capture(_runCreate(sandbox, const ['raced_app'], beforeTargetCreate: raceBarrier)),
      capture(_runCreate(sandbox, const ['raced_app'], beforeTargetCreate: raceBarrier)),
    ]);
    expect(outcomes.where((outcome) => outcome == null), hasLength(1));
    expect(outcomes.whereType<UsageException>(), hasLength(1));
    expect(File(p.join(sandbox.path, 'raced_app', 'pubspec.yaml')).existsSync(), isTrue);
  });

  test('create copies default template substitutes package name and runs dart pub get', () async {
    final result = await _runCreate(sandbox, const ['fresh_app']);
    final target = p.join(sandbox.path, 'fresh_app');

    expect(File(p.join(target, 'pubspec.yaml')).readAsStringSync(), contains('name: fresh_app'));
    expect(File(p.join(target, 'lib', 'main.dart')).readAsStringSync(), contains("title: 'Fresh App'"));
    expect(File(p.join(target, 'templates', 'todos.html')).existsSync(), isTrue);
    expect(File(p.join(target, 'web', 'index.html')).existsSync(), isTrue);
    expect(result.pubGetDirectories, [target]);
    expect(
      result.stdout.join('\n'),
      allOf(contains('Created fresh_app'), contains('cd fresh_app'), contains('tauriel run')),
    );
  });

  test('create pub get failure keeps scaffold and prints an actionable recovery command', () async {
    final result = await _runCreate(sandbox, const ['offline_app'], pubGetExitCode: 69);
    final target = p.join(sandbox.path, 'offline_app');

    expect(Directory(target).existsSync(), isTrue);
    expect(result.stderr.join('\n'), allOf(contains('dart pub get'), contains('offline')));
    expect(result.stdout.join('\n'), contains('Created offline_app'));

    final processError = await _runCreate(sandbox, const [
      'process_error_app',
    ], pubGetError: const ProcessException('dart', ['pub', 'get'], 'not available'));
    expect(Directory(p.join(sandbox.path, 'process_error_app')).existsSync(), isTrue);
    expect(processError.stderr.join('\n'), allOf(contains('dart pub get'), contains('not available')));
  });

  test('create emits local Tauriel path overrides before publication', () async {
    final result = await _runCreate(sandbox, const ['local_app']);
    final target = p.join(sandbox.path, 'local_app');
    final overrides = File(p.join(target, 'pubspec_overrides.yaml'));

    expect(overrides.existsSync(), isTrue);
    expect(
      overrides.readAsStringSync(),
      allOf(
        contains('tauriel_core:'),
        contains(p.join(_repositoryRoot, 'packages', 'tauriel_core')),
        contains('tauriel_ffi:'),
        contains(p.join(_repositoryRoot, 'packages', 'tauriel_ffi')),
        contains('tauriel_components:'),
        contains(p.join(_repositoryRoot, 'packages', 'tauriel_components')),
      ),
    );
    expect(result.pubGetDirectories, [target]);
  });

  test('create ignores cwd template shadows and generated project resolves local dependencies', () async {
    final shadow = Directory(p.join(sandbox.path, 'templates', 'default'))..createSync(recursive: true);
    File(p.join(shadow.path, 'shadow-marker.html')).writeAsStringSync('not the Tauriel template');
    final cli = p.join(_cliRoot, 'bin', 'tauriel.dart');

    final create = await Process.run(Platform.resolvedExecutable, [
      'run',
      cli,
      'create',
      'generated_app',
    ], workingDirectory: sandbox.path);
    final target = p.join(sandbox.path, 'generated_app');

    expect(create.exitCode, 0, reason: '${create.stdout}\n${create.stderr}');
    expect(File(p.join(target, 'pubspec.yaml')).readAsStringSync(), contains('name: generated_app'));
    expect(File(p.join(target, 'shadow-marker.html')).existsSync(), isFalse);
    expect(File(p.join(target, '.dart_tool', 'package_config.json')).existsSync(), isTrue);

    final analyze = await Process.run(Platform.resolvedExecutable, const ['analyze'], workingDirectory: target);
    expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');
  });

  test(
    'unpacked CLI archive creates a dependency-resolved project outside the repository',
    () async {
      final isolatedRoot = p.join(sandbox.path, 'isolated-workspace');
      final consumerRoot = Directory(p.join(sandbox.path, 'consumer'))..createSync(recursive: true);
      final cliArchive = p.join(sandbox.path, 'tauriel_cli.tar.gz');
      final isolatedCli = p.join(isolatedRoot, 'apps', 'tauriel_cli');

      final publish = await Process.run(Platform.resolvedExecutable, const [
        'pub',
        'publish',
        '--dry-run',
      ], workingDirectory: _cliRoot);
      final publishOutput = '${publish.stdout}\n${publish.stderr}';
      final selectedFiles = _pubSelectedFiles(publishOutput);
      expect(publishOutput, contains('Total compressed archive size:'));
      expect(selectedFiles, contains(p.join('templates', 'default', 'lib', 'main.dart')));

      await _archiveAndUnpackPackage(
        source: _cliRoot,
        archive: cliArchive,
        destination: isolatedCli,
        entries: selectedFiles,
      );
      final inventory = await Process.run('tar', ['-tzf', cliArchive]);
      expect(inventory.exitCode, 0, reason: '${inventory.stdout}\n${inventory.stderr}');
      expect(inventory.stdout.toString(), contains('templates/default/lib/main.dart'));

      for (final package in const ['tauriel_core', 'tauriel_ffi', 'tauriel_components']) {
        await _archiveAndUnpackPackage(
          source: p.join(_repositoryRoot, 'packages', package),
          archive: p.join(sandbox.path, '$package.tar.gz'),
          destination: p.join(isolatedRoot, 'packages', package),
          entries: const ['lib', 'pubspec.yaml'],
        );
      }
      File(p.join(isolatedRoot, 'pubspec.yaml'))
        ..createSync(recursive: true)
        ..writeAsStringSync('''
name: _tauriel_packed_cli_test
publish_to: none

environment:
  sdk: ^3.11.0

workspace:
  - apps/tauriel_cli
  - packages/tauriel_core
  - packages/tauriel_ffi
  - packages/tauriel_components
''');

      final workspaceGet = await Process.run(Platform.resolvedExecutable, const [
        'pub',
        'get',
      ], workingDirectory: isolatedRoot);
      expect(workspaceGet.exitCode, 0, reason: '${workspaceGet.stdout}\n${workspaceGet.stderr}');

      final packageConfig = p.join(isolatedRoot, '.dart_tool', 'package_config.json');
      final cli = p.join(isolatedCli, 'bin', 'tauriel.dart');
      final create = await Process.run(Platform.resolvedExecutable, [
        '--packages=$packageConfig',
        cli,
        'create',
        'packed_app',
      ], workingDirectory: consumerRoot.path);
      expect(create.exitCode, 0, reason: '${create.stdout}\n${create.stderr}');

      final target = p.join(consumerRoot.path, 'packed_app');
      final overrides = File(p.join(target, 'pubspec_overrides.yaml')).readAsStringSync();
      expect(overrides, contains(p.join(isolatedRoot, 'packages', 'tauriel_core')));
      expect(overrides, isNot(contains(_repositoryRoot)));
      expect(File(p.join(target, '.dart_tool', 'package_config.json')).existsSync(), isTrue);

      final analyze = await Process.run(Platform.resolvedExecutable, const ['analyze'], workingDirectory: target);
      expect(analyze.exitCode, 0, reason: '${analyze.stdout}\n${analyze.stderr}');
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
