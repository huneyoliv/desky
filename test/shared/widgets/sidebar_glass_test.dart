import 'dart:io';

import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/data/models/user_model.dart';
import 'package:desky/data/repositories/auth_repository.dart';
import 'package:desky/data/repositories/notification_repository.dart';
import 'package:desky/data/repositories/subject_repository.dart';
import 'package:desky/data/repositories/timer_repository.dart';
import 'package:desky/features/auth/auth_notifier.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:desky/features/timer/timer_notifier.dart';
import 'package:desky/shared/widgets/sidebar_nav.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

const _specId = '123e4567-e89b-42d3-a456-426614174000';

const _mockUser = UserModel(
  id: 1,
  name: 'Estudante Teste',
  email: 'teste@example.com',
  studiconId: 1,
  jwtToken: 'token',
);

const _palette = <String, String>{
  'background': '#000000',
  'surface': '#0A0A0F',
  'surfaceLight': '#111118',
  'card': '#0D0D14',
  'border': '#1E1E2E',
  'primary': '#A78BFA',
  'primaryDark': '#6D4CA7',
  'primaryLight': '#CFD3F0',
  'accent': '#6D8DBA',
  'accentDark': '#4A6C98',
  'outline': '#483960',
  'textPrimary': '#F5F3FF',
  'textSecondary': '#A89FBD',
  'textMuted': '#837999',
  'heatmapL1': '#191225',
  'heatmapL2': '#311F4F',
  'heatmapL3': '#65439C',
  'heatmapL4': '#A78BFA',
};

ThemeSpec _glassSpec() => const ThemeSpec(
      id: _specId,
      name: 'Glass',
      author: 'Autor',
      description: '',
      version: 1,
      basePresetId: 'midnight_navy',
      palette: _palette,
      typography: {},
      wallpaper: ThemeWallpaper(kind: 'color', color: '#336699'),
      surfaces: {
        ThemeSurfaceIds.navigationBar: ThemeSurface(
          style: SurfaceStyle.frosted,
          fillColor: '#000000',
          fillOpacity: 0.3,
          blurSigma: 16.0,
          borderColor: '#FFFFFF',
          borderOpacity: 0.1,
        ),
      },
      overrides: {},
      screenOverrides: {},
    );

CustomTheme _activeLegacyTheme() => CustomTheme.create(
      name: 'Base',
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.preset('theme'),
      navigation: CustomThemeNavigation.transparent,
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

Future<List<Override>> _glassOverrides({required bool glass}) async {
  final temp = await Directory.systemTemp.createTemp('glass_sidebar');
  final store = CustomThemeStore(rootDirectory: () async => temp);
  if (glass) {
    await store.installSpec(_glassSpec());
  }
  return [
    authStateProvider.overrideWith(
      (ref) => AuthNotifier(AuthRepository())
        ..state = const AuthState(user: _mockUser),
    ),
    appTranslationProvider.overrideWith(
      (ref) => AppTranslationNotifier(ref)
        ..state = const AppTranslation(languageCode: 'pt'),
    ),
    unreadNotificationCountProvider.overrideWith((ref) => 0),
    timerNotifierProvider.overrideWith(
      (ref) => _FakeTimerNotifier(const TimerState(isRunning: false)),
    ),
    activeCustomThemeProvider.overrideWith((ref) async => _activeLegacyTheme()),
    customThemeStoreProvider.overrideWithValue(store),
    activeSpecProvider.overrideWith(
      // Return the spec object directly: real IO inside a FakeAsync zone
      // is flaky, and this test targets the widget wiring, not the store.
      (ref) async => glass ? _glassSpec() : null,
    ),
  ];
}

void main() {
  testWidgets('preset theme keeps the solid sidebar without glass layers',
      (tester) async {
    final overrides =
        (await tester.runAsync(() => _glassOverrides(glass: false)))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: const MaterialApp(
          home: Scaffold(body: SidebarNav(currentRoute: '/home')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byType(BackdropFilter), findsNothing);
  });

  testWidgets('spec v2 frosted navigation bar wraps sidebar in glass',
      (tester) async {
    final overrides =
        (await tester.runAsync(() => _glassOverrides(glass: true)))!;
    await tester.pumpWidget(
      ProviderScope(
        overrides: overrides,
        child: const MaterialApp(
          home: Scaffold(body: SidebarNav(currentRoute: '/home')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pumpAndSettle();

    expect(find.byType(BackdropFilter), findsOneWidget);
  });
}