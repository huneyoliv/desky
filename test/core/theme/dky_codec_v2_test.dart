import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:flutter_test/flutter_test.dart';

const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const _mp4 = <int>[
  0x00, 0x00, 0x00, 0x18, 0x66, 0x74, 0x79, 0x70, 0x6d, 0x70, 0x34, 0x32,
  0x00, 0x00, 0x00, 0x00,
];
const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];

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
        TypographyRole.timer: TextStyleSpec(
            fontAssetId: 'assets/fonts/timer.ttf', size: 64.0),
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
    expect(spec.typography[TypographyRole.app]!.fontAssetId,
        'assets/font.ttf');
    expect(spec.typography[TypographyRole.timer]!.fontAssetId,
        'assets/font.ttf');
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