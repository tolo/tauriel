import 'dart:io';

import 'package:shelf/shelf.dart';
import 'package:tauriel_core/tauriel_core.dart';
import 'package:tauriel_ffi/tauriel_ffi.dart';

void _smokeSetup(TaurielApp app) {
  app.setRouteHandler(
    TaurielRouteSlot.pages,
    (request) => Response.ok(
      '<!doctype html><html><body><h1>Tauriel native smoke</h1></body></html>',
      headers: {'content-type': 'text/html; charset=utf-8'},
    ),
  );
}

Future<void> main() async {
  if (!Platform.isMacOS) {
    stderr.writeln('macOS Webview smoke requires macOS');
    exitCode = 1;
    return;
  }

  final resolver = await packageNativeLibraryResolver();
  resolver.open();
  final shellPath = resolver.resolveShell();
  final signature = await Process.run('/usr/bin/codesign', ['--verify', '--strict', shellPath]);
  if (signature.exitCode != 0) {
    stderr.writeln('WEBVIEW_SMOKE_FAILED invalid shell signature: ${signature.stderr}');
    exitCode = 1;
    return;
  }

  final shell = NativeWebviewShellLifecycle(resolverFactory: () async => resolver);
  var stopped = false;
  final running = FfiShell(shell: shell)
      .run(
        config: const AppConfig(title: 'Tauriel native smoke', width: 640, height: 420),
        setup: _smokeSetup,
      )
      .whenComplete(() {
        stopped = true;
      });

  final deadline = DateTime.now().add(const Duration(seconds: 5));
  while (shell.lastStartupDuration == null && !stopped && DateTime.now().isBefore(deadline)) {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
  if (shell.lastStartupDuration == null) {
    if (!stopped) Process.killPid(pid, ProcessSignal.sigint);
    await running;
    stderr.writeln('WEBVIEW_SMOKE_FAILED shell did not report window-open');
    exitCode = 1;
    return;
  }
  Process.killPid(pid, ProcessSignal.sigint);
  await running;

  final startup = shell.lastStartupDuration;
  if (startup == null || startup >= const Duration(seconds: 2)) {
    stderr.writeln('WEBVIEW_SMOKE_FAILED startup=${startup?.inMilliseconds ?? -1}ms');
    exitCode = 1;
    return;
  }
  stdout.writeln(
    'WEBVIEW_SMOKE_OK startup=${startup.inMilliseconds}ms dylib=${resolver.libraryPathFor(resolver.hostArchitecture)} shell=$shellPath',
  );
}
