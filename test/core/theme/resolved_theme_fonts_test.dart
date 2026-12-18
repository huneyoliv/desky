import 'dart:io';

import 'package:desky/core/theme/app_text_styles.dart';
import 'package:desky/core/theme/app_theme.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/resolved_theme_fonts.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:flutter_test/flutter_test.dart';

const _uuidA = '123e4567-e89b-42d3-a456-426614174000';
const _uuidB = '89abcdef-1234-4321-8765-cba987654321';
const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

CustomTheme _theme(
  String id, {
  CustomThemeFont body = const CustomThemeFont(family: 'Body'),
  CustomThemeFont display = const CustomThemeFont(family: 'Display'),
  CustomThemeFont timer = const CustomThemeFont(family: 'Timer'),
}) =>
    CustomTheme.create(
      id: id,
      name: 'Tema $id',
      author: 'Autor',
      palette: DeskyThemePalette.midnightNavy,
      fonts: CustomThemeFonts(body: body, display: display, timer: timer),
      background: const CustomThemeBackground.preset('theme'),
      navigation: CustomThemeNavigation.solid,
    );

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('desky_resolved_fonts_');
    ResolvedThemeFonts.clearCache();
  });

  tearDown(() async {
    ResolvedThemeFonts.clearCache();
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  group('aliases', () {
    test('usam o formato desky-custom-<themeId8>-<role>', () {
      expect(
        ResolvedThemeFonts.aliasFor(_uuidA, 'body'),
        'desky-custom-123e4567-body',
      );
      expect(
        ResolvedThemeFonts.aliasFor(_uuidA, 'display'),
        'desky-custom-123e4567-display',
      );
      expect(
        ResolvedThemeFonts.aliasFor(_uuidA, 'timer'),
        'desky-custom-123e4567-timer',
      );
    });

    test('papeis diferentes e temas diferentes nao colidem', () {
      final aliases = <String>{};
      for (final role in const ['body', 'display', 'timer']) {
        aliases.add(ResolvedThemeFonts.aliasFor(_uuidA, role));
        aliases.add(ResolvedThemeFonts.aliasFor(_uuidB, role));
      }
      expect(aliases.length, 6);
      expect(
        ResolvedThemeFonts.aliasFor(_uuidA, 'body'),
        isNot(ResolvedThemeFonts.aliasFor(_uuidB, 'body')),
      );
    });
  });

  group('ResolvedThemeFonts.resolve', () {
    test('sem tema custom devolve fallback sem tocar em arquivos', () async {
      var calls = 0;
      final result = await ResolvedThemeFonts.resolve(
        null,
        assetFile: (_, __) async {
          calls++;
          return null;
        },
      );
      expect(calls, 0);
      expect(result.bodyFamily, isNull);
      expect(result.displayFamily, isNull);
      expect(result.timerFamily, isNull);
    });

    test('fontes sem asset ficam nas familias atuais', () async {
      var calls = 0;
      final result = await ResolvedThemeFonts.resolve(
        _theme(_uuidA),
        assetFile: (_, __) async {
          calls++;
          return null;
        },
      );
      expect(calls, 0);
      expect(result.bodyFamily, isNull);
      expect(result.displayFamily, isNull);
      expect(result.timerFamily, isNull);
    });

    test('asset ausente cai no fallback em silencio', () async {
      final theme = _theme(
        _uuidA,
        body: const CustomThemeFont(family: 'Body', asset: 'fonts/body.ttf'),
      );
      var calls = 0;
      final result = await ResolvedThemeFonts.resolve(
        theme,
        assetFile: (_, __) async {
          calls++;
          return null; // assetFile devolve null quando o arquivo sumiu.
        },
      );
      expect(calls, 1);
      expect(result.bodyFamily, isNull);
    });

    test('bytes invalidos (assinatura nao-fonte) caem no fallback', () async {
      final theme = _theme(
        _uuidA,
        body: const CustomThemeFont(family: 'Body', asset: 'fonts/body.ttf'),
        display: const CustomThemeFont(
            family: 'Display', asset: 'fonts/display.ttf'),
      );
      final pngFile = File('${temp.path}/body.ttf')..writeAsBytesSync(_png);
      final missing = File('${temp.path}/display.ttf');
      final result = await ResolvedThemeFonts.resolve(
        theme,
        assetFile: (_, asset) async =>
            asset == 'fonts/body.ttf' ? pngFile : missing,
      );
      expect(result.bodyFamily, isNull);
      expect(result.displayFamily, isNull);
    });

    test('fonte valida carrega sob o alias e fica em cache por (id, hash)',
        () async {
      final theme = _theme(
        _uuidA,
        body: const CustomThemeFont(family: 'Body', asset: 'fonts/body.ttf'),
      );
      final source = await File('assets/fonts/E1234.ttf').readAsBytes();
      final fontFile = File('${temp.path}/body.ttf')..writeAsBytesSync(source);
      var calls = 0;
      Future<File?> resolver(CustomTheme _, String __) async {
        calls++;
        return fontFile;
      }

      final first =
          await ResolvedThemeFonts.resolve(theme, assetFile: resolver);
      expect(first.bodyFamily, 'desky-custom-123e4567-body');
      expect(first.displayFamily, isNull);
      expect(first.timerFamily, isNull);

      // Cache por (id, hash): mesma fonte nao recarrega nem relê o arquivo.
      final second =
          await ResolvedThemeFonts.resolve(theme, assetFile: resolver);
      expect(second.bodyFamily, first.bodyFamily);
      expect(calls, 1);
    });

    test('temas diferentes carregam aliases distintos para os mesmos bytes',
        () async {
      final source = await File('assets/fonts/E1234.ttf').readAsBytes();
      var calls = 0;
      Future<File?> resolver(CustomTheme theme, String __) async {
        calls++;
        return File('${temp.path}/${theme.id}.ttf')..writeAsBytesSync(source);
      }

      final a = await ResolvedThemeFonts.resolve(
        _theme(
          _uuidA,
          body: const CustomThemeFont(family: 'Body', asset: 'fonts/body.ttf'),
        ),
        assetFile: resolver,
      );
      final b = await ResolvedThemeFonts.resolve(
        _theme(
          _uuidB,
          body: const CustomThemeFont(family: 'Body', asset: 'fonts/body.ttf'),
        ),
        assetFile: resolver,
      );
      expect(a.bodyFamily, 'desky-custom-123e4567-body');
      expect(b.bodyFamily, 'desky-custom-89abcdef-body');
      expect(calls, 2);
    });
  });

  group('AppTheme.buildTheme com tipografia', () {
    const typo = ResolvedThemeTypography(
      bodyFamily: 'desky-custom-123e4567-body',
      displayFamily: 'desky-custom-123e4567-display',
      timerFamily: 'desky-custom-123e4567-timer',
    );

    test('sem tipografia a saida e identica a atual', () {
      final theme = AppTheme.buildTheme(DeskyThemePalette.midnightNavy);
      expect(theme.textTheme.bodyMedium!.fontFamily, AppTextStyles.fontText);
      // Hoje o textTheme inteiro usa a familia de texto, inclusive display.
      expect(theme.textTheme.displayLarge!.fontFamily, AppTextStyles.fontText);
      expect(theme.textTheme.titleLarge!.fontFamily, AppTextStyles.fontText);
      expect(
        theme.appBarTheme.titleTextStyle!.fontFamily,
        AppTextStyles.fontDisplay,
      );
    });

    test('com tipografia body/display entram no tema', () {
      final theme = AppTheme.buildTheme(
        DeskyThemePalette.midnightNavy,
        typography: typo,
      );
      expect(
        theme.textTheme.bodyMedium!.fontFamily,
        'desky-custom-123e4567-body',
      );
      expect(
        theme.textTheme.displayLarge!.fontFamily,
        'desky-custom-123e4567-display',
      );
      expect(
        theme.textTheme.titleLarge!.fontFamily,
        'desky-custom-123e4567-display',
      );
      expect(
        theme.primaryTextTheme.bodyMedium!.fontFamily,
        'desky-custom-123e4567-body',
      );
      expect(
        theme.appBarTheme.titleTextStyle!.fontFamily,
        'desky-custom-123e4567-display',
      );
    });

    test('fonte do timer nao muda a preferencia atual do timer', () {
      final theme = AppTheme.buildTheme(
        DeskyThemePalette.midnightNavy,
        typography: typo,
      );
      // Nenhum papel do tema usa a familia do timer.
      for (final style in [
        theme.textTheme.bodyLarge,
        theme.textTheme.bodyMedium,
        theme.textTheme.bodySmall,
        theme.textTheme.displayLarge,
        theme.textTheme.titleLarge,
        theme.textTheme.labelSmall,
      ]) {
        expect(style!.fontFamily, isNot(typo.timerFamily));
      }
      // O estilo do timer continua exatamente como antes.
      expect(AppTextStyles.timerDisplay.fontFamily, AppTextStyles.fontTimer);
    });
  });
}
