import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/studio_screen_previews.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Prévias',
      author: 'Autor',
    );

Future<ThemeStudioController> _pumpBody(
  WidgetTester tester, {
  required String screenId,
}) async {
  final controller = ThemeStudioController(initial: _spec());
  await tester.pumpWidget(
    ProviderScope(
      overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
      child: MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 480,
            height: 600,
            child: StudioScreenPreviewBody(screenId: screenId),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  // The preview body used to be the timer panel for every screen; each screen
  // id must now render its own specimen so the selector is never a no-op.
  testWidgets('timer screen keeps the digits and start button specimen', (
    tester,
  ) async {
    await _pumpBody(tester, screenId: ThemeComponentIds.screenTimer);
    expect(find.text('25:00'), findsOneWidget);
    expect(find.text('INICIAR'), findsOneWidget);
  });

  testWidgets('non-timer screens render their own specimen', (tester) async {
    await _pumpBody(tester, screenId: ThemeComponentIds.screenGroups);
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(find.text('25:00'), findsNothing);

    // Re-pumping with a new scope: the previous controller is owned by the
    // old ProviderScope, which was replaced below.
    await tester.pumpWidget(const SizedBox());
    await _pumpBody(tester, screenId: ThemeComponentIds.screenLogin);
    expect(find.text('Entrar'), findsWidgets);
    expect(find.text('seu@email.com'), findsOneWidget);
  });

  testWidgets('tapping a specimen card selects the card component', (
    tester,
  ) async {
    final controller = await _pumpBody(
      tester,
      screenId: ThemeComponentIds.screenTodo,
    );
    expect(controller.state.selection, isNull);

    await tester.tap(find.text('Lista de exercícios'));
    await tester.pumpAndSettle();
    expect(controller.state.selection, ThemeComponentIds.cardsContainer);
  });

  testWidgets('unknown screens fall back to the generic specimen', (
    tester,
  ) async {
    await _pumpBody(tester, screenId: 'screen.unknown');
    expect(find.text('Prévia'), findsOneWidget);
    expect(find.text('Cartão de exemplo'), findsOneWidget);
  });

  testWidgets('screen-scoped typography recolors only its own screen', (
    tester,
  ) async {
    // A scoped title color for the groups screen must reach the specimen.
    final controller = ThemeStudioController(
      initial: _spec().withTypographyOverride(
        TypographyRole.title,
        const TextStyleSpec(color: '#FF00FF'),
        screenId: ThemeComponentIds.screenGroups,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              height: 600,
              child: StudioScreenPreviewBody(
                screenId: ThemeComponentIds.screenGroups,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleOnGroups = tester.widget<Text>(
      find.text('Meus grupos'),
    );
    expect(titleOnGroups.style?.color, const Color(0xFFFF00FF));

    // The same theme, another screen: the scoped override must not leak.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [themeStudioDraftProvider.overrideWith((ref) => controller)],
        child: MaterialApp(
          home: Scaffold(
            body: SizedBox(
              width: 480,
              height: 600,
              child: StudioScreenPreviewBody(
                screenId: ThemeComponentIds.screenTodo,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final titleOnTodo = tester.widget<Text>(find.text('Tarefas'));
    expect(titleOnTodo.style?.color, isNot(const Color(0xFFFF00FF)));
  });
}
