import 'dart:io';

import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

CustomTheme _theme(String name) => CustomTheme.create(
      name: name,
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.image('assets/wallpaper.png'),
      navigation: CustomThemeNavigation.transparent,
      assets: [CustomThemeAsset(path: 'assets/wallpaper.png', bytes: _png)],
    );

void main() {
  late Directory temp;
  late CustomThemeStore store;
  late SharedPreferences prefs;
  late SettingsRepository repository;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('desky_theme_notifier_');
    store = CustomThemeStore(rootDirectory: () async => temp);
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    repository = SettingsRepository(prefs: prefs);
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('selecting a custom theme persists its uuid palette', () async {
    final theme = _theme('Noite custom');
    final installed = await store.installTheme(theme);
    final notifier = ThemeNotifier(repository, customThemeStore: store);
    addTearDown(notifier.dispose);
    await notifier.ready;

    await notifier.setCustomTheme(installed.theme);

    expect(notifier.isSystemMode, isFalse);
    expect(notifier.state.id, installed.theme.id);
    expect(notifier.state.background, DeskyThemePalette.midnightNavy.background);
    expect(
      prefs.getString(SettingsRepository.keyThemePreset),
      installed.theme.id,
    );
  });

  test('custom theme hydrates from the installed library', () async {
    final theme = _theme('Hidratado');
    final installed = await store.installTheme(theme);
    await prefs.setString(SettingsRepository.keyThemePreset, installed.theme.id);

    final notifier = ThemeNotifier(repository, customThemeStore: store);
    addTearDown(notifier.dispose);
    await notifier.ready;

    expect(notifier.isSystemMode, isFalse);
    expect(notifier.state.id, installed.theme.id);
    expect(notifier.state.primary, DeskyThemePalette.midnightNavy.primary);
  });

  test('missing installation falls back but keeps the saved id', () async {
    const ghostId = '123e4567-e89b-42d3-a456-426614174000';
    await prefs.setString(SettingsRepository.keyThemePreset, ghostId);

    final notifier = ThemeNotifier(repository, customThemeStore: store);
    addTearDown(notifier.dispose);
    await notifier.ready;

    expect(notifier.isSystemMode, isFalse);
    expect(notifier.state.id, 'amoled_lilac');
    expect(prefs.getString(SettingsRepository.keyThemePreset), ghostId);
  });

  test('returning to a preset replaces the custom uuid', () async {
    final theme = _theme('Temporario');
    final installed = await store.installTheme(theme);
    final notifier = ThemeNotifier(repository, customThemeStore: store);
    addTearDown(notifier.dispose);
    await notifier.ready;

    await notifier.setCustomTheme(installed.theme);
    await notifier.setTheme(DeskyThemePalette.forestEmerald);

    expect(
      prefs.getString(SettingsRepository.keyThemePreset),
      'forest_emerald',
    );
    expect(notifier.state.id, 'forest_emerald');
  });
}