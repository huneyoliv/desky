import 'package:desky/core/theme/theme_spec.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _manifest() => <String, Object?>{
      'format': 'desky.theme',
      'schemaVersion': 2,
      'id': '123e4567-e89b-42d3-a456-426614174000',
      'name': 'Studio Theme',
      'author': 'Autor',
      'description': 'Descricao',
      'version': 3,
      'basePresetId': 'amoled_lilac',
      'palette': {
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
      },
      'typography': {
        'app': {'size': 14.0, 'color': '#F5F3FF'},
        'timer': {
          'fontAssetId': 'assets/fonts/digital.ttf',
          'weight': 700,
          'size': 64.0,
          'color': '#FFFFFF',
          'outline': {
            'enabled': true,
            'color': '#000000',
            'width': 2.0,
            'opacity': 0.9
          },
          'shadow': {
            'color': '#000000',
            'opacity': 0.5,
            'offsetX': 0.0,
            'offsetY': 2.0,
            'blur': 6.0
          },
          'glow': {'color': '#A78BFA', 'radius': 12.0, 'opacity': 0.6},
        },
      },
      'wallpaper': {
        'kind': 'video',
        'assetId': 'assets/videos/loop.mp4',
        'fit': 'cover',
        'opacity': 0.9,
        'blur': 0.0,
        'dim': 0.2,
        'perScreen': {
          'screen.pdfReader': {'kind': 'color', 'color': '#000000'},
        },
      },
      'surfaces': {
        'surface.navigationBar': {
          'style': 'frosted',
          'fillColor': '#000000',
          'fillOpacity': 0.3,
          'blurSigma': 18.0,
          'tintColor': '#A78BFA',
          'tintOpacity': 0.1,
          'borderColor': '#FFFFFF',
          'borderOpacity': 0.1,
          'borderWidth': 1.0,
          'radius': 0.0,
        },
      },
      'overrides': {
        'timer.startButton': {'fillColor': '#FF00FF', 'radius': 24.0},
      },
      'screenOverrides': {
        'screen.timer': {
          'timer.startButton': {'fillColor': '#00FF00'},
        },
      },
    };

void main() {
  test('spec roundtrip preserves every studio property', () {
    final spec = ThemeSpec.fromManifest(_manifest());
    final decoded = ThemeSpec.fromManifest(spec.toManifest());

    expect(decoded.id, spec.id);
    expect(decoded.version, 3);
    expect(decoded.basePresetId, 'amoled_lilac');
    expect(decoded.palette['primary'], '#A78BFA');
    expect(decoded.typography[TypographyRole.timer]!.fontAssetId,
        'assets/fonts/digital.ttf');
    expect(decoded.typography[TypographyRole.timer]!.outline!.width, 2.0);
    expect(decoded.typography[TypographyRole.timer]!.glow!.radius, 12.0);
    expect(decoded.wallpaper.kind, 'video');
    expect(decoded.wallpaper.forScreen('screen.pdfReader').kind, 'color');
    expect(decoded.wallpaper.forScreen('screen.timer').kind, 'video');
    final nav = decoded.surfaces[ThemeSurfaceIds.navigationBar]!;
    expect(nav.style, SurfaceStyle.frosted);
    expect(nav.blurSigma, 18.0);
    expect(nav.fillOpacity, 0.3);
  });

  test('overrideFor honors global then screen inheritance', () {
    final spec = ThemeSpec.fromManifest(_manifest());

    expect(
      spec.overrideFor(
          componentId: 'timer.startButton',
          property: 'fillColor',
          screenId: 'screen.timer'),
      '#00FF00',
    );
    expect(
      spec.overrideFor(
          componentId: 'timer.startButton',
          property: 'fillColor',
          screenId: 'screen.pdfReader'),
      '#FF00FF',
    );
    expect(
      spec.overrideFor(componentId: 'timer.startButton', property: 'radius'),
      24.0,
    );
    expect(
      spec.overrideFor(componentId: 'timer.digits', property: 'fillColor'),
      isNull,
    );
  });

  test('rejects wrong format, schema and invalid colors', () {
    final badFormat = _manifest()..['format'] = 'other';
    expect(() => ThemeSpec.fromManifest(badFormat),
        throwsA(isA<ThemeSpecValidationException>()));

    final badSchema = _manifest()..['schemaVersion'] = 99;
    expect(() => ThemeSpec.fromManifest(badSchema),
        throwsA(isA<ThemeSpecValidationException>()));

    final badColor = _manifest();
    (badColor['palette'] as Map)['primary'] = 'roxo';
    expect(() => ThemeSpec.fromManifest(badColor),
        throwsA(isA<ThemeSpecValidationException>()));

    final badBlur = _manifest();
    ((badBlur['surfaces'] as Map)['surface.navigationBar']
        as Map)['blurSigma'] = 999;
    expect(() => ThemeSpec.fromManifest(badBlur),
        throwsA(isA<ThemeSpecValidationException>()));
  });

  test('sanitizes metadata and enforces asset reference rules', () {
    final manifest = _manifest();
    manifest['name'] = '  Tema\u200b Studio  ';
    final spec = ThemeSpec.fromManifest(manifest);
    expect(spec.name, 'Tema Studio');

    final badRef = _manifest();
    ((badRef['typography'] as Map)['timer'] as Map)['fontAssetId'] =
        'C:/fonts/evil.ttf';
    expect(() => ThemeSpec.fromManifest(badRef),
        throwsA(isA<ThemeSpecValidationException>()));
  });
}
