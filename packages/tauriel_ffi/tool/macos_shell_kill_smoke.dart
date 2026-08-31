import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';

void _smokeSetup(TaurielApp app) {
  app.setRouteHandler(TaurielRouteSlot.pages, (request) => Response.ok('kill matrix'));
}

Future<void> main(List<String> arguments) async {
  if (!Platform.isMacOS) {
    stderr.writeln('macOS shell kill smoke requires macOS');
    exitCode = 1;
    return;
  }
  if (arguments case ['--parent-harness', final String portText]) {
    await _runParentHarness(int.parse(portText));
    return;
  }

  await _parentKillClosesShell();
  await _shellKillClosesParent();
  await _kqueueClosesShellWithStdinHeldOpen();
  stdout.writeln('TAURIEL_SHELL_KILL_MATRIX_OK');
}

Future<void> _runParentHarness(int port) async {
  final lifecycle = NativeWebviewShellLifecycle();
  final running = FfiShell(shell: lifecycle).run(
    config: AppConfig(port: port),
    setup: _smokeSetup,
  );
  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (lifecycle.shellProcessId == null && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
  final shellPid = lifecycle.shellProcessId;
  if (shellPid == null) {
    throw StateError('tauriel_shell did not start');
  }
  stdout.writeln('HARNESS_READY parent=$pid shell=$shellPid port=$port');
  await stdout.flush();
  await running;
}

Future<void> _parentKillClosesShell() async {
  final port = await _unusedPort();
  final harness = await _startHarness(port);
  Process.killPid(harness.process.pid, ProcessSignal.sigkill);
  await harness.process.exitCode.timeout(const Duration(seconds: 2));
  await _waitForExit(harness.shellPid, label: 'shell after parent SIGKILL');
  await _expectPortReleased(port);
  stdout.writeln('PARENT_KILL_OK');
}

Future<void> _shellKillClosesParent() async {
  final port = await _unusedPort();
  final harness = await _startHarness(port);
  Process.killPid(harness.shellPid, ProcessSignal.sigkill);
  final parentExit = await harness.process.exitCode.timeout(const Duration(seconds: 5));
  if (parentExit == 0) {
    throw StateError('Dart parent treated shell SIGKILL as a clean exit');
  }
  await _expectPortReleased(port);
  stdout.writeln('SHELL_KILL_OK');
}

Future<void> _kqueueClosesShellWithStdinHeldOpen() async {
  final resolver = await packageNativeLibraryResolver();
  final shellPath = resolver.resolveShell();
  final command =
      'sleep 30 | exec "${shellPath.replaceAll('"', '\\"')}" '
      '--url http://127.0.0.1:9/ --title KqueueWatch --width 320 --height 240';
  final parent = await Process.start('/bin/sh', ['-c', command]);
  unawaited(parent.stdout.drain<void>());
  final ready = Completer<(int shellPid, int parentPid)>();
  final stderrDone = parent.stderr.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    final match = RegExp(r'^TAURIEL_SHELL_WINDOW_OPEN pid=(\d+) parent=(\d+) ').firstMatch(line);
    if (match != null && !ready.isCompleted) {
      ready.complete((int.parse(match.group(1)!), int.parse(match.group(2)!)));
    }
  }).asFuture<void>();
  final (shellPid, reportedParentPid) = await ready.future.timeout(const Duration(seconds: 5));
  if (reportedParentPid != parent.pid) {
    throw StateError('Expected shell parent ${parent.pid}, got $reportedParentPid');
  }
  final childPids = await _childPids(parent.pid);
  Process.killPid(parent.pid, ProcessSignal.sigkill);
  await parent.exitCode.timeout(const Duration(seconds: 2));
  await _waitForExit(shellPid, label: 'shell through kqueue NOTE_EXIT');
  for (final childPid in childPids.where((candidate) => candidate != shellPid)) {
    Process.killPid(childPid, ProcessSignal.sigkill);
  }
  await stderrDone.timeout(const Duration(seconds: 2));
  stdout.writeln('KQUEUE_PARENT_WATCH_OK');
}

Future<_Harness> _startHarness(int port) async {
  final scriptPath = File.fromUri(Platform.script).path;
  final process = await Process.start(Platform.resolvedExecutable, [scriptPath, '--parent-harness', '$port']);
  final ready = Completer<int>();
  process.stdout.transform(utf8.decoder).transform(const LineSplitter()).listen((line) {
    final match = RegExp(r'^HARNESS_READY parent=\d+ shell=(\d+) port=\d+$').firstMatch(line);
    if (match != null && !ready.isCompleted) {
      ready.complete(int.parse(match.group(1)!));
    }
  });
  process.stderr.transform(utf8.decoder).listen(stderr.write);
  final shellPid = await ready.future.timeout(const Duration(seconds: 5));
  return _Harness(process: process, shellPid: shellPid);
}

Future<List<int>> _childPids(int parentPid) async {
  final result = await Process.run('/usr/bin/pgrep', ['-P', '$parentPid']);
  if (result.exitCode != 0) {
    return const [];
  }
  return const LineSplitter()
      .convert(result.stdout.toString())
      .where((line) => line.trim().isNotEmpty)
      .map(int.parse)
      .toList();
}

Future<void> _waitForExit(int processId, {required String label}) async {
  final deadline = DateTime.now().add(const Duration(seconds: 2));
  while (DateTime.now().isBefore(deadline)) {
    final result = await Process.run('/bin/kill', ['-0', '$processId']);
    if (result.exitCode != 0) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  throw StateError('$label did not exit within 2 seconds');
}

Future<void> _expectPortReleased(int port) async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, port);
  await socket.close();
}

Future<int> _unusedPort() async {
  final socket = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
  final port = socket.port;
  await socket.close();
  return port;
}

final class _Harness {
  const _Harness({required this.process, required this.shellPid});

  final Process process;
  final int shellPid;
}
