import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:desky/shared/widgets/classic_top_tabs.dart';
import 'package:desky/shared/widgets/global_theme_background.dart';
import 'package:desky/shared/widgets/sidebar_nav.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
      DeskyThemePalette.midnightNavy,
      name: 'Por tela',
      author: 'Autor',
    ).withSurfaceOverride(
      ThemeSurfaceIds.navigationBar,
      const ThemeSurface(style: SurfaceStyle.frosted, blurSigma: 8),
      screenId: ThemeComponentIds.screenGroups,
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

Widget _harness(ThemeSpec spec, {required String currentRoute}) {
  return ProviderScope(
    overrides: [
      activeSpecProvider.overrideWith((ref) => spec),
      activeCustomThemeProvider.overrideWith((ref) async => null),
      authStateProvider.overrideWith(
        (ref) => AuthNotifier(AuthRepository())
          ..state = const AuthState(
            user: UserModel(
              id: 1,
              name: 'E',
              email: 'e@e.com',
              studiconId: 1,
              jwtToken: 't',
            ),
          ),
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
      home: Scaffold(
        body: SidebarNav(currentRoute: currentRoute),
      ),
    ),
  );
}

void main() {
  // Per-screen surfaces were schema-only dead weight before: the shell always
  // rendered the global surface. These tests pin the new resolution.
  test('surface resolution prefers the screen override and falls back',
      () async {
    final spec = _spec();
    final container = ProviderContainer(
      overrides: [activeSpecProvider.overrideWith((ref) => spec)],
    );
    addTearDown(container.dispose);
    // The active spec is a FutureProvider: warm it up before asserting.
    await container.read(activeSpecProvider.future);

    expect(
      container
          .read(navigationBarSurfaceForScreenProvider(
              ThemeComponentIds.screenGroups))
          ?.style,
      SurfaceStyle.frosted,
      reason: 'the screenGroups override must win on its own screen',
    );
    expect(
      container.read(
          navigationBarSurfaceForScreenProvider(ThemeComponentIds.screenTimer)),
      isNull,
      reason: 'other screens fall back to the (empty) global surface',
    );
    expect(
      container
          .read(topBarSurfaceForScreenProvider(ThemeComponentIds.screenGroups)),
      isNull,
    );
  });

  testWidgets('sidebar renders the override only on its own screen', (
    tester,
  ) async {
    // /groups -> screenGroups override (frosted glass => BackdropFilter).
    await tester.pumpWidget(_harness(_spec(), currentRoute: '/groups'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsWidgets);

    // /home -> screenTimer: falls back to the global surface (none), so the
    // sidebar stays solid and no glass layers are built.
    await tester.pumpWidget(_harness(_spec(), currentRoute: '/home'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('top tabs follow the same screen-scoped resolution', (
    tester,
  ) async {
    final scoped = _spec().withSurfaceOverride(
      ThemeSurfaceIds.topBar,
      const ThemeSurface(style: SurfaceStyle.frosted, blurSigma: 8),
      screenId: ThemeComponentIds.screenTodo,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeSpecProvider.overrideWith((ref) => scoped),
          activeCustomThemeProvider.overrideWith((ref) async => null),
          authStateProvider.overrideWith(
            (ref) => AuthNotifier(AuthRepository())
              ..state = const AuthState(
                user: UserModel(
                    id: 1,
                    name: 'E',
                    email: 'e@e.com',
                    studiconId: 1,
                    jwtToken: 't'),
              ),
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
        child: const MaterialApp(
          home: Scaffold(body: ClassicTopTabs(currentRoute: '/todo')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsWidgets);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          activeSpecProvider.overrideWith((ref) => scoped),
          activeCustomThemeProvider.overrideWith((ref) async => null),
          authStateProvider.overrideWith(
            (ref) => AuthNotifier(AuthRepository())
              ..state = const AuthState(
                user: UserModel(
                    id: 1,
                    name: 'E',
                    email: 'e@e.com',
                    studiconId: 1,
                    jwtToken: 't'),
              ),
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
        child: const MaterialApp(
          home: Scaffold(body: ClassicTopTabs(currentRoute: '/home')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(BackdropFilter), findsNothing);
  });
}
