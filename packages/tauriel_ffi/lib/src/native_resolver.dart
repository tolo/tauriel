import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';

/// Actionable classes for native Webview library startup failures.
enum NativeLibraryFailureClass {
  missingFile('missing-file'),
  wrongArchitecture('wrong-architecture'),
  gatekeeperSignature('Gatekeeper/signature'),
  unsupportedHostArchitecture('unsupported-host-architecture'),
  loadFailure('load-failure');

  const NativeLibraryFailureClass(this.label);

  final String label;
}

/// A classified failure to resolve or load a macOS native artifact.
final class NativeLibraryLoadException implements Exception {
  const NativeLibraryLoadException({
    required this.failureClass,
    required this.path,
    required this.hostArchitecture,
    this.artifact = 'Webview library',
    this.cause,
  });

  final NativeLibraryFailureClass failureClass;
  final String path;
  final String hostArchitecture;
  final String artifact;
  final Object? cause;

  @override
  String toString() {
    final detail = cause == null ? '' : ' Loader detail: $cause';
    return 'Unable to load native $artifact (${failureClass.label}). '
        'Path: $path. Host architecture: $hostArchitecture.$detail';
  }
}

typedef NativeLibraryOpener = DynamicLibrary Function(String path);
typedef NativeFileExists = bool Function(String path);

/// Resolves the architecture-specific, package-local macOS Webview dylib.
final class NativeLibraryResolver {
  NativeLibraryResolver({
    required this.packageRoot,
    String? hostArchitecture,
    NativeFileExists? fileExists,
    NativeLibraryOpener? openLibrary,
  }) : hostArchitecture = hostArchitecture ?? _currentHostArchitecture(),
       _fileExists = fileExists ?? ((path) => File(path).existsSync()),
       _openLibrary = openLibrary ?? DynamicLibrary.open;

  final String packageRoot;
  final String hostArchitecture;
  final NativeFileExists _fileExists;
  final NativeLibraryOpener _openLibrary;

  String libraryPathFor(String architecture) {
    final directory = _directoryFor(architecture, artifact: 'Webview library');
    return File.fromUri(Directory(packageRoot).uri.resolve('native/$directory/libwebview.dylib')).path;
  }

  String shellPathFor(String architecture) {
    final directory = _directoryFor(architecture, artifact: 'tauriel_shell executable');
    return File.fromUri(Directory(packageRoot).uri.resolve('native/$directory/tauriel_shell')).path;
  }

  String resolveShell() {
    final path = shellPathFor(hostArchitecture);
    if (!_fileExists(path)) {
      throw NativeLibraryLoadException(
        failureClass: NativeLibraryFailureClass.missingFile,
        path: path,
        hostArchitecture: hostArchitecture,
        artifact: 'tauriel_shell executable',
      );
    }
    return path;
  }

  DynamicLibrary open() {
    final path = libraryPathFor(hostArchitecture);
    if (!_fileExists(path)) {
      throw NativeLibraryLoadException(
        failureClass: NativeLibraryFailureClass.missingFile,
        path: path,
        hostArchitecture: hostArchitecture,
      );
    }
    try {
      return _openLibrary(path);
    } catch (error) {
      throw NativeLibraryLoadException(
        failureClass: _classifyLoaderFailure(error),
        path: path,
        hostArchitecture: hostArchitecture,
        cause: error,
      );
    }
  }

  NativeLibraryLoadException classifyShellLaunchFailure({required String path, required Object cause}) {
    return NativeLibraryLoadException(
      failureClass: _classifyLoaderFailure(cause),
      path: path,
      hostArchitecture: hostArchitecture,
      artifact: 'tauriel_shell executable',
      cause: cause,
    );
  }

  String _directoryFor(String architecture, {required String artifact}) {
    return switch (architecture) {
      'arm64' => 'macos-arm64',
      'x86_64' => 'macos-x64',
      _ => throw NativeLibraryLoadException(
        failureClass: NativeLibraryFailureClass.unsupportedHostArchitecture,
        path: packageRoot,
        hostArchitecture: architecture,
        artifact: artifact,
      ),
    };
  }
}

/// Locates `tauriel_ffi` through the active package configuration for run mode.
Future<NativeLibraryResolver> packageNativeLibraryResolver() async {
  final libraryUri = await Isolate.resolvePackageUri(Uri.parse('package:tauriel_ffi/tauriel_ffi.dart'));
  if (libraryUri == null || libraryUri.scheme != 'file') {
    throw const NativeLibraryLoadException(
      failureClass: NativeLibraryFailureClass.missingFile,
      path: 'package:tauriel_ffi/tauriel_ffi.dart',
      hostArchitecture: 'unknown',
      cause: 'Package root could not be resolved from package_config.json',
    );
  }
  final packageRoot = File.fromUri(libraryUri).parent.parent.path;
  return NativeLibraryResolver(packageRoot: packageRoot);
}

String _currentHostArchitecture() {
  return switch (Abi.current()) {
    Abi.macosArm64 => 'arm64',
    Abi.macosX64 => 'x86_64',
    final abi => abi.toString(),
  };
}

NativeLibraryFailureClass _classifyLoaderFailure(Object error) {
  final detail = error.toString().toLowerCase();
  if (detail.contains('incompatible architecture') ||
      detail.contains('wrong architecture') ||
      detail.contains('no suitable image found') ||
      detail.contains('bad cpu type in executable') ||
      detail.contains('exec format error')) {
    return NativeLibraryFailureClass.wrongArchitecture;
  }
  if (detail.contains('code signature') ||
      detail.contains('library load disallowed') ||
      detail.contains('not valid for use in process') ||
      detail.contains('different team ids') ||
      detail.contains('system policy') ||
      detail.contains('operation not permitted')) {
    return NativeLibraryFailureClass.gatekeeperSignature;
  }
  return NativeLibraryFailureClass.loadFailure;
}
