import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void main() {
  test('Structural Criterion: host dylib opens and the host tauriel_shell artifact is signed', () async {
    final resolver = await packageNativeLibraryResolver();
    resolver.open();
    final shellPath = resolver.resolveShell();

    expect(File(shellPath).existsSync(), isTrue);
    final signature = await Process.run('/usr/bin/codesign', ['--verify', '--strict', shellPath]);
    expect(signature.exitCode, 0, reason: signature.stderr.toString());
  }, skip: Platform.isMacOS ? false : 'macOS-only native artifact smoke test');

  test('S07 serve command rejects an oversized first line instead of navigating to a truncated URL', () async {
    final resolver = await packageNativeLibraryResolver();
    final process = await Process.start(resolver.resolveShell(), ['--serve-cmd', r"/usr/bin/printf '%4096s\n' x"]);
    final stdoutDone = process.stdout.drain<void>();
    final stderrFuture = process.stderr.transform(utf8.decoder).join();

    late final int result;
    try {
      result = await process.exitCode.timeout(const Duration(seconds: 5));
    } on TimeoutException {
      process.kill(ProcessSignal.sigkill);
      await process.exitCode;
      fail('tauriel_shell accepted the truncated URL and opened a window');
    }
    final stderrText = await stderrFuture;
    await stdoutDone;

    expect(result, isNot(0));
    expect(stderrText, contains('must be newline-terminated'));
    expect(stderrText, isNot(contains('TAURIEL_SHELL_WINDOW_OPEN')));
  }, skip: Platform.isMacOS ? false : 'macOS-only native protocol test');
}
