import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/studio_wallpaper_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Telas',
      author: 'Autor',
    );

Future<ThemeStudioController> _pumpEditor(
  WidgetTester tester, {
  required String screenId,
}) async {
  final controller = ThemeStudioController(initial: _spec());
  // No addTearDown(controller.dispose): the scoped override below lets the
  // ProviderScope own the controller lifecycle, as in the real screen.
  await tester.pumpWidget(
    ProviderScope(
      overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            height: 600,
            child: WallpaperEditor(screenId: screenId),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  // The "Tela da prévia" selector in the Studio feeds this widget the previewed
  // screen id. Before the selector existed the editor was pinned to screen.timer,
  // so an override for any other screen could not be authored at all.
  testWidgets('scoping the wallpaper creates the override for the given screen',
      (tester) async {
    final controller = await _pumpEditor(
      tester,
      screenId: ThemeComponentIds.screenGroups,
    );

    final scopeSwitch = find.widgetWithText(
      SwitchListTile,
      'Aplicar apenas nesta tela',
    );
    expect(scopeSwitch, findsOneWidget);
    expect(tester.widget<SwitchListTile>(scopeSwitch).value, isFalse);

    await tester.tap(scopeSwitch);
    await tester.pumpAndSettle();

    final perScreen = controller.spec.wallpaper.perScreen;
    expect(perScreen.containsKey(ThemeComponentIds.screenGroups), isTrue);
    expect(perScreen.containsKey(ThemeComponentIds.screenTimer), isFalse);
    expect(tester.widget<SwitchListTile>(scopeSwitch).value, isTrue);

    // Unscoping removes only that screen's override and never rewrites the
    // global wallpaper.
    final globalColor = controller.spec.wallpaper.color;
    await tester.tap(scopeSwitch);
    await tester.pumpAndSettle();
    expect(
      controller.spec.wallpaper.perScreen.containsKey(
        ThemeComponentIds.screenGroups,
      ),
      isFalse,
    );
    expect(controller.spec.wallpaper.color, globalColor);
  });

  testWidgets('an existing override is shown as scoped for its own screen', (
    tester,
  ) async {
    final base = _spec();
    final global = base.wallpaper;
    final withOverride = base.copyWith(
      wallpaper: ThemeWallpaper(
        kind: global.kind,
        color: global.color,
        assetId: global.assetId,
        fit: global.fit,
        scale: global.scale,
        offsetX: global.offsetX,
        offsetY: global.offsetY,
        opacity: global.opacity,
        brightness: global.brightness,
        contrast: global.contrast,
        saturation: global.saturation,
        blur: global.blur,
        dim: global.dim,
        overlayColor: global.overlayColor,
        gradient: global.gradient,
        perScreen: <String, ThemeWallpaper>{
          ThemeComponentIds.screenTodo: global,
        },
      ),
    );

    final controller = ThemeStudioController(initial: withOverride);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              height: 600,
              child: WallpaperEditor(screenId: ThemeComponentIds.screenTodo),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final scopeSwitch = find.widgetWithText(
      SwitchListTile,
      'Aplicar apenas nesta tela',
    );
    expect(tester.widget<SwitchListTile>(scopeSwitch).value, isTrue);

    // A different screen is unaffected by that override.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith((ref) => controller),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              height: 600,
              child: WallpaperEditor(screenId: ThemeComponentIds.screenRanks),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Aplicar apenas nesta tela'),
          )
          .value,
      isFalse,
    );
  });
}
