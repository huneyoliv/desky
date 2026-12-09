import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/studio_surface_editor.dart';
import 'package:desky/features/settings/widgets/studio_wallpaper_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Editor',
      author: 'Autor',
    );

Future<ThemeStudioController> _pumpEditor(
  WidgetTester tester,
  Widget child,
) async {
  final controller = ThemeStudioController(initial: _spec());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        themeStudioDraftProvider.overrideWith((ref) => controller),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    ),
  );
  await tester.pump();
  return controller;
}

void _setLargeTestSurface(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(1200, 2400);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('surface slider updates live and one drag needs one undo',
      (tester) async {
    _setLargeTestSurface(tester);
    final controller = await _pumpEditor(
      tester,
      const SurfaceEditor(surfaceId: ThemeSurfaceIds.navigationBar),
    );
    final original = controller
            .spec.surfaces[ThemeSurfaceIds.navigationBar]?.fillOpacity ??
        1;
    final finder = find.byType(Slider).first;

    tester.widget<Slider>(finder).onChangeStart!(0);
    tester.widget<Slider>(finder).onChanged!(0.25);
    await tester.pump();
    expect(
      controller.spec.surfaces[ThemeSurfaceIds.navigationBar]!.fillOpacity,
      0.25,
    );
    tester.widget<Slider>(finder).onChanged!(0.65);
    tester.widget<Slider>(finder).onChangeEnd!(0.65);
    await tester.pump();
    expect(
      controller.spec.surfaces[ThemeSurfaceIds.navigationBar]!.fillOpacity,
      0.65,
    );

    controller.undo();
    await tester.pump();
    expect(
      controller.spec.surfaces[ThemeSurfaceIds.navigationBar]?.fillOpacity ??
          1,
      original,
    );
    expect(controller.state.canRedo, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('basic color picker commits a real surface change',
      (tester) async {
    _setLargeTestSurface(tester);
    final controller = await _pumpEditor(
      tester,
      const SurfaceEditor(surfaceId: ThemeSurfaceIds.navigationBar),
    );

    await tester.tap(find.byTooltip('Escolher cor').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('studio-color-#F44336')));
    await tester.pumpAndSettle();

    expect(
      controller.spec.surfaces[ThemeSurfaceIds.navigationBar]!.fillColor,
      '#F44336',
    );
    expect(controller.state.dirty, isTrue);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('per-screen edits never overwrite the global wallpaper',
      (tester) async {
    _setLargeTestSurface(tester);
    final controller = await _pumpEditor(
      tester,
      const WallpaperEditor(screenId: 'screen.timer'),
    );
    final globalColor = controller.spec.wallpaper.color;
    final globalBrightness = controller.spec.wallpaper.brightness;

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(controller.spec.wallpaper.perScreen.containsKey('screen.timer'),
        isTrue);
    expect(controller.spec.wallpaper.color, globalColor);

    await tester.enterText(find.byType(TextField).first, '#AABBCC');
    await tester.pump();
    expect(controller.spec.wallpaper.color, globalColor);
    expect(
      controller.spec.wallpaper.perScreen['screen.timer']!.color,
      '#AABBCC',
    );

    final brightness = find.byWidgetPredicate(
      (widget) => widget is StudioSlider && widget.label == 'Brilho',
    );
    final slider = find.descendant(
      of: brightness,
      matching: find.byType(Slider),
    );
    tester.widget<Slider>(slider).onChangeStart!(1);
    tester.widget<Slider>(slider).onChanged!(2);
    tester.widget<Slider>(slider).onChangeEnd!(2);
    await tester.pump();
    expect(controller.spec.wallpaper.brightness, globalBrightness);
    expect(
      controller.spec.wallpaper.perScreen['screen.timer']!.brightness,
      2,
    );

    await tester.tap(find.byType(Switch));
    await tester.pump();
    expect(controller.spec.wallpaper.perScreen.containsKey('screen.timer'),
        isFalse);
    expect(controller.spec.wallpaper.color, globalColor);
    expect(controller.spec.wallpaper.brightness, globalBrightness);

    controller.undo();
    expect(
      controller.spec.wallpaper.perScreen['screen.timer']!.color,
      '#AABBCC',
    );
    expect(controller.spec.wallpaper.color, globalColor);
    await tester.pumpWidget(const SizedBox());
  });
}
