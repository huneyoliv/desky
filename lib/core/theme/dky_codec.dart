import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';

import 'custom_theme.dart';
import 'theme_palette.dart';
import 'theme_signing.dart';
import 'theme_spec.dart';

/// Strict reader/writer for self-contained Desky theme packages.
class DkyCodec {
  static const int maxPackageBytes = 80 * 1024 * 1024;
  static const int maxUncompressedBytes = 75 * 1024 * 1024;
  static const int maxManifestBytes = 64 * 1024;
  static const int maxAssetBytes = 50 * 1024 * 1024;
  static const int maxEntries = 8;
  static const int maxSpecEntries = 20;
  static const int maxThemeBytes = 256 * 1024;
  static const int maxSignatureBytes = 16 * 1024;
  static const int signedPackageSchemaVersion = 3;
  static const String signaturePath = 'signature.json';
  static const String manifestPath = 'manifest.json';

  static List<int> encode(CustomTheme theme) {
    final manifest = utf8.encode(jsonEncode(theme.toManifest()));
    if (manifest.length > maxManifestBytes) {
      throw const CustomThemeValidationException('Manifest is too large.');
    }
    final archive = Archive();
    archive.add(ArchiveFile.bytes(manifestPath, manifest));
    var total = manifest.length;
    for (final asset in theme.assets.values) {
      if (asset.size > maxAssetBytes) {
        throw CustomThemeValidationException(
            'Asset is too large: ${asset.path}');
      }
      total += asset.size;
      archive.add(ArchiveFile.bytes(asset.path, asset.bytes));
    }
    if (total > maxUncompressedBytes) {
      throw const CustomThemeValidationException(
        'Theme package exceeds the uncompressed size limit.',
      );
    }
    final bytes = ZipEncoder().encode(archive);
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    // Export only packages that also pass the strict import validation.
    decode(bytes);
    return Uint8List.fromList(bytes);
  }

  static CustomTheme decode(List<int> bytes) {
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.length > maxEntries) {
      throw const CustomThemeValidationException('Too many package entries.');
    }
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) {
        throw CustomThemeValidationException(
          'Directories and links are not allowed: ${entry.name}',
        );
      }
      _safePath(entry.name);
      final key = entry.name.toLowerCase();
      if (entries.containsKey(key)) {
        throw CustomThemeValidationException(
          'Duplicate case-insensitive entry: ${entry.name}',
        );
      }
      if (entry.size > maxAssetBytes) {
        throw CustomThemeValidationException(
            'Asset is too large: ${entry.name}');
      }
      total += entry.size;
      if (total > maxUncompressedBytes) {
        throw const CustomThemeValidationException(
          'Theme package exceeds the uncompressed size limit.',
        );
      }
      entries[key] = entry;
    }
    final manifestEntry = entries[manifestPath];
    if (manifestEntry == null) {
      throw const CustomThemeValidationException('manifest.json is missing.');
    }
    if (manifestEntry.size > maxManifestBytes) {
      throw const CustomThemeValidationException('Manifest is too large.');
    }
    final manifest = _map(
      jsonDecode(utf8.decode(_read(manifestEntry))),
      'manifest',
    );
    return _fromManifest(manifest, entries);
  }

  static CustomTheme _fromManifest(
    Map<String, dynamic> manifest,
    Map<String, ArchiveFile> entries,
  ) {
    if (manifest['format'] != dkyThemeFormat ||
        manifest['schemaVersion'] != dkyThemeSchemaVersion) {
      throw const CustomThemeValidationException('Unsupported theme format.');
    }
    final id = _text(manifest['id'], 'id');
    final name = _text(manifest['name'], 'name');
    final paletteMap = _map(manifest['palette'], 'palette');
    final brightness = _brightness(paletteMap['brightness']);
    final colors = <String, String>{};
    for (final entry in paletteMap.entries) {
      if (entry.key == 'brightness') continue;
      colors[entry.key] = _color(entry.value);
    }
    const requiredColors = <String>{
      'background',
      'surface',
      'surfaceLight',
      'card',
      'border',
      'primary',
      'primaryDark',
      'primaryLight',
      'accent',
      'accentDark',
      'outline',
      'textPrimary',
      'textSecondary',
      'textMuted',
      'heatmapL1',
      'heatmapL2',
      'heatmapL3',
      'heatmapL4',
    };
    if (colors.length != requiredColors.length ||
        !colors.keys.toSet().containsAll(requiredColors)) {
      throw const CustomThemeValidationException(
        'Palette must contain exactly the 18 supported colors.',
      );
    }
    final palette = customPaletteFromManifest(
      colors,
      brightness: brightness,
      id: id,
      nameKey: name,
    );
    final fonts = CustomThemeFonts(
      body: _font(_map(_map(manifest['fonts'], 'fonts')['body'], 'fonts.body')),
      display: _font(
        _map(_map(manifest['fonts'], 'fonts')['display'], 'fonts.display'),
      ),
      timer: _font(
        _map(_map(manifest['fonts'], 'fonts')['timer'], 'fonts.timer'),
      ),
    );
    final background = _background(manifest['background']);
    final navigation = _navigation(manifest['navigation']);
    final assets = <String, CustomThemeAsset>{};
    for (final raw in _list(manifest['assets'], 'assets')) {
      final item = _map(raw, 'asset');
      final path = _safePath(_text(item['path'], 'asset.path'));
      final expectedSize = _integer(item['size'], 'asset.size');
      final expectedHash = _text(item['sha256'], 'asset.sha256');
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(expectedHash)) {
        throw const CustomThemeValidationException('Invalid asset SHA-256.');
      }
      if (expectedSize <= 0 || expectedSize > maxAssetBytes) {
        throw CustomThemeValidationException('Invalid asset size: $path');
      }
      final key = path.toLowerCase();
      if (assets.containsKey(key)) {
        throw CustomThemeValidationException(
          'Duplicate case-insensitive asset path: $path',
        );
      }
      final entry = entries[key];
      if (entry == null) {
        throw CustomThemeValidationException('Missing asset: $path');
      }
      final data = _read(entry);
      if (data.length != expectedSize) {
        throw CustomThemeValidationException('Asset size mismatch: $path');
      }
      if (cryptoSha256(data) != expectedHash) {
        throw CustomThemeValidationException('Asset hash mismatch: $path');
      }
      assets[key] = CustomThemeAsset(path: path, bytes: data);
    }
    final references = <String, String>{};
    if (background.kind == CustomThemeBackgroundKind.image ||
        background.kind == CustomThemeBackgroundKind.video) {
      final path = background.asset;
      if (path == null) {
        throw const CustomThemeValidationException(
            'Background asset is missing.');
      }
      references[path.toLowerCase()] =
          background.kind == CustomThemeBackgroundKind.image
              ? 'image'
              : 'video';
    }
    for (final font in [fonts.body, fonts.display, fonts.timer]) {
      final path = font.asset;
      if (path != null) references[path.toLowerCase()] = 'font';
    }
    if (references.length != assets.length) {
      throw const CustomThemeValidationException(
        'Every asset must be referenced by the background or a font.',
      );
    }
    for (final key in references.keys) {
      if (!assets.containsKey(key)) {
        throw CustomThemeValidationException(
            'Undeclared asset reference: $key');
      }
    }
    if (entries.length != assets.length + 1) {
      throw const CustomThemeValidationException(
        'Package entries do not match the declared assets.',
      );
    }
    for (final entry in references.entries) {
      final bytes = assets[entry.key]!.bytes;
      if (entry.value == 'image' && bytes.length > 20 * 1024 * 1024) {
        throw CustomThemeValidationException(
            'Background is too large: ${entry.key}');
      }
      if (entry.value == 'font' && bytes.length > 20 * 1024 * 1024) {
        throw CustomThemeValidationException('Font is too large: ${entry.key}');
      }
      if (entry.value == 'video' && bytes.length > 50 * 1024 * 1024) {
        throw CustomThemeValidationException(
            'Video is too large: ${entry.key}');
      }
      _validateMagic(entry.key, entry.value, bytes);
    }
    return CustomTheme.create(
      id: id,
      name: name,
      author: _text(manifest['author'], 'author'),
      palette: palette,
      fonts: fonts,
      background: background,
      navigation: navigation,
      assets: assets.values,
    );
  }

  static CustomThemeBackground _background(Object? value) {
    final map = _map(value, 'background');
    switch (_text(map['kind'], 'background.kind')) {
      case 'preset':
        final preset = _text(map['value'], 'background.value');
        if (!const {'theme', 'aurora', 'sunset'}.contains(preset)) {
          throw const CustomThemeValidationException(
              'Unknown background preset.');
        }
        return CustomThemeBackground.preset(preset);
      case 'image':
        return CustomThemeBackground.image(
          _safePath(_text(map['asset'], 'background.asset')),
        );
      case 'video':
        return CustomThemeBackground.video(
          _safePath(_text(map['asset'], 'background.asset')),
        );
      default:
        throw const CustomThemeValidationException('Unknown background kind.');
    }
  }

  static CustomThemeFont _font(Map<String, dynamic> map) {
    final asset = map['asset'];
    return CustomThemeFont(
      family: _text(map['family'], 'font.family'),
      asset: asset == null ? null : _safePath(_text(asset, 'font.asset')),
    );
  }

  static CustomThemeNavigation _navigation(Object? value) {
    switch (_text(value, 'navigation')) {
      case 'solid':
        return CustomThemeNavigation.solid;
      case 'transparent':
        return CustomThemeNavigation.transparent;
      default:
        throw const CustomThemeValidationException('Unknown navigation style.');
    }
  }

  static Brightness _brightness(Object? value) {
    switch (_text(value, 'palette.brightness')) {
      case 'light':
        return Brightness.light;
      case 'dark':
        return Brightness.dark;
      default:
        throw const CustomThemeValidationException('Invalid brightness.');
    }
  }

  static String _color(Object? value) {
    final color = _text(value, 'color');
    if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)) {
      throw CustomThemeValidationException('Invalid color: $color');
    }
    return color.toUpperCase();
  }

  static String _text(Object? value, String field) {
    if (value is! String || value.trim().isEmpty) {
      throw CustomThemeValidationException(
          '$field must be a non-empty string.');
    }
    return value;
  }

  static int _integer(Object? value, String field) {
    if (value is! int) {
      throw CustomThemeValidationException('$field must be an integer.');
    }
    return value;
  }

  static List<Object?> _list(Object? value, String field) {
    if (value is! List<Object?>) {
      throw CustomThemeValidationException('$field must be a list.');
    }
    return value;
  }

  static Map<String, dynamic> _map(Object? value, String field) {
    if (value is! Map) {
      throw CustomThemeValidationException('$field must be an object.');
    }
    return value.map((key, value) => MapEntry(key.toString(), value));
  }

  static String _safePath(String path) {
    if (path.isEmpty ||
        path.length > 128 ||
        path.contains('\\') ||
        path.contains('\u0000') ||
        path.startsWith('/') ||
        path.endsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(path)) {
      throw CustomThemeValidationException('Unsafe asset path: $path');
    }
    final parts = path.split('/');
    if (parts.any((part) => part.isEmpty || part == '.' || part == '..')) {
      throw CustomThemeValidationException('Unsafe asset path: $path');
    }
    return path;
  }

  static List<int> _read(ArchiveFile file) {
    final data = file.readBytes();
    if (data == null) {
      throw CustomThemeValidationException('Cannot read asset: ${file.name}');
    }
    if (data.length != file.size) {
      throw CustomThemeValidationException('Truncated asset: ${file.name}');
    }
    return data;
  }

  static void _validateMagic(String path, String role, List<int> bytes) {
    final lower = path.toLowerCase();
    final extension = lower.contains('.') ? lower.split('.').last : '';
    if (role == 'image' &&
        !const {'png', 'jpg', 'jpeg', 'webp'}.contains(extension)) {
      throw CustomThemeValidationException(
          'Unsupported background format: $path');
    }
    if (role == 'font' && !const {'ttf', 'otf'}.contains(extension)) {
      throw CustomThemeValidationException('Unsupported font format: $path');
    }
    if (role == 'video' && !const {'mp4', 'webm'}.contains(extension)) {
      throw CustomThemeValidationException('Unsupported video format: $path');
    }
    var valid = false;
    if (extension == 'png') {
      valid = bytes.length >= 8 &&
          bytes[0] == 0x89 &&
          bytes[1] == 0x50 &&
          bytes[2] == 0x4e &&
          bytes[3] == 0x47 &&
          bytes[4] == 0x0d &&
          bytes[5] == 0x0a &&
          bytes[6] == 0x1a &&
          bytes[7] == 0x0a;
    } else if (extension == 'jpg' || extension == 'jpeg') {
      valid = bytes.length >= 3 &&
          bytes[0] == 0xff &&
          bytes[1] == 0xd8 &&
          bytes[2] == 0xff;
    } else if (extension == 'webp') {
      valid = bytes.length >= 12 &&
          bytes[0] == 0x52 &&
          bytes[1] == 0x49 &&
          bytes[2] == 0x46 &&
          bytes[3] == 0x46 &&
          bytes[8] == 0x57 &&
          bytes[9] == 0x45 &&
          bytes[10] == 0x42 &&
          bytes[11] == 0x50;
    } else if (extension == 'ttf' || extension == 'otf') {
      valid = bytes.length >= 4 &&
          ((bytes[0] == 0 && bytes[1] == 1 && bytes[2] == 0 && bytes[3] == 0) ||
              (bytes[0] == 0x4f &&
                  bytes[1] == 0x54 &&
                  bytes[2] == 0x54 &&
                  bytes[3] == 0x4f));
    } else if (extension == 'mp4') {
      // ISO base media: 'ftyp' box must be the first box.
      valid = bytes.length >= 12 &&
          bytes[4] == 0x66 &&
          bytes[5] == 0x74 &&
          bytes[6] == 0x79 &&
          bytes[7] == 0x70;
    } else if (extension == 'webm') {
      // Matroska/WebM: EBML magic 0x1A45DFA3.
      valid = bytes.length >= 4 &&
          bytes[0] == 0x1a &&
          bytes[1] == 0x45 &&
          bytes[2] == 0xdf &&
          bytes[3] == 0xa3;
    }
    if (!valid) {
      throw CustomThemeValidationException('Invalid asset signature: $path');
    }
  }

  /// Encodes a Theme Studio spec (schema v2) as a self-contained package.
  ///
  /// Layout: manifest.json (metadata + asset list), theme.json (ThemeSpec),
  /// optional preview.png and every referenced asset at its declared path.
  static List<int> encodeSpec({
    required ThemeSpec spec,
    required Map<String, List<int>> assets,
    List<int>? previewPng,
  }) {
    final manifest = <String, Object?>{
      'format': themeSpecFormat,
      'schemaVersion': themeSpecSchemaVersion,
      'id': spec.id,
      'name': spec.name,
      'author': spec.author,
      'description': spec.description,
      'version': spec.version,
      'assets': assets.keys
          .map((path) => <String, Object?>{
                'path': path,
                'size': assets[path]!.length,
                'sha256': cryptoSha256(assets[path]!),
              })
          .toList(growable: false),
    };
    final themeJson = utf8.encode(jsonEncode(spec.toManifest()));
    final manifestJson = utf8.encode(jsonEncode(manifest));
    if (themeJson.length > maxManifestBytes ||
        manifestJson.length > maxManifestBytes) {
      throw const CustomThemeValidationException('Manifest is too large.');
    }
    final archive = Archive();
    archive.add(ArchiveFile.bytes(manifestPath, manifestJson));
    archive.add(ArchiveFile.bytes('theme.json', themeJson));
    var total = manifestJson.length + themeJson.length;
    if (previewPng != null) {
      total += previewPng.length;
      archive.add(ArchiveFile.bytes('preview.png', previewPng));
    }
    for (final entry in assets.entries) {
      _safePath(entry.key);
      if (entry.value.length > maxAssetBytes) {
        throw CustomThemeValidationException(
            'Asset is too large: ${entry.key}');
      }
      total += entry.value.length;
      archive.add(ArchiveFile.bytes(entry.key, entry.value));
    }
    if (total > maxUncompressedBytes) {
      throw const CustomThemeValidationException(
          'Theme package exceeds the uncompressed size limit.');
    }
    final bytes = ZipEncoder().encode(archive);
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    // Export only packages that also pass the strict import validation.
    decodeSpec(bytes);
    return Uint8List.fromList(bytes);
  }

  /// Decodes a package into a ThemeSpec. Accepts schema v2 packages and
  /// migrates legacy v1 packages (CustomTheme) into the spec model.
  static ThemeSpec decodeSpec(List<int> bytes) {
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.length > maxSpecEntries) {
      throw const CustomThemeValidationException('Too many package entries.');
    }
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) {
        throw CustomThemeValidationException(
            'Directories and links are not allowed: ${entry.name}');
      }
      _safePath(entry.name);
      final key = entry.name.toLowerCase();
      if (entries.containsKey(key)) {
        throw CustomThemeValidationException(
            'Duplicate case-insensitive entry: ${entry.name}');
      }
      if (entry.size < 0 || entry.size > maxAssetBytes) {
        throw CustomThemeValidationException(
            'Asset is too large: ${entry.name}');
      }
      total += entry.size;
      if (total > maxUncompressedBytes) {
        throw const CustomThemeValidationException(
            'Theme package exceeds the uncompressed size limit.');
      }
      entries[key] = entry;
    }
    final manifestEntry = entries[manifestPath];
    if (manifestEntry == null) {
      throw const CustomThemeValidationException('manifest.json is missing.');
    }
    if (manifestEntry.size > maxManifestBytes) {
      throw const CustomThemeValidationException('Manifest is too large.');
    }
    final manifest =
        _map(jsonDecode(utf8.decode(_read(manifestEntry))), 'manifest');
    if (manifest['format'] != themeSpecFormat) {
      throw const CustomThemeValidationException('Unsupported theme format.');
    }
    final schemaVersion = _integer(manifest['schemaVersion'], 'schemaVersion');
    if (schemaVersion == 2) {
      final themeEntry = entries['theme.json'];
      if (themeEntry == null) {
        throw const CustomThemeValidationException('theme.json is missing.');
      }
      if (themeEntry.size > maxManifestBytes) {
        throw const CustomThemeValidationException('theme.json is too large.');
      }
      final ThemeSpec spec;
      try {
        spec =
            ThemeSpec.fromManifest(jsonDecode(utf8.decode(_read(themeEntry))));
      } on ThemeSpecValidationException catch (error) {
        throw CustomThemeValidationException(error.message);
      }
      _validateSpecManifest(spec, manifest);
      _validateSpecAssets(spec, manifest, entries);
      return spec;
    }
    if (schemaVersion == 1) {
      final legacy = decode(bytes);
      return migrateCustomTheme(legacy);
    }
    throw CustomThemeValidationException(
        'Unsupported schema version: ${schemaVersion.toString()}');
  }

  /// Maps a schema v1 [CustomTheme] into the Theme Studio spec model.
  static ThemeSpec migrateCustomTheme(CustomTheme theme) {
    final typography = <TypographyRole, TextStyleSpec>{};
    CustomThemeFont? roleFont(CustomThemeFont font) =>
        font.asset == null ? null : font;
    final body = roleFont(theme.fonts.body);
    if (body != null) {
      typography[TypographyRole.app] = TextStyleSpec(
        fontAssetId: body.asset,
      );
    }
    final display = roleFont(theme.fonts.display);
    if (display != null) {
      typography[TypographyRole.title] = TextStyleSpec(
        fontAssetId: display.asset,
      );
    }
    final timer = roleFont(theme.fonts.timer);
    if (timer != null) {
      typography[TypographyRole.timer] = TextStyleSpec(
        fontAssetId: timer.asset,
      );
    }
    final wallpaper = theme.background.kind == CustomThemeBackgroundKind.image
        ? ThemeWallpaper(
            kind: 'image',
            assetId: theme.background.asset,
          )
        : theme.background.kind == CustomThemeBackgroundKind.video
            ? ThemeWallpaper(
                kind: 'video',
                assetId: theme.background.asset,
              )
            : ThemeWallpaper(
                kind: 'color',
                color: customPaletteToManifest(theme.palette)['background']
                    as String?,
              );
    final navTransparent =
        theme.navigation == CustomThemeNavigation.transparent;
    return ThemeSpec(
      id: theme.id,
      name: theme.name,
      author: theme.author,
      description: '',
      version: 1,
      basePresetId: theme.palette.id,
      palette: (customPaletteToManifest(theme.palette)..remove('brightness'))
          .map((key, value) => MapEntry(key, value! as String)),
      paletteBrightness: theme.palette.brightness.name,
      typography: typography,
      wallpaper: wallpaper,
      surfaces: navTransparent
          ? const <String, ThemeSurface>{
              ThemeSurfaceIds.navigationBar: ThemeSurface(
                style: SurfaceStyle.transparent,
              ),
            }
          : const <String, ThemeSurface>{},
      overrides: const <String, Map<String, Object>>{},
      screenOverrides: const <String, Map<String, Map<String, Object>>>{},
      sourceSchemaVersion: 1,
    );
  }

  /// Builds the starting draft for the Studio from a palette: full palette,
  /// default surfaces (solid shell), color wallpaper and empty typography.
  static ThemeSpec initialSpecFromPalette(
    DeskyThemePalette palette, {
    String name = 'Novo tema',
    String author = 'Voce',
  }) {
    String hex(Color c) =>
        '#${c.value.toRadixString(16).padLeft(8, '0').substring(2).toUpperCase()}';
    final id = const Uuid().v4();
    return ThemeSpec(
      id: id,
      name: name,
      author: author,
      description: '',
      version: 1,
      basePresetId: palette.id,
      palette: <String, String>{
        'background': hex(palette.background),
        'surface': hex(palette.surface),
        'surfaceLight': hex(palette.surfaceLight),
        'card': hex(palette.card),
        'border': hex(palette.border),
        'primary': hex(palette.primary),
        'primaryDark': hex(palette.primaryDark),
        'primaryLight': hex(palette.primaryLight),
        'accent': hex(palette.accent),
        'accentDark': hex(palette.accentDark),
        'outline': hex(palette.outline),
        'textPrimary': hex(palette.textPrimary),
        'textSecondary': hex(palette.textSecondary),
        'textMuted': hex(palette.textMuted),
        'heatmapL1': hex(palette.heatmapL1),
        'heatmapL2': hex(palette.heatmapL2),
        'heatmapL3': hex(palette.heatmapL3),
        'heatmapL4': hex(palette.heatmapL4),
      },
      typography: const <TypographyRole, TextStyleSpec>{},
      wallpaper: ThemeWallpaper(
        kind: 'color',
        color: hex(palette.background),
      ),
      surfaces: const <String, ThemeSurface>{},
      overrides: const <String, Map<String, Object>>{},
      screenOverrides: const <String, Map<String, Map<String, Object>>>{},
    );
  }

  /// Bridges a ThemeSpec back into the legacy pipeline (palette, fonts,
  /// background, navigation) so installed v2 themes keep rendering through
  /// the existing activeCustomThemeProvider until the renderer migrates.
  static CustomTheme customThemeFromSpec(
    ThemeSpec spec, {
    Map<String, List<int>> assetBytes = const <String, List<int>>{},
  }) {
    final background = spec.wallpaper.kind == 'image'
        ? CustomThemeBackground.image(spec.wallpaper.assetId!)
        : spec.wallpaper.kind == 'video'
            ? CustomThemeBackground.video(spec.wallpaper.assetId!)
            : const CustomThemeBackground.preset('theme');
    final navTransparent =
        spec.surfaces[ThemeSurfaceIds.navigationBar]?.style ==
            SurfaceStyle.transparent;
    final assets = <CustomThemeAsset>[];
    final addedAssets = <String>{};
    void addAsset(String? assetId) {
      if (assetId == null) return;
      final key = assetId.toLowerCase();
      if (!addedAssets.add(key)) return;
      final bytes = assetBytes[assetId] ?? const <int>[];
      assets.add(CustomThemeAsset(path: assetId, bytes: bytes));
    }

    addAsset(spec.typography[TypographyRole.app]?.fontAssetId);
    addAsset(spec.typography[TypographyRole.title]?.fontAssetId);
    addAsset(spec.typography[TypographyRole.timer]?.fontAssetId);
    addAsset(spec.wallpaper.assetId);

    return CustomTheme.create(
      id: spec.id,
      name: spec.name,
      author: spec.author,
      palette: _paletteFromSpec(spec),
      fonts: CustomThemeFonts(
        body: spec.typography[TypographyRole.app]?.fontAssetId == null
            ? const CustomThemeFont(family: 'Body')
            : CustomThemeFont(
                family: 'App',
                asset: spec.typography[TypographyRole.app]!.fontAssetId,
              ),
        display: spec.typography[TypographyRole.title]?.fontAssetId == null
            ? const CustomThemeFont(family: 'Display')
            : CustomThemeFont(
                family: 'Display',
                asset: spec.typography[TypographyRole.title]!.fontAssetId,
              ),
        timer: spec.typography[TypographyRole.timer]?.fontAssetId == null
            ? const CustomThemeFont(family: 'Timer')
            : CustomThemeFont(
                family: 'Timer',
                asset: spec.typography[TypographyRole.timer]!.fontAssetId,
              ),
      ),
      background: background,
      navigation: navTransparent
          ? CustomThemeNavigation.transparent
          : CustomThemeNavigation.solid,
      assets: assets,
    );
  }

  /// Rebuilds a DeskyThemePalette from the spec's palette map, using the
  /// stored brightness when present and the background luminance otherwise.
  static DeskyThemePalette _paletteFromSpec(ThemeSpec spec) {
    final colors = <String, Color>{
      for (final entry in spec.palette.entries)
        entry.key: _specColor(entry.value),
    };
    final background = colors['background'] ?? const Color(0xFF000000);
    final brightness = spec.effectivePaletteBrightness == 'light'
        ? Brightness.light
        : Brightness.dark;
    return DeskyThemePalette(
      id: spec.basePresetId == 'custom' ? spec.id : spec.basePresetId,
      nameKey: 'studio_custom',
      brightness: brightness,
      background: colors['background'] ?? background,
      surface: colors['surface'] ?? background,
      surfaceLight: colors['surfaceLight'] ?? background,
      card: colors['card'] ?? background,
      border: colors['border'] ?? background,
      primary: colors['primary'] ?? background,
      primaryDark: colors['primaryDark'] ?? background,
      primaryLight: colors['primaryLight'] ?? background,
      accent: colors['accent'] ?? background,
      accentDark: colors['accentDark'] ?? background,
      outline: colors['outline'] ?? background,
      textPrimary: colors['textPrimary'] ?? background,
      textSecondary: colors['textSecondary'] ?? background,
      textMuted: colors['textMuted'] ?? background,
      heatmapL1: colors['heatmapL1'] ?? background,
      heatmapL2: colors['heatmapL2'] ?? background,
      heatmapL3: colors['heatmapL3'] ?? background,
      heatmapL4: colors['heatmapL4'] ?? background,
    );
  }

  static Color _specColor(String hex) {
    final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(hex.trim());
    if (match == null) return const Color(0xFF000000);
    return Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
  }

  static void _validateSpecManifest(
      ThemeSpec spec, Map<String, dynamic> manifest) {
    final metadata = <String, Object?>{
      'id': spec.id,
      'name': spec.name,
      'author': spec.author,
      'description': spec.description,
      'version': spec.version,
    };
    for (final entry in metadata.entries) {
      if (manifest[entry.key] != entry.value) {
        throw CustomThemeValidationException(
            'Manifest metadata mismatch: ${entry.key}');
      }
    }
  }

  /// Validates the manifest, every direct and per-screen reference, and the
  /// absence of undeclared or unreferenced payloads before returning a spec.
  static void _validateSpecAssets(
    ThemeSpec spec,
    Map<String, dynamic> manifest,
    Map<String, ArchiveFile> entries,
  ) {
    final references = <String, String>{};
    void addReference(String? assetId, String role, String missingMessage) {
      if (assetId == null) {
        throw CustomThemeValidationException(missingMessage);
      }
      final key = assetId.toLowerCase();
      final previousRole = references[key];
      if (previousRole != null && previousRole != role) {
        throw CustomThemeValidationException(
            'Asset has conflicting roles: $assetId');
      }
      references[key] = role;
    }

    for (final role in spec.typography.values) {
      final assetId = role.fontAssetId;
      if (assetId != null) addReference(assetId, 'font', 'Font asset missing.');
    }

    void addWallpaperReferences(ThemeWallpaper wallpaper) {
      if (wallpaper.kind == 'image') {
        addReference(
            wallpaper.assetId, 'image', 'Wallpaper image asset is missing.');
      } else if (wallpaper.kind == 'video') {
        addReference(
            wallpaper.assetId, 'video', 'Wallpaper video asset is missing.');
      } else if (wallpaper.assetId != null) {
        throw const CustomThemeValidationException(
            'Color wallpaper must not reference an asset.');
      }
      for (final scoped in wallpaper.perScreen.values) {
        addWallpaperReferences(scoped);
      }
    }

    addWallpaperReferences(spec.wallpaper);

    final declarations = <String, _SpecAssetDeclaration>{};
    for (final raw in _list(manifest['assets'], 'assets')) {
      final item = _map(raw, 'asset');
      final path = _safePath(_text(item['path'], 'asset.path'));
      if (!path.startsWith('assets/')) {
        throw CustomThemeValidationException('Unsafe asset path: $path');
      }
      final size = _integer(item['size'], 'asset.size');
      if (size <= 0 || size > maxAssetBytes) {
        throw CustomThemeValidationException('Invalid asset size: $path');
      }
      final hash = _text(item['sha256'], 'asset.sha256');
      if (!RegExp(r'^[0-9a-f]{64}$').hasMatch(hash)) {
        throw const CustomThemeValidationException('Invalid asset SHA-256.');
      }
      final key = path.toLowerCase();
      if (declarations.containsKey(key)) {
        throw CustomThemeValidationException(
            'Duplicate case-insensitive asset path: $path');
      }
      declarations[key] =
          _SpecAssetDeclaration(path: path, size: size, sha256: hash);
    }

    if (declarations.length != references.length ||
        !declarations.keys.every(references.containsKey)) {
      throw const CustomThemeValidationException(
          'Manifest assets must exactly match spec references.');
    }

    final preview = entries['preview.png'];
    final expectedEntryCount =
        references.length + 2 + (preview == null ? 0 : 1);
    if (entries.length != expectedEntryCount) {
      throw const CustomThemeValidationException(
          'Package contains missing or orphaned entries.');
    }
    for (final key in entries.keys) {
      if (key != manifestPath && key != 'theme.json' && key != 'preview.png') {
        if (!declarations.containsKey(key)) {
          throw CustomThemeValidationException('Orphaned asset: $key');
        }
      }
    }

    for (final reference in references.entries) {
      final key = reference.key;
      final role = reference.value;
      final declaration = declarations[key]!;
      final entry = entries[key];
      if (entry == null) {
        throw CustomThemeValidationException('Missing asset: $key');
      }
      _validateRoleSize(key, role, entry.size);
      if (entry.size != declaration.size) {
        throw CustomThemeValidationException('Asset size mismatch: $key');
      }
      final bytes = _read(entry);
      if (bytes.length != declaration.size) {
        throw CustomThemeValidationException('Asset size mismatch: $key');
      }
      if (cryptoSha256(bytes) != declaration.sha256) {
        throw CustomThemeValidationException('Asset hash mismatch: $key');
      }
      _validateMagic(key, role, bytes);
    }

    if (preview != null) {
      _validateRoleSize('preview.png', 'image', preview.size);
      _validateMagic('preview.png', 'image', _read(preview));
    }
  }

  /// Encodes and signs a portable v3 package with the installation identity.
  static Future<Uint8List> encodeSignedSpec({
    required ThemeSpec spec,
    required Map<String, List<int>> assets,
    required ThemeSigningService signingService,
    List<int>? previewPng,
  }) async {
    final normalized = ThemeSpec.fromManifest(
      jsonDecode(jsonEncode(spec.toManifest())),
    );
    final themeJson = utf8.encode(jsonEncode(normalized.toManifest()));
    if (themeJson.length > maxThemeBytes) {
      throw const CustomThemeValidationException('theme.json is too large.');
    }

    final sortedAssets = assets.entries.toList(growable: false)
      ..sort((a, b) => a.key.toLowerCase().compareTo(b.key.toLowerCase()));
    final folded = <String>{};
    final declarations = <Map<String, Object?>>[];
    var total = themeJson.length;
    for (final entry in sortedAssets) {
      final path = _safePath(entry.key);
      if (!path.startsWith('assets/') ||
          !folded.add(path.toLowerCase()) ||
          entry.value.isEmpty ||
          entry.value.length > maxAssetBytes) {
        throw CustomThemeValidationException('Invalid asset: $path');
      }
      total += entry.value.length;
      declarations.add(_payloadDeclaration(path, entry.value));
    }
    final manifest = <String, Object?>{
      'format': themeSpecFormat,
      'schemaVersion': signedPackageSchemaVersion,
      'id': normalized.id,
      'name': normalized.name,
      'author': normalized.author,
      'description': normalized.description,
      'version': normalized.version,
      'theme': _payloadDeclaration('theme.json', themeJson),
      'assets': declarations,
      if (previewPng != null)
        'preview': _payloadDeclaration('preview.png', previewPng),
    };
    final manifestJson = utf8.encode(jsonEncode(manifest));
    if (manifestJson.length > maxManifestBytes) {
      throw const CustomThemeValidationException('Manifest is too large.');
    }
    final signature = await signingService.sign(
      themeSignedMessage(manifestJson),
    );
    final signatureJson = utf8.encode(
      jsonEncode(<String, Object?>{
        'format': 'desky.theme.signature',
        'schemaVersion': 1,
        'algorithm': themeSignatureAlgorithm,
        'keyId': signature.keyId,
        'publicKey': signature.publicKeyBase64,
        'signature': signature.signatureBase64,
      }),
    );
    if (signatureJson.length > maxSignatureBytes) {
      throw const CustomThemeValidationException('Signature is too large.');
    }
    total += manifestJson.length + signatureJson.length;
    if (previewPng != null) total += previewPng.length;
    if (total > maxUncompressedBytes) {
      throw const CustomThemeValidationException(
        'Theme package exceeds the uncompressed size limit.',
      );
    }

    final archive = Archive()
      ..add(ArchiveFile.bytes(manifestPath, manifestJson))
      ..add(ArchiveFile.bytes('theme.json', themeJson))
      ..add(ArchiveFile.bytes(signaturePath, signatureJson));
    if (previewPng != null) {
      archive.add(ArchiveFile.bytes('preview.png', previewPng));
    }
    for (final entry in sortedAssets) {
      archive.add(ArchiveFile.bytes(entry.key, entry.value));
    }
    final bytes = ZipEncoder().encode(archive);
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    await decodeSignedSpec(bytes, signingService: signingService);
    return Uint8List.fromList(bytes);
  }

  /// Verifies signature, signer trust and every payload before returning bytes.
  static Future<DecodedDkyPackage> decodeSignedSpec(
    List<int> bytes, {
    required ThemeSigningService signingService,
    bool requireTrusted = true,
  }) async {
    if (bytes.length > maxPackageBytes) {
      throw const CustomThemeValidationException('Theme package is too large.');
    }
    final archive = ZipDecoder().decodeBytes(bytes);
    if (archive.length > maxSpecEntries) {
      throw const CustomThemeValidationException('Too many package entries.');
    }
    final entries = <String, ArchiveFile>{};
    var total = 0;
    for (final entry in archive) {
      if (!entry.isFile || entry.isSymbolicLink) {
        throw CustomThemeValidationException(
          'Directories and links are not allowed: ${entry.name}',
        );
      }
      _safePath(entry.name);
      final key = entry.name.toLowerCase();
      if (entries.containsKey(key) ||
          entry.size < 0 ||
          entry.size > maxAssetBytes) {
        throw CustomThemeValidationException('Invalid package entry: $key');
      }
      total += entry.size;
      if (total > maxUncompressedBytes) {
        throw const CustomThemeValidationException(
          'Theme package exceeds the uncompressed size limit.',
        );
      }
      entries[key] = entry;
    }

    final manifestEntry = entries[manifestPath];
    final signatureEntry = entries[signaturePath];
    final themeEntry = entries['theme.json'];
    if (manifestEntry == null || signatureEntry == null || themeEntry == null) {
      throw const CustomThemeValidationException(
        'Signed theme package is incomplete.',
      );
    }
    if (manifestEntry.size > maxManifestBytes ||
        signatureEntry.size > maxSignatureBytes ||
        themeEntry.size > maxThemeBytes) {
      throw const CustomThemeValidationException(
        'Signed theme metadata is too large.',
      );
    }
    final manifestBytes = _read(manifestEntry);
    final manifest = _map(
      jsonDecode(utf8.decode(manifestBytes)),
      'manifest',
    );
    if (manifest['format'] != themeSpecFormat ||
        _integer(manifest['schemaVersion'], 'schemaVersion') !=
            signedPackageSchemaVersion) {
      throw const CustomThemeValidationException(
        'Unsigned or unsupported theme package.',
      );
    }
    final signature = _parsePackageSignature(signatureEntry);
    final valid = await signingService.verify(
      themeSignedMessage(manifestBytes),
      signature,
    );
    if (!valid) {
      throw const CustomThemeValidationException(
        'Theme signature does not match its payload.',
      );
    }

    final themeBytes = _read(themeEntry);
    _verifyPayloadDeclaration(themeBytes, manifest['theme'], 'theme.json');
    final ThemeSpec spec;
    try {
      spec = ThemeSpec.fromManifest(jsonDecode(utf8.decode(themeBytes)));
    } on ThemeSpecValidationException catch (error) {
      throw CustomThemeValidationException(error.message);
    }
    _validateSpecManifest(spec, manifest);
    if (requireTrusted && !await signingService.isTrusted(signature)) {
      throw UntrustedThemeSignerException(signature);
    }

    final payloadEntries = Map<String, ArchiveFile>.of(entries)
      ..remove(signaturePath);
    final unsignedManifest = <String, Object?>{
      'format': themeSpecFormat,
      'schemaVersion': themeSpecSchemaVersion,
      'id': manifest['id'],
      'name': manifest['name'],
      'author': manifest['author'],
      'description': manifest['description'],
      'version': manifest['version'],
      'assets': manifest['assets'],
    };
    _validateSpecAssets(spec, unsignedManifest, payloadEntries);

    final previewEntry = entries['preview.png'];
    if (previewEntry != null) {
      final previewBytes = _read(previewEntry);
      _verifyPayloadDeclaration(
        previewBytes,
        manifest['preview'],
        'preview.png',
      );
    } else if (manifest.containsKey('preview')) {
      throw const CustomThemeValidationException('preview.png is missing.');
    }

    final resources = <String, List<int>>{};
    for (final raw in _list(manifest['assets'], 'assets')) {
      final path = _safePath(_text(_map(raw, 'asset')['path'], 'asset.path'));
      resources[path] =
          List<int>.unmodifiable(_read(entries[path.toLowerCase()]!));
    }
    return DecodedDkyPackage(
      spec: spec,
      assets: Map<String, List<int>>.unmodifiable(resources),
      previewPng: previewEntry == null
          ? null
          : List<int>.unmodifiable(_read(previewEntry)),
      signature: signature,
    );
  }

  static Map<String, Object?> _payloadDeclaration(
    String path,
    List<int> bytes,
  ) =>
      <String, Object?>{
        'path': path,
        'size': bytes.length,
        'sha256': cryptoSha256(bytes),
      };

  static void _verifyPayloadDeclaration(
    List<int> bytes,
    Object? rawDeclaration,
    String expectedPath,
  ) {
    final declaration = _map(rawDeclaration, expectedPath);
    if (_text(declaration['path'], '$expectedPath.path') != expectedPath ||
        _integer(declaration['size'], '$expectedPath.size') != bytes.length ||
        _text(declaration['sha256'], '$expectedPath.sha256') !=
            cryptoSha256(bytes)) {
      throw CustomThemeValidationException(
        'Signed payload mismatch: $expectedPath',
      );
    }
  }

  static ThemePackageSignature _parsePackageSignature(ArchiveFile entry) {
    try {
      final map = _map(
        jsonDecode(utf8.decode(_read(entry))),
        'signature',
      );
      if (map['format'] != 'desky.theme.signature' ||
          _integer(map['schemaVersion'], 'signature.schemaVersion') != 1 ||
          _text(map['algorithm'], 'signature.algorithm') !=
              themeSignatureAlgorithm) {
        throw const CustomThemeValidationException(
          'Unsupported theme signature.',
        );
      }
      final signature = ThemePackageSignature(
        publicKey: base64Decode(_text(map['publicKey'], 'signature.publicKey')),
        signatureBytes:
            base64Decode(_text(map['signature'], 'signature.signature')),
      );
      if (_text(map['keyId'], 'signature.keyId') != signature.keyId) {
        throw const CustomThemeValidationException(
          'Theme signer key ID mismatch.',
        );
      }
      return signature;
    } on FormatException {
      throw const CustomThemeValidationException('Invalid theme signature.');
    } on ArgumentError {
      throw const CustomThemeValidationException('Invalid theme signature.');
    }
  }

  static void _validateRoleSize(String path, String role, int size) {
    final limit = role == 'video' ? 50 * 1024 * 1024 : 20 * 1024 * 1024;
    if (size <= 0 || size > limit) {
      throw CustomThemeValidationException('Invalid $role size: $path');
    }
  }
}

class DecodedDkyPackage {
  const DecodedDkyPackage({
    required this.spec,
    required this.assets,
    required this.previewPng,
    required this.signature,
  });

  final ThemeSpec spec;
  final Map<String, List<int>> assets;
  final List<int>? previewPng;
  final ThemePackageSignature signature;
}

class UntrustedThemeSignerException extends CustomThemeValidationException {
  UntrustedThemeSignerException(this.signature)
      : super('Theme signer is not trusted: ${signature.keyId}');

  final ThemePackageSignature signature;
}

class _SpecAssetDeclaration {
  const _SpecAssetDeclaration({
    required this.path,
    required this.size,
    required this.sha256,
  });

  final String path;
  final int size;
  final String sha256;
}
