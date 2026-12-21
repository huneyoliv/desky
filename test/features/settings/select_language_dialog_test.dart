import 'package:desky/core/localization/app_translation.dart';
import 'package:desky/core/theme/app_theme.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:desky/features/settings/settings_notifier.dart';
import 'package:desky/features/settings/widgets/select_language_dialog.dart';
import 'package:desky/features/settings/theme_notifier.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  // A fast double-tap on a language used to run the async handler twice and
  // the second Navigator.pop closed the screen BEHIND the dialog, leaving the
  // window black.
  testWidgets('double-tapping a language pops only the dialog', (tester) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keyThemePreset: 'amoled_lilac',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appTranslationProvider.overrideWith(
            (ref) => _FakeAppTranslationNotifier(ref)
              ..state = const AppTranslation(languageCode: 'pt'),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: AppTheme.buildTheme(ref.watch(themeNotifierProvider)),
            home: Scaffold(
              body: Column(
                children: [
                  const Text('base screen'),
                  Center(
                    child: Builder(
                      builder: (context) => ElevatedButton(
                        onPressed: () => SelectLanguageDialog.show(context),
                        child: const Text('Abrir idiomas'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abrir idiomas'));
    await tester.pumpAndSettle();
    expect(find.byType(SelectLanguageDialog), findsOneWidget);

    // Two rapid taps with no pump between them: the second must be ignored.
    await tester.tap(find.text('English (US)'));
    await tester.tap(find.text('English (US)'));
    await tester.pumpAndSettle();

    // Exactly one pop happened: the dialog route closed and the screen
    // BEHIND it is still intact (this is what used to go black).
    expect(find.text('base screen'), findsOneWidget);
    expect(find.byType(SelectLanguageDialog), findsNothing);
    expect(find.byType(ElevatedButton), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Turkish is offered and persists as the selected language', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      SettingsRepository.keyThemePreset: 'amoled_lilac',
    });
    final prefs = await SharedPreferences.getInstance();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          sharedPreferencesProvider.overrideWithValue(prefs),
          appTranslationProvider.overrideWith(
            (ref) => _FakeAppTranslationNotifier(ref)
              ..state = const AppTranslation(languageCode: 'pt'),
          ),
        ],
        child: Consumer(
          builder: (context, ref, _) => MaterialApp(
            theme: AppTheme.buildTheme(ref.watch(themeNotifierProvider)),
            home: Scaffold(
              body: Center(
                child: Builder(
                  builder: (context) => ElevatedButton(
                    onPressed: () => SelectLanguageDialog.show(context),
                    child: const Text('Abrir idiomas'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.text('Abrir idiomas'));
    await tester.pumpAndSettle();

    // Turkish is the last entry: bring it into view first.
    await tester.dragUntilVisible(
      find.text('Türkçe'),
      find.byType(ListView),
      const Offset(0, -120),
    );
    await tester.pumpAndSettle();
    expect(find.text('Türkçe'), findsWidgets);

    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();

    expect(prefs.getString(SettingsRepository.keyLanguage), 'tr');
    expect(find.byType(SelectLanguageDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
