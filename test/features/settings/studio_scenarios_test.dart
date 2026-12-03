import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/theme_studio_preview.dart';
import 'package:desky/shared/widgets/sidebar_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
  DeskyThemePalette.midnightNavy,
  name: 'Cenarios',
  author: 'Autor',
);

void main() {
  // Cenario E: contorno dos numeros do cronometro (outline).
  testWidgets('timer digits render with outline paint when enabled',
      (tester) async {
    final spec = _spec();
    final typography = Map.of(spec.typography);
    typography[TypographyRole.timer] = const TextStyleSpec(
      size: 64,
      color: '#FFFFFF',
      outline: TextOutlineSpec(
          enabled: true, color: '#000000', width: 3, opacity: 0.9),
    );
    final withOutline = ThemeSpec(
      id: spec.id,
      name: spec.name,
      author: spec.author,
      description: '',
      version: 1,
      basePresetId: spec.basePresetId,
      palette: spec.palette,
      typography: typography,
      wallpaper: spec.wallpaper,
      surfaces: spec.surfaces,
      overrides: spec.overrides,
      screenOverrides: spec.screenOverrides,
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith(
            (ref) => ThemeStudioController(initial: withOutline),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
              body: ThemeStudioPreview(screenId: 'screen.timer')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final digits = tester.widget<Text>(find.text('25:00'));
    final foreground = digits.style!.foreground;
    expect(foreground, isNotNull);
    expect(foreground!.style, PaintingStyle.stroke);
    expect(foreground.strokeWidth, 3.0);
  });

  // Cenario F: combinacao completa — wallpaper com efeitos + fonte +
  // sidebar frosted, tudo no mesmo spec renderizado na previa.
  testWidgets('combined spec renders wallpaper, glass and typography',
      (tester) async {
    final spec = _spec();
    final typography = Map.of(spec.typography);
    typography[TypographyRole.timer] = const TextStyleSpec(
      size: 64,
      color: '#FFFFFF',
      shadow: TextShadowSpec(
          color: '#000000', opacity: 0.5, offsetX: 0, offsetY: 2, blur: 6),
    );
    final combined = ThemeSpec(
      id: spec.id,
      name: spec.name,
      author: spec.author,
      description: '',
      version: 1,
      basePresetId: spec.basePresetId,
      palette: spec.palette,
      typography: typography,
      wallpaper: const ThemeWallpaper(
        kind: 'color',
        color: '#1A1A2E',
        blur: 2,
        dim: 0.2,
      ),
      surfaces: const {
        ThemeSurfaceIds.navigationBar: ThemeSurface(
          style: SurfaceStyle.frosted,
          fillColor: '#000000',
          fillOpacity: 0.3,
          blurSigma: 16,
        ),
      },
      overrides: const {},
      screenOverrides: const {},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith(
            (ref) => ThemeStudioController(initial: combined),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(
              body: ThemeStudioPreview(screenId: 'screen.timer')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Glass sidebar over the wallpaper + shadow on the digits.
    expect(find.byType(SidebarNav), findsOneWidget);
    final digits = tester.widget<Text>(find.text('25:00'));
    expect(digits.style!.shadows, isNotEmpty);
  });
}