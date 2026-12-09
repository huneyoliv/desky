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
    expect(tester.widget<SidebarNav>(find.byType(SidebarNav)).previewMode,
        isTrue);
    expect(
      tester.widget<ClassicTopTabs>(find.byType(ClassicTopTabs)).previewMode,
      isTrue,
    );
    expect(find.text('Componentes e recursos'), findsOneWidget);

    // Tapping a real shell destination selects its surface; previewMode and
    // the selection wrapper prevent GoRouter/logout actions from running.
    await tester.tap(find.text('Cronômetro').first);
    await tester.pump();
    expect(find.text('Barra lateral'), findsOneWidget);

    // Unmount before the test ends so provider disposal cancels the
    // TimerNotifier's periodic tick (pending-timer invariant).
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}