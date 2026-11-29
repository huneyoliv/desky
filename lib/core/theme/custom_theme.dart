import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import 'theme_palette.dart';

const String dkyThemeFormat = 'desky.theme';
const int dkyThemeSchemaVersion = 1;
const String _dkyUuidNamespace = '6ba7b811-9dad-11d1-80b4-00c04fd430c8';

final RegExp _uuidPattern = RegExp(
  r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-'
  r'[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$',
);
final RegExp _unsafeTextPattern = RegExp(
  r'[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e'
  r'\u2060-\u206f\ufeff]',
);

class CustomThemeValidationException implements Exception {
  const CustomThemeValidationException(this.message);

  final String message;

  @override
  String toString() => 'CustomThemeValidationException: $message';
}

@immutable
class CustomThemeAsset {
  factory CustomThemeAsset({
    required String path,
    required List<int> bytes,
  }) {
    final ownedBytes = List<int>.unmodifiable(bytes);
    return CustomThemeAsset._(
      path: path,
      bytes: ownedBytes,
      sha256: cryptoSha256(ownedBytes),
    );
  }

  const CustomThemeAsset._({
    required this.path,
    required this.bytes,
    required this.sha256,
  });

  final String path;
  final List<int> bytes;
  final String sha256;

  int get size => bytes.length;

  Map<String, Object> toManifest() => <String, Object>{
        'path': path,
        'size': size,
        'sha256': sha256,
      };
}

@immutable
class CustomThemeFont {
  const CustomThemeFont({required this.family, this.asset});

  final String family;
  final String? asset;

  Map<String, Object?> toManifest() => <String, Object?>{
        'family': family,
        if (asset != null) 'asset': asset,
      };
}

@immutable
class CustomThemeFonts {
  const CustomThemeFonts({
    required this.body,
    required this.display,
    required this.timer,
  });

  final CustomThemeFont body;
  final CustomThemeFont display;
  final CustomThemeFont timer;

  Map<String, Object?> toManifest() => <String, Object?>{
        'body': body.toManifest(),
        'display': display.toManifest(),
        'timer': timer.toManifest(),
      };
}

enum CustomThemeBackgroundKind { preset, image, video }

@immutable
class CustomThemeBackground {
  const CustomThemeBackground({
    required this.kind,
    this.value,
    this.asset,
  });

  const CustomThemeBackground.preset(String value)
      : this(kind: CustomThemeBackgroundKind.preset, value: value);

  const CustomThemeBackground.image(String asset)
      : this(kind: CustomThemeBackgroundKind.image, asset: asset);

  const CustomThemeBackground.video(String asset)
      : this(kind: CustomThemeBackgroundKind.video, asset: asset);

  final CustomThemeBackgroundKind kind;
  final String? value;
  final String? asset;

  Map<String, Object?> toManifest() => <String, Object?>{
        'kind': kind.name,
        if (value != null) 'value': value,
        if (asset != null) 'asset': asset,
      };
}

enum CustomThemeNavigation { solid, transparent }

@immutable
class CustomTheme {
  factory CustomTheme.create({
    String? id,
    required String name,
    required String author,
    required DeskyThemePalette palette,
    required CustomThemeFonts fonts,
    required CustomThemeBackground background,
    required CustomThemeNavigation navigation,
    Iterable<CustomThemeAsset> assets = const <CustomThemeAsset>[],
  }) {
    final cleanName = _sanitizeText(name, 'name');
    final cleanAuthor = _sanitizeText(author, 'author');
    final cleanFonts = CustomThemeFonts(
      body: _sanitizeFont(fonts.body),
      display: _sanitizeFont(fonts.display),
      timer: _sanitizeFont(fonts.timer),
    );
    final assetMap = _ownedAssetMap(assets);
    final content = _contentManifest(
      name: cleanName,
      author: cleanAuthor,
      palette: palette,
      fonts: cleanFonts,
      background: background,
      navigation: navigation,
      assets: assetMap.values,
    );
    final contentHash = cryptoSha256(utf8.encode(jsonEncode(content)));
    final resolvedId = id == null
        ? const Uuid().v5(_dkyUuidNamespace, contentHash)
        : _normalizeId(id);
    return CustomTheme._(
      id: resolvedId,
      name: cleanName,
      author: cleanAuthor,
      palette: _copyPalette(palette, resolvedId, cleanName),
      fonts: cleanFonts,
      background: background,
      navigation: navigation,
      assets: assetMap,
      contentHash: contentHash,
    );
  }

  const CustomTheme._({
    required this.id,
    required this.name,
    required this.author,
    required this.palette,
    required this.fonts,
    required this.background,
    required this.navigation,
    required this.assets,
    required this.contentHash,
  });

  final String id;
  final String name;
  final String author;
  final DeskyThemePalette palette;
  final CustomThemeFonts fonts;
  final CustomThemeBackground background;
  final CustomThemeNavigation navigation;
  final Map<String, CustomThemeAsset> assets;

  /// SHA-256 of the canonical semantic content, excluding [id].
  final String contentHash;

  CustomTheme withId(String newId) => CustomTheme.create(
        id: newId,
        name: name,
        author: author,
        palette: palette,
        fonts: fonts,
        background: background,
        navigation: navigation,
        assets: assets.values,
      );

  Map<String, Object?> toManifest() => <String, Object?>{
        'format': dkyThemeFormat,
        'schemaVersion': dkyThemeSchemaVersion,
        'id': id,
        'name': name,
        'author': author,
        'palette': customPaletteToManifest(palette),
        'fonts': fonts.toManifest(),
        'background': background.toManifest(),
        'navigation': navigation.name,
        'assets': assets.values
            .map((CustomThemeAsset asset) => asset.toManifest())
            .toList(growable: false),
      };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CustomTheme &&
          other.id == id &&
          other.contentHash == contentHash;

  @override
  int get hashCode => Object.hash(id, contentHash);
}

Map<String, CustomThemeAsset> _ownedAssetMap(
  Iterable<CustomThemeAsset> assets,
) {
  final sorted = assets.toList(growable: false)
    ..sort((a, b) => a.path.compareTo(b.path));
  final folded = <String>{};
  for (final asset in sorted) {
    if (!folded.add(asset.path.toLowerCase())) {
      throw CustomThemeValidationException(
        'Duplicate case-insensitive asset path: ${asset.path}',
      );
    }
  }
  return Map<String, CustomThemeAsset>.unmodifiable(
    <String, CustomThemeAsset>{for (final asset in sorted) asset.path: asset},
  );
}

Map<String, Object?> _contentManifest({
  required String name,
  required String author,
  required DeskyThemePalette palette,
  required CustomThemeFonts fonts,
  required CustomThemeBackground background,
  required CustomThemeNavigation navigation,
  required Iterable<CustomThemeAsset> assets,
}) =>
    <String, Object?>{
      'format': dkyThemeFormat,
      'schemaVersion': dkyThemeSchemaVersion,
      'name': name,
      'author': author,
      'palette': customPaletteToManifest(palette),
      'fonts': fonts.toManifest(),
      'background': background.toManifest(),
      'navigation': navigation.name,
      'assets': assets
          .map((CustomThemeAsset asset) => asset.toManifest())
          .toList(growable: false),
    };

String _sanitizeText(String value, String field) {
  final clean = value
      .replaceAll(_unsafeTextPattern, '')
      .trim()
      .split(RegExp(r'\s+'))
      .where((part) => part.isNotEmpty)
      .join(' ');
  if (clean.isEmpty) {
    throw CustomThemeValidationException('$field must not be empty.');
  }
  if (clean.runes.length > 80) {
    throw CustomThemeValidationException(
      '$field must contain at most 80 Unicode code points.',
    );
  }
  return clean;
}

CustomThemeFont _sanitizeFont(CustomThemeFont font) => CustomThemeFont(
      family: _sanitizeText(font.family, 'font family'),
      asset: font.asset,
    );

String _normalizeId(String id) {
  if (!_uuidPattern.hasMatch(id)) {
    throw CustomThemeValidationException('id must be an RFC 4122 UUID.');
  }
  return id.toLowerCase();
}

bool isCustomThemeUuid(String value) => _uuidPattern.hasMatch(value);

String cryptoSha256(List<int> bytes) => sha256.convert(bytes).toString();

Map<String, Object?> customPaletteToManifest(DeskyThemePalette palette) =>
    <String, Object?>{
      'background': _colorToHex(palette.background),
      'surface': _colorToHex(palette.surface),
      'surfaceLight': _colorToHex(palette.surfaceLight),
      'card': _colorToHex(palette.card),
      'border': _colorToHex(palette.border),
      'primary': _colorToHex(palette.primary),
      'primaryDark': _colorToHex(palette.primaryDark),
      'primaryLight': _colorToHex(palette.primaryLight),
      'accent': _colorToHex(palette.accent),
      'accentDark': _colorToHex(palette.accentDark),
      'outline': _colorToHex(palette.outline),
      'textPrimary': _colorToHex(palette.textPrimary),
      'textSecondary': _colorToHex(palette.textSecondary),
      'textMuted': _colorToHex(palette.textMuted),
      'heatmapL1': _colorToHex(palette.heatmapL1),
      'heatmapL2': _colorToHex(palette.heatmapL2),
      'heatmapL3': _colorToHex(palette.heatmapL3),
      'heatmapL4': _colorToHex(palette.heatmapL4),
      'brightness': palette.brightness.name,
    };

DeskyThemePalette customPaletteFromManifest(
  Map<String, String> colors, {
  required Brightness brightness,
  required String id,
  required String nameKey,
}) {
  Color color(String key) => Color(
        0xff000000 | int.parse(colors[key]!.substring(1), radix: 16),
      );
  return DeskyThemePalette(
    id: id,
    nameKey: nameKey,
    brightness: brightness,
    background: color('background'),
    surface: color('surface'),
    surfaceLight: color('surfaceLight'),
    card: color('card'),
    border: color('border'),
    primary: color('primary'),
    primaryDark: color('primaryDark'),
    primaryLight: color('primaryLight'),
    accent: color('accent'),
    accentDark: color('accentDark'),
    outline: color('outline'),
    textPrimary: color('textPrimary'),
    textSecondary: color('textSecondary'),
    textMuted: color('textMuted'),
    heatmapL1: color('heatmapL1'),
    heatmapL2: color('heatmapL2'),
    heatmapL3: color('heatmapL3'),
    heatmapL4: color('heatmapL4'),
  );
}

String _colorToHex(Color color) {
  final argb = color.value;
  if ((argb & 0xff000000) != 0xff000000) {
    throw const CustomThemeValidationException(
      'Custom theme colors must be fully opaque #RRGGBB values.',
    );
  }
  final rgb = (argb & 0x00ffffff).toRadixString(16).padLeft(6, '0');
  return '#${rgb.toUpperCase()}';
}

DeskyThemePalette _copyPalette(
  DeskyThemePalette palette,
  String id,
  String name,
) {
  final manifest = customPaletteToManifest(palette)..remove('brightness');
  return customPaletteFromManifest(
    manifest.map((key, value) => MapEntry(key, value! as String)),
    brightness: palette.brightness,
    id: id,
    nameKey: name,
  );
}
