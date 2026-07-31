import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:mime/mime.dart';
import 'package:path/path.dart' as p;

import 'config.dart';

const _reservedRootSegments = {'assets', 'command', 'events'};

/// Selects source-tree assets in debug mode and app-bundle resources otherwise.
AssetResolver assetResolverForConfig(AppConfig config, {String? projectRoot, String? resourcesRoot}) {
  if (!config.debug) {
    return BundleResourcesResolver(resourcesRoot: resourcesRoot);
  }
  final root = projectRoot ?? Directory.current.path;
  return CompositeAssetResolver([
    PackageConfigAssetResolver(packageConfigPath: p.join(root, '.dart_tool', 'package_config.json')),
    FileSystemAssetResolver(root: p.join(root, 'web'), bundlePrefix: 'web'),
  ]);
}

/// Resolved frontend asset bytes and HTTP metadata.
class AssetData {
  const AssetData({required this.bytes, required this.contentType});

  final Uint8List bytes;
  final String contentType;
}

/// One runtime asset exposed to build packaging through the same resolver.
class AssetEntry {
  const AssetEntry({required this.path, required this.destinationPath, required this.data});

  /// Transport-independent runtime path, without a leading slash.
  final String path;

  /// POSIX destination below the macOS app bundle root.
  final String destinationPath;

  final AssetData data;
}

/// Resolves and enumerates runtime assets through one shared contract.
abstract interface class AssetResolver {
  Future<AssetData?> resolve(String path);

  Stream<AssetEntry> enumerate();
}

/// Ordered resolver chain. The first matching resolver owns each path.
class CompositeAssetResolver implements AssetResolver {
  CompositeAssetResolver(Iterable<AssetResolver> resolvers) : resolvers = List.unmodifiable(resolvers);

  final List<AssetResolver> resolvers;

  @override
  Future<AssetData?> resolve(String path) async {
    if (_safeAssetPath(path) == null) {
      return null;
    }
    for (final resolver in resolvers) {
      final asset = await resolver.resolve(path);
      if (asset != null) {
        return asset;
      }
    }
    return null;
  }

  @override
  Stream<AssetEntry> enumerate() async* {
    final emitted = <String>{};
    for (final resolver in resolvers) {
      await for (final entry in resolver.enumerate()) {
        if (emitted.add(entry.path)) {
          yield entry;
        }
      }
    }
  }
}

/// Resolves assets under one filesystem root without escaping through paths or symlinks.
class FileSystemAssetResolver implements AssetResolver {
  FileSystemAssetResolver({required this.root, this.urlPrefix = '', required this.bundlePrefix}) {
    if (_safePrefix(urlPrefix) == null) {
      throw ArgumentError.value(urlPrefix, 'urlPrefix', 'must be a safe relative asset prefix');
    }
    if (_safePrefix(bundlePrefix) == null || bundlePrefix.isEmpty) {
      throw ArgumentError.value(bundlePrefix, 'bundlePrefix', 'must be a non-empty safe relative prefix');
    }
  }

  final String root;
  final String urlPrefix;
  final String bundlePrefix;

  @override
  Future<AssetData?> resolve(String path) async {
    final relativePath = _relativePath(path);
    if (relativePath == null) {
      return null;
    }
    return _read(relativePath);
  }

  @override
  Stream<AssetEntry> enumerate() async* {
    final rootDirectory = Directory(root);
    if (!await rootDirectory.exists()) {
      return;
    }

    final files = await rootDirectory
        .list(recursive: true, followLinks: false)
        .where((entity) => entity is File)
        .cast<File>()
        .toList();
    files.sort((left, right) => left.path.compareTo(right.path));

    for (final file in files) {
      final relativePath = p.relative(file.path, from: root).replaceAll(p.separator, '/');
      if (_safeAssetPath(relativePath) == null) {
        continue;
      }
      if (urlPrefix.isEmpty && _reservedRootSegments.contains(p.posix.split(relativePath).first)) {
        continue;
      }
      final data = await _read(relativePath);
      if (data == null) {
        continue;
      }
      final logicalPath = urlPrefix.isEmpty ? relativePath : p.posix.join(urlPrefix, relativePath);
      yield AssetEntry(
        path: logicalPath,
        destinationPath: p.posix.join('Contents', 'Resources', bundlePrefix, relativePath),
        data: data,
      );
    }
  }

  String? _relativePath(String path) {
    final safePath = _safeAssetPath(path);
    if (safePath == null) {
      return null;
    }
    if (urlPrefix.isEmpty) {
      return _reservedRootSegments.contains(p.posix.split(safePath).first) ? null : safePath;
    }
    final prefix = '$urlPrefix/';
    return safePath.startsWith(prefix) ? safePath.substring(prefix.length) : null;
  }

  Future<AssetData?> _read(String relativePath) async {
    try {
      final rootPath = await Directory(root).resolveSymbolicLinks();
      final file = File(p.joinAll([root, ...p.posix.split(relativePath)]));
      if (!await file.exists()) {
        return null;
      }
      final filePath = await file.resolveSymbolicLinks();
      if (!p.isWithin(rootPath, filePath)) {
        return null;
      }
      final bytes = await file.readAsBytes();
      return AssetData(bytes: bytes, contentType: _contentType(relativePath, bytes));
    } on FileSystemException {
      return null;
    }
  }
}

/// Resolves framework assets from a dev workspace's package_config.json.
class PackageConfigAssetResolver implements AssetResolver {
  PackageConfigAssetResolver({required this.packageConfigPath, this.packageName = 'tauriel_components'});

  final String packageConfigPath;
  final String packageName;
  Future<FileSystemAssetResolver?>? _resolverFuture;

  @override
  Future<AssetData?> resolve(String path) async => (await _resolver())?.resolve(path);

  @override
  Stream<AssetEntry> enumerate() async* {
    final resolver = await _resolver();
    if (resolver != null) {
      yield* resolver.enumerate();
    }
  }

  Future<FileSystemAssetResolver?> _resolver() => _resolverFuture ??= _loadResolver();

  Future<FileSystemAssetResolver?> _loadResolver() async {
    try {
      final configFile = File(packageConfigPath).absolute;
      final decoded = jsonDecode(await configFile.readAsString()) as Map<String, dynamic>;
      final packages = decoded['packages'] as List<dynamic>?;
      final package = packages?.cast<Map<String, dynamic>>().where((entry) => entry['name'] == packageName).firstOrNull;
      final rootUri = package?['rootUri'] as String?;
      if (rootUri == null) {
        return null;
      }
      final packageRoot = configFile.uri.resolve(rootUri);
      if (packageRoot.scheme != 'file') {
        return null;
      }
      return FileSystemAssetResolver(
        root: p.join(packageRoot.toFilePath(), 'assets'),
        urlPrefix: 'assets',
        bundlePrefix: 'assets',
      );
    } on FileSystemException catch (_) {
      return null;
    } on FormatException catch (_) {
      return null;
    } on TypeError catch (_) {
      return null;
    }
  }
}

/// Resolves packaged app and framework assets below Contents/Resources.
class BundleResourcesResolver implements AssetResolver {
  BundleResourcesResolver({String? resourcesRoot})
    : resourcesRoot = resourcesRoot ?? p.normalize(p.join(p.dirname(Platform.resolvedExecutable), '..', 'Resources')),
      _delegate = CompositeAssetResolver([
        FileSystemAssetResolver(
          root: p.join(
            resourcesRoot ?? p.normalize(p.join(p.dirname(Platform.resolvedExecutable), '..', 'Resources')),
            'web',
          ),
          bundlePrefix: 'web',
        ),
        FileSystemAssetResolver(
          root: p.join(
            resourcesRoot ?? p.normalize(p.join(p.dirname(Platform.resolvedExecutable), '..', 'Resources')),
            'assets',
          ),
          urlPrefix: 'assets',
          bundlePrefix: 'assets',
        ),
      ]);

  final String resourcesRoot;
  final AssetResolver _delegate;

  @override
  Future<AssetData?> resolve(String path) => _delegate.resolve(path);

  @override
  Stream<AssetEntry> enumerate() => _delegate.enumerate();
}

String? _safeAssetPath(String path) {
  if (path.isEmpty || path.startsWith('/') || p.isAbsolute(path) || path.contains(r'\') || path.contains('\u0000')) {
    return null;
  }
  late final String decoded;
  try {
    decoded = Uri.decodeComponent(path);
  } on FormatException {
    return null;
  }
  if (decoded.startsWith('/') || p.isAbsolute(decoded) || decoded.contains(r'\') || decoded.contains('\u0000')) {
    return null;
  }
  final segments = decoded.split('/');
  if (segments.any((segment) => segment.isEmpty || segment == '.' || segment == '..')) {
    return null;
  }
  return p.posix.joinAll(segments);
}

String? _safePrefix(String prefix) => prefix.isEmpty ? '' : _safeAssetPath(prefix);

String _contentType(String path, Uint8List bytes) {
  final contentType = lookupMimeType(path, headerBytes: bytes.take(16).toList()) ?? 'application/octet-stream';
  const textApplications = {'application/javascript', 'application/json', 'application/xml', 'image/svg+xml'};
  return contentType.startsWith('text/') || textApplications.contains(contentType)
      ? '$contentType; charset=utf-8'
      : contentType;
}
