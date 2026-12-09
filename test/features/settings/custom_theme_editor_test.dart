import 'dart:io';

import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_providers.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_signing.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:desky/features/settings/settings_notifier.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:desky/features/settings/widgets/custom_theme_editor_dialog.dart';
import 'package:desky/features/settings/widgets/theme_selection_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];
const _mp4 = <int>[
  0x00,
  0x00,
  0x00,
  0x18,
  0x66,
  0x74,
  0x79,
  0x70,
  0x6d,
  0x70,
  0x34,
  0x32,
  0x00,
  0x00,
  0x00,
  0x00,
];

CustomTheme _prebuilt() => CustomTheme.create(
      name: 'Meu tema',
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.preset('aurora'),
      navigation: CustomThemeNavigation.transparent,
    );

void main() {
  group('buildCustomThemeFromState', () {
    test('builds a complete theme with image and font assets', () {
      final theme = buildCustomThemeFromState(
        name: '  Meu tema ',
        author: '  Autor ',
        base: DeskyThemePalette.amoledLilac,
        colors: const {
          'background': '#112233',
          'surface': '#223344',
          'card': '#334455',
          'border': '#445566',
          'primary': '#556677',
          'accent': '#667788',
          'textPrimary': '#778899',
          'textSecondary': '#8899aa',
          'textMuted': '#99aabb',
        },
        navigation: CustomThemeNavigation.transparent,
        backgroundKind: 'image',
        backgroundPreset: 'theme',
        fontFileName: 'Minha Fonte.ttf',
        fontBytes: _font,
        imageFileName: 'fundo.PNG',
        imageBytes: _png,
      );

      expect(isCustomThemeUuid(theme.id), isTrue);
      expect(theme.name, 'Meu tema');
      expect(theme.author, 'Autor');
      expect(theme.navigation, CustomThemeNavigation.transparent);
      expect(theme.background.kind, CustomThemeBackgroundKind.image);
      expect(theme.background.asset, 'assets/wallpaper.png');
      expect(theme.palette.background, const Color(0xff112233));
      expect(theme.palette.card, const Color(0xff334455));
      expect(theme.assets['assets/wallpaper.png']!.bytes, _png);
      expect(theme.assets['assets/font.ttf']!.bytes, _font);
      expect(theme.fonts.body.asset, 'assets/font.ttf');
      expect(theme.fonts.body.family, 'Minha Fonte');
    });

    test('builds a theme with looping video wallpaper', () {
      final theme = buildCustomThemeFromState(
        name: 'Tema video',
        author: 'Autor',
        base: DeskyThemePalette.midnightNavy,
        colors: const {},
        navigation: CustomThemeNavigation.transparent,
        backgroundKind: 'video',
        backgroundPreset: 'theme',
        videoFileName: 'loop.mp4',
        videoBytes: _mp4,
      );

      expect(theme.background.kind, CustomThemeBackgroundKind.video);
      expect(theme.background.asset, 'assets/wallpaper.mp4');
      expect(theme.assets['assets/wallpaper.mp4']!.bytes, _mp4);
    });

    test('rejects videos with invalid signature', () {
      expect(
        () => buildCustomThemeFromState(
          name: 'Tema video',
          author: 'Autor',
          base: DeskyThemePalette.midnightNavy,
          colors: const {},
          navigation: CustomThemeNavigation.solid,
          backgroundKind: 'video',
          backgroundPreset: 'theme',
          videoFileName: 'loop.mp4',
          videoBytes: const <int>[1, 2, 3, 4, 5, 6, 7, 8],
        ),
        throwsA(isA<CustomThemeValidationException>()),
      );
    });

    test('rejects invalid hex colors', () {
      expect(
        () => buildCustomThemeFromState(
          name: 'Tema',
          author: 'Autor',
          base: DeskyThemePalette.amoledLilac,
          colors: const {'primary': 'roxo'},
          navigation: CustomThemeNavigation.solid,
          backgroundKind: 'preset',
          backgroundPreset: 'theme',
        ),
        throwsA(isA<CustomThemeValidationException>()),
      );
    });

    test('rejects images with invalid signature', () {
      expect(
        () => buildCustomThemeFromState(
          name: 'Tema',
          author: 'Autor',
          base: DeskyThemePalette.amoledLilac,
          colors: const {},
          navigation: CustomThemeNavigation.solid,
          backgroundKind: 'image',
          backgroundPreset: 'theme',
          imageFileName: 'fundo.png',
          imageBytes: const <int>[1, 2, 3],
        ),
        throwsA(isA<CustomThemeValidationException>()),
      );
    });

    test('requires an image when background kind is image', () {
      expect(
        () => buildCustomThemeFromState(
          name: 'Tema',
          author: 'Autor',
          base: DeskyThemePalette.amoledLilac,
          colors: const {},
          navigation: CustomThemeNavigation.solid,
          backgroundKind: 'image',
          backgroundPreset: 'theme',
        ),
        throwsA(isA<CustomThemeValidationException>()),
      );
    });
  });

  group('import flow', () {
    late Directory temp;
    late CustomThemeStore store;
    late ThemeSigningService signing;
    late SharedPreferences prefs;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('desky_theme_import_');
      signing = ThemeSigningService(
        identityStorage: MemoryThemeIdentityStorage(),
        trustedSignerStorage: MemoryThemeTrustedSignerStorage(),
      );
      store = CustomThemeStore(
        rootDirectory: () async => temp,
        signingService: signing,
      );
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    test('importing a package never changes the current selection', () async {
      final package = File('${temp.path}/tema.dky');
      await package.writeAsBytes(
        await DkyCodec.encodeSignedSpec(
          spec: DkyCodec.migrateCustomTheme(_prebuilt()),
          assets: const <String, List<int>>{},
          signingService: signing,
        ),
        flush: true,
      );

      final result = await store.importDky(package.path);

      expect(result.deduplicated, isFalse);
      expect(prefs.getString(SettingsRepository.keyThemePreset), isNull);
      expect((await store.listThemes()).length, 1);

      final again = await store.importDky(package.path);
      expect(again.deduplicated, isTrue);
      expect((await store.listThemes()).length, 1);
    });
  });

  testWidgets(
      'installed custom themes stay hidden while the option is disabled',
      (tester) async {
    // Real filesystem I/O must run outside the fake async zone.
    final temp = (await tester.runAsync(
      () => Directory.systemTemp.createTemp('desky_theme_dialog_'),
    ))!;
    addTearDown(() => tester.runAsync(() async {
          if (await temp.exists()) await temp.delete(recursive: true);
        }));
    final store = CustomThemeStore(rootDirectory: () async => temp);
    final theme = _prebuilt();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          customThemeStoreProvider.overrideWithValue(store),
          customThemeCatalogProvider
              .overrideWith((ref) async => <CustomTheme>[theme]),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ThemeSelectionDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sistema', skipOffstage: false), findsNothing);
    // The custom-theme option ships disabled: no header, no buttons and no
    // tiles even when themes are installed.
    expect(find.text('Temas customizados'), findsNothing);
    expect(find.text('Criar'), findsNothing);
    expect(find.text('Importar'), findsNothing);
    expect(find.text('Meu tema'), findsNothing);
    expect(find.text('por Autor'), findsNothing);
    // Selecting is covered by theme_notifier_custom_test: tapping here would
    // rebuild activeCustomThemeProvider with real store I/O inside the fake
    // async zone, which never completes.
  });

  testWidgets(
      'preset tiles follow the active palette while the option is disabled',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    // Dark theme active; the catalog is empty (fresh install).
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keyThemePreset: 'amoled_lilac',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          customThemeCatalogProvider
              .overrideWith((ref) async => <CustomTheme>[]),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ThemeSelectionDialog()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // The custom-theme option is disabled in this release: the create/import
    // header is not offered, only the built-in presets.
    expect(find.text('Criar'), findsNothing);
    expect(find.text('Importar'), findsNothing);
    expect(find.text('Temas customizados'), findsNothing);

    // Light preset tiles must use the ACTIVE palette chrome (dark surface),
    // not the preset's own light surface.
    await tester.ensureVisible(find.text('Lilás Diurno', skipOffstage: false));
    await tester.pumpAndSettle();
    final tileContainer = tester.widget<Container>(
      find
          .ancestor(
            of: find.text('Lilás Diurno', skipOffstage: false),
            matching: find.byType(Container),
          )
          .first,
    );
    final decoration = tileContainer.decoration! as BoxDecoration;
    expect(decoration.color, DeskyThemePalette.amoledLilac.surface);
  });
}
