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
import 'package:desky/features/settings/widgets/theme_selection_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  testWidgets('installed custom themes are listed and offered for creation',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 2000);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });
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
    // The custom section sits after the nine presets inside a ListView, so it
    // has to be scrolled into view before its widgets exist in the tree.
    await tester.scrollUntilVisible(
      find.text('Temas customizados'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    // The custom section is offered again: header, create/import actions and
    // one tile per installed theme.
    expect(find.text('Temas customizados'), findsOneWidget);
    expect(find.text('Criar'), findsOneWidget);
    expect(find.text('Importar'), findsOneWidget);
    expect(find.text('Meu tema'), findsOneWidget);
    expect(find.text('por Autor'), findsOneWidget);
    // Selecting is covered by theme_notifier_custom_test: tapping here would
    // rebuild activeCustomThemeProvider with real store I/O inside the fake
    // async zone, which never completes.
  });

  testWidgets('preset tiles follow the active palette', (tester) async {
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

    // With an empty catalog the section still offers the create/import header,
    // so the preset tiles are followed by the custom header row.
    await tester.scrollUntilVisible(
      find.text('Temas customizados'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pumpAndSettle();
    expect(find.text('Criar'), findsOneWidget);
    expect(find.text('Importar'), findsOneWidget);
    expect(find.text('Temas customizados'), findsOneWidget);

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
