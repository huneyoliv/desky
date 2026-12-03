import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:uuid/uuid.dart';
import 'package:flutter/material.dart';

import 'custom_theme.dart';
import 'theme_palette.dart';
import 'theme_spec.dart';

/// Strict reader/writer for self-contained Desky theme packages.
class DkyCodec {
  static const int maxPackageBytes = 80 * 1024 * 1024;
  static const int maxUncompressedBytes = 75 * 1024 * 1024;
  static const int maxManifestBytes = 64 * 1024;
  static const int maxAssetBytes = 50 * 1024 * 1024;
  static const int maxEntries = 8;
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
    if (archive.length > maxEntries + 1) {
      throw const CustomThemeValidationException('Too many package entries.');
    }
    final entries = <String, ArchiveFile>{};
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
      entries[key] = entry;
    }
    final manifestEntry = entries[manifestPath];
    if (manifestEntry == null) {
      throw const CustomThemeValidationException('manifest.json is missing.');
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
      final spec =
          ThemeSpec.fromManifest(jsonDecode(utf8.decode(_read(themeEntry))));
      _validateSpecAssets(spec, entries);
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
    void addAsset(String? assetId) {
      if (assetId == null) return;
      final bytes = assetBytes[assetId] ?? const <int>[];
      assets.add(CustomThemeAsset(path: assetId, bytes: bytes));
    }

    addAsset(spec.typography[TypographyRole.app]?.fontAssetId);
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
        display: const CustomThemeFont(family: 'Display'),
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

  /// Rebuilds a DeskyThemePalette from the spec's palette map, deriving
  /// brightness from the background luminance.
  static DeskyThemePalette _paletteFromSpec(ThemeSpec spec) {
    final colors = <String, Color>{
      for (final entry in spec.palette.entries)
        entry.key: _specColor(entry.value),
    };
    final background = colors['background'] ?? const Color(0xFF000000);
    final luminance = 0.299 * background.red +
        0.587 * background.green +
        0.114 * background.blue;
    final brightness = luminance > 160 ? Brightness.light : Brightness.dark;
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

  /// Validates that every asset referenced by the spec exists in the
  /// package with a coherent signature and size.
  static void _validateSpecAssets(
      ThemeSpec spec, Map<String, ArchiveFile> entries) {
    final references = <String, String>{};
    for (final role in spec.typography.values) {
      final assetId = role.fontAssetId;
      if (assetId != null) references[assetId.toLowerCase()] = 'font';
    }
    final wallpaper = spec.wallpaper;
    if (wallpaper.kind == 'image') {
      final assetId = wallpaper.assetId;
      if (assetId == null) {
        throw const CustomThemeValidationException(
            'Wallpaper image asset is missing.');
      }
      references[assetId.toLowerCase()] = 'image';
    }
    if (wallpaper.kind == 'video') {
      final assetId = wallpaper.assetId;
      if (assetId == null) {
        throw const CustomThemeValidationException(
            'Wallpaper video asset is missing.');
      }
      references[assetId.toLowerCase()] = 'video';
    }
    for (final reference in references.entries) {
      final entry = entries[reference.key];
      if (entry == null) {
        throw CustomThemeValidationException('Missing asset: ${reference.key}');
      }
      final bytes = _read(entry);
      if (bytes.length > maxAssetBytes) {
        throw CustomThemeValidationException(
            'Asset is too large: ${reference.key}');
      }
      _validateMagic(reference.key, reference.value, bytes);
    }
  }
}
