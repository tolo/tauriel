import 'dart:io';
import 'dart:isolate';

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

  final shell = NativeWebviewShellLifecycle();
  final signal = Isolate.run(() async {
    await Future<void>.delayed(const Duration(seconds: 1));
    Process.killPid(pid, ProcessSignal.sigint);
  });

  await FfiShell(shell: shell).run(
    config: const AppConfig(title: 'Tauriel native smoke', width: 640, height: 420),
    setup: _smokeSetup,
  );
  await signal;

  final startup = shell.lastStartupDuration;
  if (startup == null || startup >= const Duration(seconds: 2)) {
    stderr.writeln('WEBVIEW_SMOKE_FAILED startup=${startup?.inMilliseconds ?? -1}ms');
    exitCode = 1;
    return;
  }
  stdout.writeln('WEBVIEW_SMOKE_OK startup=${startup.inMilliseconds}ms');
}
