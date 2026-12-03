import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'custom_theme.dart';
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
  CustomThemeStore({Future<Directory> Function()? rootDirectory})
      : _rootDirectory = rootDirectory ?? _defaultRoot;

  final Future<Directory> Function() _rootDirectory;

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'themes', 'v1'));
  }

  Future<Directory> _root() async {
    final root = await _rootDirectory();
    await root.create(recursive: true);
    return root;
  }

  Future<CustomThemeImportResult> importDky(String sourcePath) async {
    final source = File(sourcePath);
    final bytes = await source.readAsBytes();
    final theme = DkyCodec.decode(bytes);
    return installTheme(theme);
  }

  Future<CustomThemeImportResult> installTheme(CustomTheme theme) async {
    final root = await _root();
    final existing = await load(theme.id);
    if (existing != null && existing.contentHash == theme.contentHash) {
      return CustomThemeImportResult(theme: existing, deduplicated: true);
    }
    final installed =
        existing == null ? theme : theme.withId(const Uuid().v4());
    final destination = Directory(p.join(root.path, installed.id));
    if (await destination.exists()) {
      final other = await load(installed.id);
      if (other != null && other.contentHash == installed.contentHash) {
        return CustomThemeImportResult(theme: other, deduplicated: true);
      }
      return installTheme(installed.withId(const Uuid().v4()));
    }
    final themes = await listThemes();
    if (themes.length >= 50) {
      throw const CustomThemeValidationException('Theme library is full.');
    }
    final themeBytes = installed.assets.values.fold<int>(
      0,
      (total, asset) => total + asset.size,
    );
    if (await _libraryBytes(root) + themeBytes > 500 * 1024 * 1024) {
      throw const CustomThemeValidationException(
          'Theme library size quota exceeded.');
    }
    final stagingRoot = Directory(p.join(root.path, '.staging'));
    final staging = Directory(p.join(stagingRoot.path, const Uuid().v4()));
    try {
      await staging.create(recursive: true);
      await _writeTheme(staging, installed);
      await staging.rename(destination.path);
    } catch (_) {
      await _deleteStaging(stagingRoot, staging);
      rethrow;
    }
    return CustomThemeImportResult(theme: installed, deduplicated: false);
  }

  /// Installs a Theme Studio spec (schema v2) with its assets atomically.
  Future<void> installSpec(
    ThemeSpec spec, {
    Map<String, List<int>> assets = const {},
  }) async {
    final root = await _root();
    if (!isCustomThemeUuid(spec.id)) {
      throw const CustomThemeValidationException(
        'Spec id must be a UUID.',
      );
    }
    final stagingRoot = Directory(p.join(root.parent.path, 'themes-staging'));
    await stagingRoot.create(recursive: true);
    final staging = stagingRoot.createTempSync('spec-');
    try {
      final manifest = File(p.join(staging.path, DkyCodec.manifestPath));
      await manifest.writeAsString(
        jsonEncode(<String, Object?>{
          'format': themeSpecFormat,
          'schemaVersion': themeSpecSchemaVersion,
          'id': spec.id,
          'name': spec.name,
          'author': spec.author,
          'description': spec.description,
          'version': spec.version,
        }),
        flush: true,
      );
      await File(p.join(staging.path, 'theme.json')).writeAsString(
        jsonEncode(spec.toManifest()),
        flush: true,
      );
      for (final entry in assets.entries) {
        final relative = _safeRelative(entry.key);
        final file = File(p.join(staging.path, relative));
        if (!p.isWithin(staging.path, file.path)) {
          throw CustomThemeValidationException('Unsafe asset path: $relative');
        }
        await file.parent.create(recursive: true);
        await file.writeAsBytes(entry.value, flush: true);
      }
      final destination = Directory(p.join(root.path, spec.id));
      await staging.rename(destination.path);
    } catch (_) {
      await _deleteStaging(stagingRoot, staging);
      rethrow;
    }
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

  /// Exports an installed spec (schema v2) as a portable .dky package.
  Future<void> exportSpec(String id, String destinationPath) async {
    final spec = await loadSpec(id);
    if (spec == null) {
      throw StateError('Theme is not installed: $id');
    }
    final root = await _root();
    final directory = Directory(p.join(root.path, id));
    final assets = <String, List<int>>{};
    await for (final entity
        in directory.list(recursive: true, followLinks: false)) {
      if (entity is! File) continue;
      final relative =
          p.relative(entity.path, from: directory.path).replaceAll('\\\\', '/');
      if (relative == DkyCodec.manifestPath || relative == 'theme.json') {
        continue;
      }
      assets[relative] = await entity.readAsBytes();
    }
    final bytes = DkyCodec.encodeSpec(spec: spec, assets: assets);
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

  Future<CustomTheme> exportTheme(String id, String destinationPath) async {
    final theme = await load(id);
    if (theme == null) {
      throw StateError('Theme is not installed: $id');
    }
    final destination = File(destinationPath);
    if (await destination.exists()) {
      throw StateError('Destination already exists: $destinationPath');
    }
    await destination.parent.create(recursive: true);
    final temporary = File('$destinationPath.tmp-${const Uuid().v4()}');
    try {
      final bytes = DkyCodec.encode(theme);
      await temporary.writeAsBytes(bytes, flush: true);
      await temporary.rename(destination.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
    return theme;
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
        p.isAbsolute(value) ||
        RegExp(r'^[a-zA-Z]:').hasMatch(value)) {
      throw CustomThemeValidationException('Unsafe asset path: $value');
    }
    final parts = value.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw CustomThemeValidationException('Unsafe asset path: $value');
    }
    return value;
  }

  Future<int> _libraryBytes(Directory root) async {
    var total = 0;
    await for (final entity in root.list(recursive: true, followLinks: false)) {
      if (entity is File) total += await entity.length();
    }
    return total;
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
