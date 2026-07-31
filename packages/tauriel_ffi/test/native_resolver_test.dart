import 'dart:ffi';

import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void main() {
  test('native resolver maps arm64/x86_64 paths and reports missing-file, wrong-architecture, '
      'Gatekeeper/signature, and unsupported-host-architecture errors', () {
    final openedPaths = <String>[];
    final resolver = NativeLibraryResolver(
      packageRoot: '/pub-cache/tauriel_ffi',
      hostArchitecture: 'arm64',
      fileExists: (_) => true,
      openLibrary: (path) {
        openedPaths.add(path);
        return DynamicLibrary.process();
      },
    );

    expect(resolver.libraryPathFor('arm64'), endsWith('native/macos-arm64/libwebview.dylib'));
    expect(resolver.libraryPathFor('x86_64'), endsWith('native/macos-x64/libwebview.dylib'));
    resolver.open();
    expect(openedPaths.single, resolver.libraryPathFor('arm64'));

    NativeLibraryLoadException loadFailure(
      String architecture, {
      bool exists = true,
      Object error = const FormatException('load failed'),
    }) {
      final failing = NativeLibraryResolver(
        packageRoot: '/pub-cache/tauriel_ffi',
        hostArchitecture: architecture,
        fileExists: (_) => exists,
        openLibrary: (_) => throw error,
      );
      try {
        failing.open();
        throw StateError('expected NativeLibraryLoadException');
      } on NativeLibraryLoadException catch (caught) {
        return caught;
      }
    }

    final missing = loadFailure('arm64', exists: false);
    expect(missing.failureClass, NativeLibraryFailureClass.missingFile);
    expect(missing.toString(), allOf(contains('missing-file'), contains('arm64'), contains('libwebview.dylib')));

    final wrongArchitecture = loadFailure(
      'arm64',
      error: ArgumentError('mach-o file, but is an incompatible architecture'),
    );
    expect(wrongArchitecture.failureClass, NativeLibraryFailureClass.wrongArchitecture);
    expect(wrongArchitecture.toString(), contains('wrong-architecture'));

    final rejected = loadFailure(
      'arm64',
      error: ArgumentError('code signature invalid; library load disallowed by system policy'),
    );
    expect(rejected.failureClass, NativeLibraryFailureClass.gatekeeperSignature);
    expect(rejected.toString(), contains('Gatekeeper/signature'));

    var unsupportedOpened = false;
    final unsupported = NativeLibraryResolver(
      packageRoot: '/pub-cache/tauriel_ffi',
      hostArchitecture: 'riscv64',
      fileExists: (_) => true,
      openLibrary: (_) {
        unsupportedOpened = true;
        return DynamicLibrary.process();
      },
    );
    expect(
      unsupported.open,
      throwsA(
        isA<NativeLibraryLoadException>()
            .having(
              (error) => error.failureClass,
              'failureClass',
              NativeLibraryFailureClass.unsupportedHostArchitecture,
            )
            .having((error) => error.toString(), 'message', contains('unsupported-host-architecture')),
      ),
    );
    expect(unsupportedOpened, isFalse);
  });
}
