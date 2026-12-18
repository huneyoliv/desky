import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/shared/widgets/screen_surface_box.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Box',
      author: 'Autor',
    ).withSurfaceOverride(
      ThemeSurfaceIds.cards,
      const ThemeSurface(style: SurfaceStyle.frosted, blurSigma: 8),
      screenId: ThemeComponentIds.screenGroups,
    );

Widget _harness({ThemeSpec? spec, required String screenId}) {
  return ProviderScope(
    overrides: [
      // Always pinned: the real provider touches the theme store, which has
      // no place in a fake-async widget test.
      activeSpecProvider.overrideWith((ref) => spec),
    ],
    child: MaterialApp(
      home: Scaffold(
        body: ScreenSurfaceBox(
          screenId: screenId,
          surfaceId: ThemeSurfaceIds.cards,
          fallbackColor: const Color(0xFF112233),
          fallbackBorderColor: const Color(0xFF445566),
          borderRadius: 16,
          padding: const EdgeInsets.all(8),
          child: const Text('conteúdo'),
        ),
      ),
    ),
  );
}

void main() {
  testWidgets('without a themed surface the box keeps the palette look', (
    tester,
  ) async {
    await tester.pumpWidget(
        _harness(spec: null, screenId: ThemeComponentIds.screenGroups));
    await tester.pump(const Duration(milliseconds: 300));

    // No glass layers: the fallback is a plain decorated container.
    expect(find.byType(BackdropFilter), findsNothing);
    final container = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('conteúdo'),
            matching: find.byType(Container),
          )
          .last,
    );
    // Container puts the fallback look on its decoration, not its `color`.
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFF112233));
    expect(
      decoration.border,
      Border.all(color: const Color(0xFF445566)),
    );
    expect(container.padding, const EdgeInsets.all(8));
  });

  testWidgets('a screen-scoped surface takes over on its own screen', (
    tester,
  ) async {
    final spec = _spec();
    await tester.pumpWidget(
        _harness(spec: spec, screenId: ThemeComponentIds.screenGroups));
    await tester.pump(const Duration(milliseconds: 300));
    // The frosted override renders real glass over the wallpaper layer.
    expect(find.byType(BackdropFilter), findsOneWidget);
  });

  testWidgets('another screen falls back to the palette look', (tester) async {
    final spec = _spec();
    await tester.pumpWidget(
        _harness(spec: spec, screenId: ThemeComponentIds.screenTodo));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsNothing);
    final container = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('conteúdo'),
            matching: find.byType(Container),
          )
          .last,
    );
    final decoration = container.decoration! as BoxDecoration;
    expect(decoration.color, const Color(0xFF112233));
  });

  testWidgets('a custom fallback border replaces the uniform one', (
    tester,
  ) async {
    // The planner side panel pattern: right divider, no rounded corners.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [activeSpecProvider.overrideWith((ref) => null)],
        child: MaterialApp(
          home: Scaffold(
            body: ScreenSurfaceBox(
              screenId: ThemeComponentIds.screenPlanner,
              surfaceId: ThemeSurfaceIds.containers,
              fallbackColor: const Color(0xFF112233),
              fallbackBorder:
                  Border(right: BorderSide(color: const Color(0xFF445566))),
              child: const Text('painel'),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    final container = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('painel'),
            matching: find.byType(Container),
          )
          .last,
    );
    final decoration = container.decoration! as BoxDecoration;
    // A custom border owns the shape: no radius is imposed by the box.
    expect(decoration.border, isA<Border>());
    final border = decoration.border! as Border;
    expect(border.top.style, BorderStyle.none);
    expect(border.right.color, const Color(0xFF445566));
    expect(decoration.borderRadius, isNull);
  });

  test('dialogs surface resolves its fill with a palette fallback', () {
    final container = ProviderContainer(
      overrides: [activeSpecProvider.overrideWith((ref) => _spec())],
    );
    addTearDown(container.dispose);

    // _spec() does not define a dialogs surface: the palette color wins.
    expect(
      dialogsSurfaceFillColor(
          container.read(dialogsSurfaceProvider), const Color(0xFFAABBCC)),
      const Color(0xFFAABBCC),
    );

    // With a themed dialogs surface, its resolved fill wins.
    final themedSpec = _spec().withSurfaceOverride(ThemeSurfaceIds.dialogs,
        const ThemeSurface(style: SurfaceStyle.solid, fillColor: '#123456'));
    final themedContainer = ProviderContainer(
      overrides: [activeSpecProvider.overrideWith((ref) => themedSpec)],
    );
    addTearDown(themedContainer.dispose);
    final surface = themedContainer.read(dialogsSurfaceProvider);
    expect(dialogsSurfaceFillColor(surface, const Color(0xFFAABBCC)),
        const Color(0xFF123456));
  });
}
