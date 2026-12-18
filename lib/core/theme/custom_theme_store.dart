import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'custom_theme.dart';
import 'theme_signing.dart';
import 'theme_spec.dart';
import 'dky_codec.dart';

class CustomThemeImportResult {
  const CustomThemeImportResult({
    required this.theme,
    required this.deduplicated,
  });

  final CustomTheme theme;
  final bool deduplicated;
}

/// Stores complete themes in Application Support without changing preferences.
class CustomThemeStore {
  CustomThemeStore({
    Future<Directory> Function()? rootDirectory,
    ThemeSigningService? signingService,
  })  : _rootDirectory = rootDirectory ?? _defaultRoot,
        _signingService = signingService ?? ThemeSigningService();

  static const int maxThemeCount = 50;
  static const int maxLibraryBytes = 500 * 1024 * 1024;

  final Future<Directory> Function() _rootDirectory;
  final ThemeSigningService _signingService;
  Future<void> _mutationTail = Future<void>.value();

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'themes', 'v1'));
  }

  Future<Directory> _root() async {
    final root = await _rootDirectory();
    await root.create(recursive: true);
    return root;
  }

  /// Serializes installs so concurrent editor saves cannot overwrite each
  /// other's staging directories or bypass library quotas.
  Future<T> _synchronized<T>(Future<T> Function() operation) {
    final result = _mutationTail.then((_) => operation());
    _mutationTail = result.then<void>(
      (_) {},
      onError: (_, __) {},
    );
    return result;
  }

  /// Imports only a signed package whose payload and signer are accepted.
  Future<CustomThemeImportResult> importDky(String sourcePath) async {
    final source = File(sourcePath);
    if (await source.length() > DkyCodec.maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    final package = await DkyCodec.decodeSignedSpec(
      await source.readAsBytes(),
      signingService: _signingService,
    );
    return _synchronized(() async {
      final root = await _root();
      final incomingHash = _specContentHash(
        package.spec,
        package.assets,
        package.previewPng,
      );

      await for (final entity in root.list(followLinks: false)) {
        if (entity is! Directory) continue;
        final id = p.basename(entity.path);
        if (!isCustomThemeUuid(id)) continue;
        try {
          final existingSpec = await loadSpec(id);
          if (existingSpec == null) continue;
          final existingAssets = await loadSpecResources(id);
          final existingPreview = await loadSpecPreview(id);
          if (_specContentHash(existingSpec, existingAssets, existingPreview) ==
              incomingHash) {
            final existing = await load(id);
            if (existing != null) {
              return CustomThemeImportResult(
                theme: existing,
                deduplicated: true,
              );
            }
          }
        } on CustomThemeValidationException {
          // A corrupt unrelated entry must not turn into a deduplication hit.
        }
      }

      var installed = package.spec;
      while (await Directory(p.join(root.path, installed.id)).exists()) {
        installed = _specWithId(installed, const Uuid().v4());
      }
      await _checkLibraryQuota(
        root,
        incomingBytes: _specStorageBytes(installed, package.assets) +
            (package.previewPng?.length ?? 0),
      );
      final stagingRoot = Directory(
        p.join(root.parent.path, 'themes-staging'),
      );
      await stagingRoot.create(recursive: true);
      final staging = await stagingRoot.createTemp('signed-spec-');
      try {
        await _writeSpec(
          staging,
          installed,
          package.assets,
          previewPng: package.previewPng,
        );
        final destination = Directory(p.join(root.path, installed.id));
        await staging.rename(destination.path);
      } catch (_) {
        await _deleteStaging(stagingRoot, staging);
        rethrow;
      }
      final theme = await load(installed.id);
      if (theme == null) {
        throw StateError('Imported theme could not be loaded.');
      }
      return CustomThemeImportResult(theme: theme, deduplicated: false);
    });
  }

  Future<Map<String, List<int>>> loadSpecResources(String id) async {
    if (!isCustomThemeUuid(id)) return const <String, List<int>>{};
    final root = await _root();
    final directory = Directory(p.join(root.path, id));
    final result = <String, List<int>>{};
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative =
          p.relative(entity.path, from: directory.path).replaceAll('\\', '/');
      if (relative == DkyCodec.manifestPath ||
          relative == 'theme.json' ||
          relative == 'preview.png') {
        continue;
      }
      result[_safeRelative(relative)] = await entity.readAsBytes();
    }
    return Map<String, List<int>>.unmodifiable(result);
  }

  Future<List<int>?> loadSpecPreview(String id) async {
    if (!isCustomThemeUuid(id)) return null;
    final root = await _root();
    final file = File(p.join(root.path, id, 'preview.png'));
    if (!await file.exists() || FileSystemEntity.isLinkSync(file.path)) {
      return null;
    }
    return file.readAsBytes();
  }

  Future<CustomThemeImportResult> installTheme(CustomTheme theme) {
    return _synchronized(() async {
      // Editor-created themes must pass the same strict validation as imports.
      final validated = DkyCodec.decode(DkyCodec.encode(theme));
      final root = await _root();
      var installed = validated;

      // Imports never overwrite a different theme. Keep allocating a fresh id
      // until an unused, non-link directory is available.
      while (true) {
        final destination = Directory(p.join(root.path, installed.id));
        final type = FileSystemEntity.typeSync(
          destination.path,
          followLinks: false,
        );
        if (type == FileSystemEntityType.notFound) break;
        if (type == FileSystemEntityType.directory) {
          final other = await load(installed.id);
          if (other != null && other.contentHash == installed.contentHash) {
            return CustomThemeImportResult(theme: other, deduplicated: true);
          }
        }
        installed = installed.withId(const Uuid().v4());
      }

      await _checkLibraryQuota(
        root,
        incomingBytes: _themeStorageBytes(installed),
      );
      final stagingRoot = Directory(
        p.join(root.parent.path, 'themes-staging'),
      );
      await stagingRoot.create(recursive: true);
      final staging = await stagingRoot.createTemp('theme-');
      try {
        await _writeTheme(staging, installed);
        final destination = Directory(p.join(root.path, installed.id));
        await staging.rename(destination.path);
      } catch (_) {
        await _deleteStaging(stagingRoot, staging);
        rethrow;
      }
      return CustomThemeImportResult(theme: installed, deduplicated: false);
    });
  }

  /// Installs or replaces a Theme Studio spec (schema v2) atomically.
  ///
  /// Validation and quota checks finish before the current installation is
  /// touched. Replacement uses a same-volume staging directory and restores
  /// the previous directory if the new one cannot be committed.
  Future<void> installSpec(
    ThemeSpec spec, {
    Map<String, List<int>> assets = const {},
  }) {
    return _synchronized(() async {
      if (!isCustomThemeUuid(spec.id)) {
        throw const CustomThemeValidationException(
          'Spec id must be a UUID.',
        );
      }
      final root = await _root();
      final ownedAssets = _ownedAssets(assets);
      // encodeSpec performs the common package, manifest, reference, magic and
      // size validation. Decode once more to persist the normalized spec (not
      // unsanitized values supplied directly by the editor).
      final package = DkyCodec.encodeSpec(spec: spec, assets: ownedAssets);
      final normalized = DkyCodec.decodeSpec(package);
      await _checkLibraryQuota(
        root,
        replacingId: normalized.id,
        incomingBytes: _specStorageBytes(normalized, ownedAssets),
      );

      final stagingRoot = Directory(
        p.join(root.parent.path, 'themes-staging'),
      );
      await stagingRoot.create(recursive: true);
      final staging = await stagingRoot.createTemp('spec-');
      try {
        await _writeSpec(staging, normalized, ownedAssets);
        final destination = Directory(p.join(root.path, normalized.id));
        await _replaceDirectory(stagingRoot, staging, destination);
      } catch (_) {
        await _deleteStaging(stagingRoot, staging);
        rethrow;
      }
    });
  }

  /// Loads the installed theme as a Theme Studio spec (schema v2). Legacy
  /// v1 themes are transparently migrated so the editor and renderer see a
  /// uniform model.
  Future<ThemeSpec?> loadSpec(String id) async {
    if (!isCustomThemeUuid(id)) return null;
    final root = await _root();
    final directory = Directory(p.join(root.path, id));
    final manifest = File(p.join(directory.path, DkyCodec.manifestPath));
    if (!await manifest.exists()) return null;
    final archive = await _archiveFromDirectory(directory);
    final spec = DkyCodec.decodeSpec(ZipEncoder().encode(archive));
    if (spec.id != id) {
      throw const CustomThemeValidationException(
        'Installed theme ID does not match its directory.',
      );
    }
    return spec;
  }

  Future<CustomTheme?> load(String id) async {
    if (!isCustomThemeUuid(id)) return null;
    final root = await _root();
    final directory = Directory(p.join(root.path, id));
    final manifest = File(p.join(directory.path, DkyCodec.manifestPath));
    if (!await manifest.exists()) return null;
    final archive = await _archiveFromDirectory(directory);
    final encoded = ZipEncoder().encode(archive);
    CustomTheme theme;
    try {
      theme = DkyCodec.decode(encoded);
    } on CustomThemeValidationException {
      // Schema v2 package: build the legacy view with the real asset
      // bytes so the v1 pipeline (catalog, hydration, background) keeps
      // working uniformly.
      final spec = DkyCodec.decodeSpec(encoded);
      theme = DkyCodec.customThemeFromSpec(
        spec,
        assetBytes: await _readSpecAssets(directory, spec),
      );
    }
    if (theme.id != id) {
      throw const CustomThemeValidationException(
        'Installed theme ID does not match its directory.',
      );
    }
    return theme;
  }

  /// Reads the asset bytes referenced by the spec from its directory.
  Future<Map<String, List<int>>> _readSpecAssets(
    Directory directory,
    ThemeSpec spec,
  ) async {
    final result = <String, List<int>>{};
    final references = <String>[
      for (final role in spec.typography.values)
        if (role.fontAssetId != null) role.fontAssetId!,
      if (spec.wallpaper.assetId != null) spec.wallpaper.assetId!,
    ];
    for (final reference in references) {
      final file = File(p.join(directory.path, reference));
      if (!p.isWithin(directory.path, file.path)) continue;
      if (!await file.exists()) continue;
      result[reference] = await file.readAsBytes();
    }
    return result;
  }

  Future<List<CustomTheme>> listThemes() async {
    final root = await _root();
    final themes = <CustomTheme>[];
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final id = p.basename(entity.path);
      if (!isCustomThemeUuid(id)) continue;
      final theme = await load(id);
      if (theme != null) themes.add(theme);
    }
    themes.sort((a, b) => a.name.compareTo(b.name));
    return themes;
  }

  Future<File?> specAssetFile(String themeId, String? assetPath) async {
    if (!isCustomThemeUuid(themeId) || assetPath == null) return null;
    final relative = _safeRelative(assetPath);
    final root = await _root();
    final directory = Directory(p.join(root.path, themeId));
    final file = File(p.join(directory.path, relative));
    if (!p.isWithin(directory.path, file.path) ||
        !await file.exists() ||
        FileSystemEntity.isLinkSync(file.path)) {
      return null;
    }
    return file;
  }

  Future<File?> assetFile(CustomTheme theme, String? assetPath) async {
    if (assetPath == null || !theme.assets.containsKey(assetPath)) return null;
    final root = await _root();
    final directory = Directory(p.join(root.path, theme.id));
    final file = File(p.join(directory.path, assetPath));
    if (!p.isWithin(directory.path, file.path)) return null;
    if (!await file.exists() || FileSystemEntity.isLinkSync(file.path)) {
      return null;
    }
    return file;
  }

  /// Exports an installed spec as a signed portable v3 package.
  Future<void> exportSpec(String id, String destinationPath) async {
    final spec = await loadSpec(id);
    if (spec == null) {
      throw StateError('Theme is not installed: $id');
    }
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: spec,
      assets: await loadSpecResources(id),
      previewPng: await loadSpecPreview(id),
      signingService: _signingService,
    );
    await _writeExport(destinationPath, bytes);
  }

  /// Exports the current editor draft without installing it first.
  ///
  /// This uses the same strict package validation and atomic destination write
  /// as installed-spec exports. Library quotas do not apply to exports.
  Future<void> exportSpecDraft(
    ThemeSpec spec,
    String destinationPath, {
    Map<String, List<int>> assets = const {},
    List<int>? previewPng,
  }) async {
    if (!isCustomThemeUuid(spec.id)) {
      throw const CustomThemeValidationException('Spec id must be a UUID.');
    }
    final ownedAssets = _ownedAssets(assets);
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: spec,
      assets: ownedAssets,
      previewPng: previewPng,
      signingService: _signingService,
    );
    await _writeExport(destinationPath, bytes);
  }

  Future<CustomTheme> exportTheme(String id, String destinationPath) async {
    final theme = await load(id);
    if (theme == null) {
      throw StateError('Theme is not installed: $id');
    }
    await exportSpec(id, destinationPath);
    return theme;
  }

  Future<void> _writeExport(String destinationPath, List<int> bytes) async {
    final destination = File(destinationPath);
    if (await destination.exists()) {
      throw StateError('Destination already exists: $destinationPath');
    }
    await destination.parent.create(recursive: true);
    final temporary = File('$destinationPath.tmp-${const Uuid().v4()}');
    try {
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }

  Future<void> _writeTheme(Directory directory, CustomTheme theme) async {
    final manifest = File(p.join(directory.path, DkyCodec.manifestPath));
    await manifest.writeAsString(
      jsonEncode(theme.toManifest()),
      flush: true,
    );
    for (final asset in theme.assets.values) {
      final relative = _safeRelative(asset.path);
      final file = File(p.join(directory.path, relative));
      if (!p.isWithin(directory.path, file.path)) {
        throw CustomThemeValidationException('Unsafe asset path: $relative');
      }
      await file.parent.create(recursive: true);
      await file.writeAsBytes(asset.bytes, flush: true);
    }
  }

  Future<void> _writeSpec(
    Directory directory,
    ThemeSpec spec,
    Map<String, List<int>> assets, {
    List<int>? previewPng,
  }) async {
    final manifest = File(p.join(directory.path, DkyCodec.manifestPath));
    await manifest.writeAsString(
      jsonEncode(_specManifest(spec, assets)),
      flush: true,
    );
    await File(p.join(directory.path, 'theme.json')).writeAsString(
      jsonEncode(spec.toManifest()),
      flush: true,
    );
    if (previewPng != null) {
      await File(p.join(directory.path, 'preview.png')).writeAsBytes(
        previewPng,
        flush: true,
      );
    }
    for (final entry in assets.entries) {
      final relative = _safeRelative(entry.key);
      final file = File(p.join(directory.path, relative));
      if (!p.isWithin(directory.path, file.path)) {
        throw CustomThemeValidationException('Unsafe asset path: $relative');
      }
      await file.parent.create(recursive: true);
      await file.writeAsBytes(entry.value, flush: true);
    }
  }

  Map<String, Object?> _specManifest(
    ThemeSpec spec,
    Map<String, List<int>> assets,
  ) =>
      <String, Object?>{
        'format': themeSpecFormat,
        'schemaVersion': themeSpecSchemaVersion,
        'id': spec.id,
        'name': spec.name,
        'author': spec.author,
        'description': spec.description,
        'version': spec.version,
        'assets': assets.entries
            .map(
              (entry) => <String, Object?>{
                'path': entry.key,
                'size': entry.value.length,
                'sha256': cryptoSha256(entry.value),
              },
            )
            .toList(growable: false),
      };

  ThemeSpec _specWithId(ThemeSpec spec, String id) => ThemeSpec(
        id: id,
        name: spec.name,
        author: spec.author,
        description: spec.description,
        version: spec.version,
        basePresetId: spec.basePresetId,
        palette: spec.palette,
        typography: spec.typography,
        wallpaper: spec.wallpaper,
        surfaces: spec.surfaces,
        overrides: spec.overrides,
        screenOverrides: spec.screenOverrides,
        sourceSchemaVersion: spec.sourceSchemaVersion,
      );

  String _specContentHash(
    ThemeSpec spec,
    Map<String, List<int>> assets,
    List<int>? previewPng,
  ) {
    final manifest = Map<String, Object?>.of(spec.toManifest())..['id'] = '';
    final assetEntries = assets.entries.toList(growable: false)
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    return cryptoSha256(
      utf8.encode(
        jsonEncode(<String, Object?>{
          'theme': manifest,
          'assets': <Map<String, Object?>>[
            for (final entry in assetEntries)
              <String, Object?>{
                'path': entry.key.toLowerCase(),
                'sha256': cryptoSha256(entry.value),
              },
          ],
          'previewSha256': previewPng == null ? null : cryptoSha256(previewPng),
        }),
      ),
    );
  }

  Map<String, List<int>> _ownedAssets(Map<String, List<int>> assets) {
    final result = <String, List<int>>{};
    for (final entry in assets.entries) {
      final path = _safeRelative(entry.key);
      result[path] = List<int>.unmodifiable(entry.value);
    }
    return result;
  }

  int _themeStorageBytes(CustomTheme theme) {
    return utf8.encode(jsonEncode(theme.toManifest())).length +
        theme.assets.values.fold<int>(
          0,
          (total, asset) => total + asset.size,
        );
  }

  int _specStorageBytes(
    ThemeSpec spec,
    Map<String, List<int>> assets,
  ) {
    final manifestBytes = utf8.encode(jsonEncode(_specManifest(spec, assets)));
    final themeBytes = utf8.encode(jsonEncode(spec.toManifest()));
    return manifestBytes.length +
        themeBytes.length +
        assets.values.fold<int>(
          0,
          (total, bytes) => total + bytes.length,
        );
  }

  Future<void> _checkLibraryQuota(
    Directory root, {
    String? replacingId,
    required int incomingBytes,
  }) async {
    // The previous copy of an upserted theme is not counted against the new
    // copy. Both install paths therefore enforce exactly the same limits.
    final usage = await _libraryUsage(root, excludeId: replacingId);
    if (usage.count + 1 > maxThemeCount) {
      throw const CustomThemeValidationException('Theme library is full.');
    }
    if (usage.bytes + incomingBytes > maxLibraryBytes) {
      throw const CustomThemeValidationException(
        'Theme library size quota exceeded.',
      );
    }
  }

  Future<_LibraryUsage> _libraryUsage(
    Directory root, {
    String? excludeId,
  }) async {
    var count = 0;
    var bytes = 0;
    await for (final entity in root.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final id = p.basename(entity.path);
      if (!isCustomThemeUuid(id) || id == excludeId) continue;
      count += 1;
      await for (final child
          in entity.list(recursive: true, followLinks: false)) {
        if (child is File) bytes += await child.length();
      }
    }
    return _LibraryUsage(count: count, bytes: bytes);
  }

  Future<Archive> _archiveFromDirectory(Directory directory) async {
    final archive = Archive();
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative =
          p.relative(entity.path, from: directory.path).replaceAll('\\', '/');
      final safe = _safeRelative(relative);
      final bytes = await entity.readAsBytes();
      archive.add(ArchiveFile.bytes(safe, bytes));
    }
    return archive;
  }

  String _safeRelative(String value) {
    if (value.isEmpty ||
        value.length > 128 ||
        value.contains('\\') ||
        value.contains('\u0000') ||
        value.startsWith('/') ||
        value.endsWith('/') ||
        p.posix.isAbsolute(value) ||
        RegExp(r'^[a-zA-Z]:').hasMatch(value) ||
        RegExp(r'[:<>"|?*]').hasMatch(value) ||
        RegExp(r'[\x00-\x1f]').hasMatch(value)) {
      throw CustomThemeValidationException('Unsafe asset path: $value');
    }
    final parts = value.split('/');
    final windowsDevice = RegExp(
      r'^(con|prn|aux|nul|com[1-9]|lpt[1-9])(?:\.|$)',
      caseSensitive: false,
    );
    if (parts.any(
      (part) =>
          part.isEmpty ||
          part == '.' ||
          part == '..' ||
          part.endsWith(' ') ||
          part.endsWith('.') ||
          windowsDevice.hasMatch(part),
    )) {
      throw CustomThemeValidationException('Unsafe asset path: $value');
    }
    return value;
  }

  Future<void> _replaceDirectory(
    Directory stagingRoot,
    Directory staging,
    Directory destination,
  ) async {
    Directory? backup;
    var committed = false;
    try {
      final type = FileSystemEntity.typeSync(
        destination.path,
        followLinks: false,
      );
      if (type != FileSystemEntityType.notFound &&
          type != FileSystemEntityType.directory) {
        throw CustomThemeValidationException(
          'Installed theme path is not a directory: ${destination.path}',
        );
      }
      if (type == FileSystemEntityType.directory) {
        backup = Directory(
          p.join(stagingRoot.path, 'backup-${const Uuid().v4()}'),
        );
        await destination.rename(backup.path);
      }
      try {
        await staging.rename(destination.path);
        committed = true;
      } catch (_) {
        if (backup != null &&
            await backup.exists() &&
            !await destination.exists()) {
          await backup.rename(destination.path);
        }
        rethrow;
      }
    } finally {
      await _deleteStaging(stagingRoot, staging);
      if (committed && backup != null && await backup.exists()) {
        try {
          await backup.delete(recursive: true);
        } on FileSystemException {
          // The new version is already committed. A stale backup outside the
          // library does not affect loads or quotas and can be removed later.
        }
      }
    }
  }

  Future<void> _deleteStaging(Directory root, Directory staging) async {
    if (!p.isWithin(root.path, staging.path) ||
        root.path == staging.path ||
        !await staging.exists()) {
      return;
    }
    await staging.delete(recursive: true);
  }
}

class _LibraryUsage {
  const _LibraryUsage({required this.count, required this.bytes});

  final int count;
  final int bytes;
}
