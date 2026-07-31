import 'dart:ffi';
import 'dart:io';

import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void main() {
  test(
    'clean Mac dlopen smoke test opens host libwebview dylib',
    () async {
      final resolver = await packageNativeLibraryResolver();
      final library = resolver.open();

      expect(File(resolver.libraryPathFor(resolver.hostArchitecture)).existsSync(), isTrue);
      expect(
        library.lookup<NativeFunction<Pointer<Void> Function(Int, Pointer<Void>)>>('webview_create'),
        isNot(nullptr),
      );
    },
    skip: Platform.isMacOS ? false : 'macOS-only native library smoke test',
  );
}
