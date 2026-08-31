import 'dart:ffi';
import 'dart:io';

import 'package:tauriel_ffi/tauriel_ffi.dart';
import 'package:test/test.dart';

void main() {
  test('S03 resolver maps dylib and shell paths for arm64 and x86_64', () {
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
    expect(resolver.shellPathFor('arm64'), endsWith('native/macos-arm64/tauriel_shell'));
    expect(resolver.shellPathFor('x86_64'), endsWith('native/macos-x64/tauriel_shell'));
    expect(resolver.resolveShell(), resolver.shellPathFor('arm64'));
    resolver.open();
    expect(openedPaths.single, resolver.libraryPathFor('arm64'));
  });

  test('S03 resolver classifies missing, wrong-architecture, Gatekeeper, and unsupported shell failures', () {
    final missingResolver = NativeLibraryResolver(
      packageRoot: '/pub-cache/tauriel_ffi',
      hostArchitecture: 'arm64',
      fileExists: (_) => false,
    );
    expect(
      missingResolver.resolveShell,
      throwsA(
        isA<NativeLibraryLoadException>()
            .having((error) => error.failureClass, 'failureClass', NativeLibraryFailureClass.missingFile)
            .having((error) => error.toString(), 'message', allOf(contains('arm64'), contains('tauriel_shell'))),
      ),
    );

    final resolver = NativeLibraryResolver(
      packageRoot: '/pub-cache/tauriel_ffi',
      hostArchitecture: 'arm64',
      fileExists: (_) => true,
    );
    final wrongArchitecture = resolver.classifyShellLaunchFailure(
      path: resolver.shellPathFor('arm64'),
      cause: ProcessException('tauriel_shell', const [], 'Bad CPU type in executable'),
    );
    expect(wrongArchitecture.failureClass, NativeLibraryFailureClass.wrongArchitecture);
    expect(wrongArchitecture.toString(), allOf(contains('wrong-architecture'), contains('tauriel_shell')));

    final rejected = resolver.classifyShellLaunchFailure(
      path: resolver.shellPathFor('arm64'),
      cause: ProcessException('tauriel_shell', const [], 'Operation not permitted by system policy'),
    );
    expect(rejected.failureClass, NativeLibraryFailureClass.gatekeeperSignature);
    expect(rejected.toString(), allOf(contains('Gatekeeper/signature'), contains('tauriel_shell')));

    final unsupported = NativeLibraryResolver(
      packageRoot: '/pub-cache/tauriel_ffi',
      hostArchitecture: 'riscv64',
      fileExists: (_) => true,
    );
    expect(
      unsupported.resolveShell,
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
  });
}
