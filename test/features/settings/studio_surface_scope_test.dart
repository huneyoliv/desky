import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/studio_surface_editor.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Escopo',
      author: 'Autor',
    );

Future<ThemeStudioController> _pumpEditor(
  WidgetTester tester, {
  required String surfaceId,
  required String screenId,
}) async {
  final controller = ThemeStudioController(initial: _spec());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 340,
            height: 600,
            child: SurfaceEditor(surfaceId: surfaceId, screenId: screenId),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

Finder _scopeSwitch() =>
    find.widgetWithText(SwitchListTile, 'Aplicar apenas nesta tela');

void main() {
  // Per-screen surfaces used to exist only in the schema: no editor could
  // create them and nothing consumed them. The editor is the authoring path.
  testWidgets('scoping a surface creates the override for the given screen', (
    tester,
  ) async {
    final controller = await _pumpEditor(
      tester,
      surfaceId: ThemeSurfaceIds.cards,
      screenId: ThemeComponentIds.screenGroups,
    );

    expect(_scopeSwitch(), findsOneWidget);
    expect(tester.widget<SwitchListTile>(_scopeSwitch()).value, isFalse);

    await tester.tap(_scopeSwitch());
    await tester.pumpAndSettle();

    final scoped =
        controller.spec.screenOverrides[ThemeComponentIds.screenGroups]
            ?[ThemeSurfaceIds.cards];
    expect(scoped?['surface'], isA<Map>(),
        reason: 'the override must carry a full surface manifest');
    // The global surface is untouched; other screens fall back to it.
    expect(controller.spec.surfaces[ThemeSurfaceIds.cards], isNull);
    expect(
      controller.spec.surfaceFor(ThemeSurfaceIds.cards,
          screenId: ThemeComponentIds.screenRanks),
      isNull,
    );
    expect(
      tester.widget<SwitchListTile>(_scopeSwitch()).value,
      isTrue,
    );

    // Editing while scoped must keep landing on the override, not on the
    // global map.
    await tester.tap(find.text('Sólida'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Vidro fosco').last);
    await tester.pumpAndSettle();
    expect(
      controller.spec
          .surfaceFor(ThemeSurfaceIds.cards,
              screenId: ThemeComponentIds.screenGroups)
          ?.style,
      SurfaceStyle.frosted,
    );
    expect(controller.spec.surfaces[ThemeSurfaceIds.cards], isNull);
  });

  testWidgets('unscoping removes only that override and keeps the global', (
    tester,
  ) async {
    final seeded = _spec().withSurfaceOverride(
      ThemeSurfaceIds.cards,
      const ThemeSurface(
          style: SurfaceStyle.frosted, fillColor: '#101010', blurSigma: 12),
      screenId: ThemeComponentIds.screenGroups,
    );
    final controller = ThemeStudioController(initial: seeded);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 340,
              height: 600,
              child: SurfaceEditor(
                surfaceId: ThemeSurfaceIds.cards,
                screenId: ThemeComponentIds.screenGroups,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(tester.widget<SwitchListTile>(_scopeSwitch()).value, isTrue);
    // The editor controls reflect the override's current values.
    expect(find.text('Vidro fosco'), findsOneWidget);

    await tester.tap(_scopeSwitch());
    await tester.pumpAndSettle();

    expect(
      controller.spec.screenOverrides
          .containsKey(ThemeComponentIds.screenGroups),
      isFalse,
      reason: 'the override entry is cleaned up when it becomes empty',
    );
    expect(controller.spec.surfaces[ThemeSurfaceIds.cards], isNull);
  });
}
