import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:flutter_test/flutter_test.dart';

const _mp4 = <int>[
  0x00,
  0x00,
  0x00,
  0x18,
  0x66,
  0x74,
  0x79,
  0x70,
  0x6d,
  0x70,
  0x34,
  0x32,
  0x00,
  0x00,
  0x00,
  0x00,
];
const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];
const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

Map<String, dynamic> _jsonMap(Object value) =>
    jsonDecode(jsonEncode(value)) as Map<String, dynamic>;

List<int> _package(
  ThemeSpec spec,
  Map<String, List<int>> assets, {
  Map<String, dynamic>? manifest,
  Map<String, dynamic>? theme,
  Map<String, List<int>> extraEntries = const <String, List<int>>{},
  void Function(Map<String, dynamic> manifest)? mutateManifest,
}) {
  final packageManifest = manifest ??
      <String, dynamic>{
        'format': themeSpecFormat,
        'schemaVersion': themeSpecSchemaVersion,
        'id': spec.id,
        'name': spec.name,
        'author': spec.author,
        'description': spec.description,
        'version': spec.version,
        'assets': assets.entries
            .map((entry) => <String, Object?>{
                  'path': entry.key,
                  'size': entry.value.length,
                  'sha256': cryptoSha256(entry.value),
                })
            .toList(growable: false),
      };
  mutateManifest?.call(packageManifest);
  final archive = Archive();
  archive.add(ArchiveFile.bytes(
      DkyCodec.manifestPath, utf8.encode(jsonEncode(packageManifest))));
  archive.add(ArchiveFile.bytes(
      'theme.json', utf8.encode(jsonEncode(theme ?? spec.toManifest()))));
  for (final entry in {...assets, ...extraEntries}.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encode(archive);
}

ThemeSpec _spec() => ThemeSpec(
      id: '123e4567-e89b-42d3-a456-426614174000',
      name: 'Studio',
      author: 'Autor',
      description: 'Descricao',
      version: 2,
      basePresetId: 'amoled_lilac',
      palette: _palette(),
      typography: const {
        TypographyRole.app: TextStyleSpec(fontAssetId: 'assets/fonts/body.ttf'),
        TypographyRole.timer:
            TextStyleSpec(fontAssetId: 'assets/fonts/timer.ttf', size: 64.0),
      },
      wallpaper: const ThemeWallpaper(
          kind: 'video', assetId: 'assets/videos/loop.mp4', blur: 2.0),
      surfaces: const {
        ThemeSurfaceIds.navigationBar: ThemeSurface(
            style: SurfaceStyle.frosted,
            fillColor: '#000000',
            fillOpacity: 0.3,
            blurSigma: 18.0),
      },
      overrides: const {
        'timer.startButton': {'fillColor': '#FF00FF'},
      },
      screenOverrides: const {
        'screen.timer': {
          'timer.startButton': {'fillColor': '#00FF00'},
        },
      },
    );

Map<String, String> _palette() => const {
      'background': '#000000',
      'surface': '#0A0A0F',
      'surfaceLight': '#111118',
      'card': '#0D0D14',
      'border': '#1E1E2E',
      'primary': '#A78BFA',
      'primaryDark': '#6D4CA7',
      'primaryLight': '#CFD3F0',
      'accent': '#6D8DBA',
      'accentDark': '#4A6C98',
      'outline': '#483960',
      'textPrimary': '#F5F3FF',
      'textSecondary': '#A89FBD',
      'textMuted': '#837999',
      'heatmapL1': '#191225',
      'heatmapL2': '#311F4F',
      'heatmapL3': '#65439C',
      'heatmapL4': '#A78BFA',
    };

void main() {
  test('spec v2 roundtrip keeps metadata, typography and assets', () {
    final bytes = DkyCodec.encodeSpec(
      spec: _spec(),
      assets: const {
        'assets/fonts/body.ttf': _font,
        'assets/fonts/timer.ttf': _font,
        'assets/videos/loop.mp4': _mp4,
      },
    );

    final spec = DkyCodec.decodeSpec(bytes);
    expect(spec.id, '123e4567-e89b-42d3-a456-426614174000');
    expect(spec.name, 'Studio');
    expect(spec.typography[TypographyRole.timer]!.fontAssetId,
        'assets/fonts/timer.ttf');
    expect(spec.wallpaper.kind, 'video');
    expect(spec.surfaces[ThemeSurfaceIds.navigationBar]!.blurSigma, 18.0);
    expect(
      spec.overrideFor(
          componentId: 'timer.startButton',
          property: 'fillColor',
          screenId: 'screen.timer'),
      '#00FF00',
    );
  });

  test('spec v2 rejects packages with missing or invalid assets', () {
    final spec = _spec();
    expect(
      () => DkyCodec.encodeSpec(
        spec: spec,
        assets: const {
          'assets/fonts/body.ttf': _font,
          'assets/fonts/timer.ttf': _font,
        },
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );

    expect(
      () => DkyCodec.encodeSpec(
        spec: spec,
        assets: const {
          'assets/fonts/body.ttf': _font,
          'assets/fonts/timer.ttf': _font,
          'assets/videos/loop.mp4': <int>[1, 2, 3, 4, 5, 6, 7, 8],
        },
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('v2 validates per-screen wallpaper assets and rejects omissions', () {
    final spec = _spec();
    final theme = _jsonMap(spec.toManifest());
    theme['wallpaper'] = <String, Object?>{
      'kind': 'color',
      'color': '#000000',
      'perScreen': <String, Object?>{
        'screen.reader': <String, Object?>{
          'kind': 'image',
          'assetId': 'assets/images/reader.png',
        },
      },
    };
    final assets = <String, List<int>>{
      'assets/fonts/body.ttf': _font,
      'assets/fonts/timer.ttf': _font,
      'assets/images/reader.png': _png,
    };

    final decoded = DkyCodec.decodeSpec(_package(spec, assets, theme: theme));
    expect(decoded.wallpaper.forScreen('screen.reader').assetId,
        'assets/images/reader.png');

    assets.remove('assets/images/reader.png');
    expect(
      () => DkyCodec.decodeSpec(_package(spec, assets, theme: theme)),
      throwsA(isA<CustomThemeValidationException>()
          .having((error) => error.message, 'message', contains('references'))),
    );
  });

  test('v2 enforces manifest metadata, declarations, size and SHA-256', () {
    final spec = _spec();
    Map<String, List<int>> assets() => <String, List<int>>{
          'assets/fonts/body.ttf': _font,
          'assets/fonts/timer.ttf': _font,
          'assets/videos/loop.mp4': _mp4,
        };

    expect(
      () => DkyCodec.decodeSpec(_package(spec, assets(),
          mutateManifest: (manifest) => manifest['name'] = 'Outro nome')),
      throwsA(isA<CustomThemeValidationException>()
          .having((error) => error.message, 'message', contains('metadata'))),
    );
    expect(
      () => DkyCodec.decodeSpec(
          _package(spec, assets(), mutateManifest: (manifest) {
        manifest['assets'] =
            List<dynamic>.of(manifest['assets'] as List<dynamic>)..removeAt(0);
      })),
      throwsA(isA<CustomThemeValidationException>().having(
          (error) => error.message, 'message', contains('exactly match'))),
    );
    expect(
      () => DkyCodec.decodeSpec(
          _package(spec, assets(), mutateManifest: (manifest) {
        final declared =
            (manifest['assets'] as List<dynamic>).first as Map<String, dynamic>;
        declared['size'] = 50 * 1024 * 1024 + 1;
      })),
      throwsA(isA<CustomThemeValidationException>().having(
          (error) => error.message, 'message', contains('Invalid asset size'))),
    );
    expect(
      () => DkyCodec.decodeSpec(
          _package(spec, assets(), mutateManifest: (manifest) {
        final declared =
            (manifest['assets'] as List<dynamic>).first as Map<String, dynamic>;
        declared['sha256'] = List.filled(64, '0').join();
      })),
      throwsA(isA<CustomThemeValidationException>().having(
          (error) => error.message, 'message', contains('hash mismatch'))),
    );
  });

  test('v2 rejects orphan entries and oversized JSON before parsing', () {
    final spec = _spec();
    final assets = <String, List<int>>{
      'assets/fonts/body.ttf': _font,
      'assets/fonts/timer.ttf': _font,
      'assets/videos/loop.mp4': _mp4,
    };
    expect(
      () => DkyCodec.decodeSpec(_package(spec, assets,
          extraEntries: const {'assets/orphan.png': _png})),
      throwsA(isA<CustomThemeValidationException>()
          .having((error) => error.message, 'message', contains('orphaned'))),
    );

    expect(
      () => DkyCodec.decodeSpec(_package(spec, assets,
          mutateManifest: (manifest) =>
              manifest['padding'] = List.filled(64 * 1024, 'x'))),
      throwsA(isA<CustomThemeValidationException>().having(
          (error) => error.message, 'message', 'Manifest is too large.')),
    );
    final oversizedTheme = _jsonMap(spec.toManifest())
      ..['padding'] = List.filled(64 * 1024, 'x');
    expect(
      () => DkyCodec.decodeSpec(_package(spec, assets, theme: oversizedTheme)),
      throwsA(isA<CustomThemeValidationException>().having(
          (error) => error.message, 'message', 'theme.json is too large.')),
    );
  });

  test('legacy v1 packages migrate into the spec model', () {
    final legacy = CustomTheme.create(
      name: 'Legado',
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body', asset: 'assets/font.ttf'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer', asset: 'assets/font.ttf'),
      ),
      background: const CustomThemeBackground.video('assets/loop.mp4'),
      navigation: CustomThemeNavigation.transparent,
      assets: [
        CustomThemeAsset(path: 'assets/font.ttf', bytes: _font),
        CustomThemeAsset(path: 'assets/loop.mp4', bytes: _mp4),
      ],
    );

    final spec = DkyCodec.migrateCustomTheme(legacy);

    expect(spec.id, legacy.id);
    expect(spec.name, 'Legado');
    // v1 does not record the origin preset; provenance falls back to the
    // legacy palette id while the actual colors are preserved verbatim.
    expect(spec.basePresetId, legacy.palette.id);
    expect(spec.palette['primary'],
        '#${DeskyThemePalette.midnightNavy.primary.value.toRadixString(16).substring(2).toUpperCase()}');
    expect(spec.typography[TypographyRole.app]!.fontAssetId, 'assets/font.ttf');
    expect(
        spec.typography[TypographyRole.timer]!.fontAssetId, 'assets/font.ttf');
    expect(spec.wallpaper.kind, 'video');
    expect(
      spec.surfaces[ThemeSurfaceIds.navigationBar]!.style,
      SurfaceStyle.transparent,
    );

    // The migrated spec serializes as a valid v2 package.
    final bytes = DkyCodec.encodeSpec(
      spec: spec,
      assets: const {
        'assets/font.ttf': _font,
        'assets/loop.mp4': _mp4,
      },
    );
    expect(DkyCodec.decodeSpec(bytes).id, legacy.id);
  });

  test('legacy v1 packages decode through decodeSpec', () {
    final legacy = CustomTheme.create(
      name: 'Legado direto',
      author: 'Autor',
      palette: DeskyThemePalette.daylightLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.preset('aurora'),
      navigation: CustomThemeNavigation.solid,
    );

    final spec = DkyCodec.decodeSpec(DkyCodec.encode(legacy));

    expect(spec.id, legacy.id);
    expect(spec.wallpaper.kind, 'color');
    expect(spec.surfaces, isEmpty);
  });
}
