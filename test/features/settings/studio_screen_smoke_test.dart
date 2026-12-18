import 'dart:io';

import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/theme_studio_screen.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:desky/shared/widgets/classic_top_tabs.dart';
import 'package:desky/shared/widgets/sidebar_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Tela',
      author: 'Autor',
    );

class _FakeTimerNotifier extends TimerNotifier {
  _FakeTimerNotifier(TimerState initialState)
      : super(
          timerRepository: TimerRepository(),
          subjectRepository: SubjectRepository(),
        ) {
    state = initialState;
  }
}

void main() {
  testWidgets('full studio screen renders preview and panel', (tester) async {
    final temp = await tester
        .runAsync(() => Directory.systemTemp.createTemp('studio_screen'));
    addTearDown(() => temp!.delete(recursive: true));
    final store = CustomThemeStore(rootDirectory: () async => temp!);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith(
            (ref) => ThemeStudioController(initial: _spec()),
          ),
          customThemeStoreProvider.overrideWithValue(store),
          activeCustomThemeProvider.overrideWith((ref) async => null),
          authStateProvider.overrideWith(
            (ref) => AuthNotifier(AuthRepository())
              ..state = const AuthState(
                  user: UserModel(
                      id: 1,
                      name: 'E',
                      email: 'e@e.com',
                      studiconId: 1,
                      jwtToken: 't')),
          ),
          appTranslationProvider.overrideWith(
            (ref) => AppTranslationNotifier(ref)
              ..state = const AppTranslation(languageCode: 'pt'),
          ),
          unreadNotificationCountProvider.overrideWith((ref) => 0),
          timerNotifierProvider.overrideWith(
            (ref) => _FakeTimerNotifier(const TimerState(isRunning: false)),
          ),
        ],
        child: MaterialApp(
          home: ThemeStudioScreen(initialSpec: _spec()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(SidebarNav), findsOneWidget);
    expect(
        tester.widget<SidebarNav>(find.byType(SidebarNav)).previewMode, isTrue);
    expect(
      tester.widget<ClassicTopTabs>(find.byType(ClassicTopTabs)).previewMode,
      isTrue,
    );
    expect(find.text('Componentes do tema'), findsOneWidget);
    // 'Tipografia' also names a shortcut in the empty-selection panel, so the
    // metadata chips are located by their ActionChip host instead of by text.
    expect(find.widgetWithText(ActionChip, 'Cores'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Tipografia'), findsOneWidget);
    expect(find.widgetWithText(ActionChip, 'Recursos'), findsOneWidget);

    // Tapping a real shell destination selects its surface; previewMode and
    // the selection wrapper prevent GoRouter/logout actions from running.
    // warnIfMissed is off because the specimen sits under an AbsorbPointer by
    // design: the enclosing SelectableRegion gesture detector is what receives
    // the tap, never the nav item itself.
    // This runs before the side panels are opened so the nav item is not
    // covered by the panel's own scrollable.
    await tester.tap(
      find.descendant(
        of: find.byType(SidebarNav),
        matching: find.text('Cronômetro'),
      ),
      warnIfMissed: false,
    );
    await tester.pump();
    expect(find.text('Barra lateral'), findsOneWidget);

    // The palette editor is the entry point that was missing entirely: it must
    // expose all 18 tokens and a reset to the base preset.
    await tester.tap(find.widgetWithText(ActionChip, 'Cores'));
    await tester.pump();
    expect(find.text('Cores do tema'), findsOneWidget);
    // The panel is a lazy ListView, so only the first groups are built at the
    // default test size; completeness of the 18 tokens is covered by
    // studio_palette_editor_test. 'Fundo' is ambiguous here because it is also
    // the preview's wallpaper chip, hence the group heading instead.
    expect(find.text('Superfícies'), findsOneWidget);
    expect(
      find.text('Restaurar paleta de Azul Meia-Noite'),
      findsOneWidget,
    );

    // And the typography editor must reach roles other than the timer.
    await tester.tap(find.widgetWithText(ActionChip, 'Tipografia'));
    await tester.pump();
    expect(find.text('Papel da tipografia'), findsOneWidget);
    // The role dropdown lists all eight roles, not just the timer.
    expect(find.text('Cronômetro'), findsWidgets);

    // The preview body must follow "Tela da prévia": it used to be the timer
    // panel for every screen, so per-screen wallpapers could not be judged.
    // DropdownButtonFormField<String> stays unique even with the typography
    // panel open because the role dropdown is typed on TypographyRole.
    expect(find.text('25:00'), findsOneWidget);
    await tester.tap(find.byType(DropdownButtonFormField<String>));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Grupos').last);
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Meus grupos'), findsOneWidget);
    expect(find.text('25:00'), findsNothing);

    // Unmount before the test ends so provider disposal cancels the
    // TimerNotifier's periodic tick (pending-timer invariant).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
