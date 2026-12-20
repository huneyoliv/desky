import 'dart:io';

import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/app_theme.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/settings/settings_notifier.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:desky/features/settings/widgets/theme_selection_dialog.dart';
import 'package:desky/features/settings/widgets/theme_studio_screen.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeTimerNotifier extends TimerNotifier {
  _FakeTimerNotifier(TimerState initialState)
      : super(
          timerRepository: TimerRepository(),
          subjectRepository: SubjectRepository(),
        ) {
    state = initialState;
  }
}

/// Carrega traduções sem tocar no rootBundle (que não responde em widget
/// tests); o estado final é o mesmo do notifier real.
class _FakeAppTranslationNotifier extends AppTranslationNotifier {
  _FakeAppTranslationNotifier(super.ref);

  @override
  Future<void> loadLanguage(String code) async {
    state = AppTranslation(languageCode: code);
  }
}

void main() {
  for (final initialPalette in [
    DeskyThemePalette.daylightLilac,
    DeskyThemePalette.porcelainSky,
  ]) {
    final targetPalette = initialPalette.id == 'daylight_lilac'
        ? DeskyThemePalette.porcelainSky
        : DeskyThemePalette.daylightLilac;
    final targetName =
        targetPalette.id == 'daylight_lilac' ? 'Lilás Diurno' : 'Céu Porcelana';

    testWidgets(
      'real theme dialog scrolls and persists at 640x480: ${initialPalette.id}',
      (tester) async {
        tester.view.physicalSize = const Size(640, 480);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });
        tester.platformDispatcher.platformBrightnessTestValue =
            Brightness.light;
        addTearDown(
          tester.platformDispatcher.clearPlatformBrightnessTestValue,
        );

        SharedPreferences.setMockInitialValues({
          SettingsRepository.keyThemePreset: initialPalette.id,
          SettingsRepository.keyDarkThemePreset: 'amoled_lilac',
          SettingsRepository.keyLightThemePreset: initialPalette.id,
        });
        final prefs = await SharedPreferences.getInstance();

        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: Consumer(
              builder: (context, ref, _) => MaterialApp(
                theme: AppTheme.buildTheme(ref.watch(themeNotifierProvider)),
                home: Scaffold(
                  body: Center(
                    child: Builder(
                      builder: (context) => ElevatedButton(
                        onPressed: () => ThemeSelectionDialog.show(context),
                        child: const Text('Abrir tema'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.text('Abrir tema'));
        await tester.pumpAndSettle();
        expect(find.byType(ThemeSelectionDialog), findsOneWidget);
        expect(find.text('Sistema', skipOffstage: false), findsNothing);
        expect(tester.takeException(), isNull);

        await tester.dragUntilVisible(
          find.text(targetName),
          find.byType(ListView),
          const Offset(0, -120),
        );
        await tester.ensureVisible(find.text(targetName));
        await tester.pumpAndSettle();
        expect(find.text(targetName), findsOneWidget);
        await tester.tap(find.text(targetName));
        await tester.pumpAndSettle();

        expect(
          prefs.getString(SettingsRepository.keyThemePreset),
          targetPalette.id,
        );
        expect(
          prefs.getString(SettingsRepository.keyLightThemePreset),
          targetPalette.id,
        );
        final container = ProviderScope.containerOf(
          tester.element(find.byType(ThemeSelectionDialog)),
        );
        expect(container.read(themeNotifierProvider.notifier).isSystemMode,
            isFalse);
        expect(tester.takeException(), isNull);

        final closeButton = find.ancestor(
          of: find.text('Fechar'),
          matching: find.byType(ElevatedButton),
        );
        expect(closeButton, findsOneWidget);
        await tester.tap(closeButton);
        await tester.pumpAndSettle();
        expect(find.byType(ThemeSelectionDialog), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets('studio entry warns it is under development before opening',
      (tester) async {
    tester.view.physicalSize = const Size(640, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    SharedPreferences.setMockInitialValues({
      SettingsRepository.keyThemePreset: 'amoled_lilac',
    });
    final prefs = await SharedPreferences.getInstance();
    final temp =
        await tester.runAsync(() => Directory.systemTemp.createTemp('studio'));
    addTearDown(() => temp!.delete(recursive: true));
    final store = CustomThemeStore(rootDirectory: () async => temp!);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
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
          appTranslationProvider.overrideWith((ref) => _FakeAppTranslationNotifier(ref)..state = const AppTranslation(languageCode: 'pt')),
          unreadNotificationCountProvider.overrideWith((ref) => 0),
          timerNotifierProvider.overrideWith(
            (ref) => _FakeTimerNotifier(const TimerState(isRunning: false)),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: AppTheme.buildTheme(ref.watch(themeNotifierProvider)),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => ThemeSelectionDialog.show(context),
                    child: const Text('Abrir tema'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    Future<void> openCreate() async {
      await tester.dragUntilVisible(
        find.text('Criar'),
        find.byType(ListView),
        const Offset(0, -120),
      );
      await tester.tap(find.text('Criar'));
      await tester.pumpAndSettle();
    }

    // Criar -> the under-development warning with the issues URL.
    await tester.tap(find.text('Abrir tema'));
    await tester.pumpAndSettle();
    await openCreate();
    expect(find.text('Recurso em desenvolvimento'), findsOneWidget);
    expect(
      find.textContaining('https://github.com/huneyoliv/desky/issues'),
      findsOneWidget,
    );
    expect(find.text('Abrir mesmo assim'), findsOneWidget);

    // Cancelar closes ONLY the warning; the picker stays.
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(find.text('Recurso em desenvolvimento'), findsNothing);
    expect(find.byType(ThemeSelectionDialog), findsOneWidget);

    // Abrir mesmo assim pushes the Theme Studio. Widen the window first: the
    // dialog tests run at 640x480, where the studio's top-tabs specimen
    // legitimately overflows.
    tester.view.physicalSize = const Size(1280, 800);
    await tester.pump();
    await openCreate();
    await tester.tap(find.text('Abrir mesmo assim'));
    await tester.pumpAndSettle();
    expect(find.byType(ThemeStudioScreen), findsOneWidget);

    // Unmount so provider disposal cancels the timer notifier tick.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(milliseconds: 50));
  });
}
