import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  CustomTheme buildTheme({String? id, String name = 'Tema'}) =>
      CustomTheme.create(
        id: id,
        name: name,
        author: '  Autor\u200b\n  Desky  ',
        palette: DeskyThemePalette.amoledLilac,
        fonts: const CustomThemeFonts(
          body: CustomThemeFont(family: 'Body'),
          display: CustomThemeFont(family: 'Display'),
          timer: CustomThemeFont(family: 'Timer'),
        ),
        background: const CustomThemeBackground.preset('aurora'),
        navigation: CustomThemeNavigation.transparent,
        assets: <CustomThemeAsset>[
          CustomThemeAsset(path: 'assets/a.ttf', bytes: <int>[0, 1, 0, 0]),
        ],
      );

  test('sanitizes metadata and owns immutable asset bytes', () {
    final source = <int>[0, 1, 0, 0];
    final theme = CustomTheme.create(
      name: '  Meu\n Tema\u200b ',
      author: 'Autor',
      palette: DeskyThemePalette.amoledLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.preset('theme'),
      navigation: CustomThemeNavigation.solid,
      assets: <CustomThemeAsset>[
        CustomThemeAsset(path: 'assets/a.ttf', bytes: source),
      ],
    );
    source[0] = 9;

    expect(theme.name, 'Meu Tema');
    expect(theme.author, 'Autor');
    expect(theme.assets['assets/a.ttf']!.bytes, <int>[0, 1, 0, 0]);
    expect(
      () => theme.assets['assets/a.ttf']!.bytes[0] = 8,
      throwsUnsupportedError,
    );
    expect(
      () => theme.assets['x'] = theme.assets.values.first,
      throwsUnsupportedError,
    );
  });

  test('derives a stable UUID from content and changes it with content', () {
    final first = buildTheme(name: 'Mesmo');
    final second = buildTheme(name: 'Mesmo');
    final changed = buildTheme(name: 'Diferente');

    expect(first.id, second.id);
    expect(first.contentHash, second.contentHash);
    expect(isCustomThemeUuid(first.id), isTrue);
    expect(changed.id, isNot(first.id));
    expect(first, second);
    expect(changed, isNot(first));
  });

  test('preserves a supplied UUID and exposes every palette token', () {
    const id = '123e4567-e89b-42d3-a456-426614174000';
    final theme = buildTheme(id: id.toUpperCase());
    final manifest = theme.toManifest();

    expect(theme.id, id);
    expect(theme.palette.id, id);
    expect(theme.palette.nameKey, theme.name);
    expect(theme.author, 'Autor Desky');
    expect(manifest['format'], 'desky.theme');
    expect(manifest['schemaVersion'], 1);
    expect((manifest['palette']! as Map<String, Object?>).length, 19);
    expect(
      (manifest['palette']! as Map<String, Object?>)['background'],
      '#000000',
    );
    expect(theme.assets.values.single.sha256, hasLength(64));
  });

  test('rejects duplicate asset paths case-insensitively', () {
    expect(
      () => CustomTheme.create(
        name: 'Tema',
        author: 'Autor',
        palette: DeskyThemePalette.amoledLilac,
        fonts: const CustomThemeFonts(
          body: CustomThemeFont(family: 'Body'),
          display: CustomThemeFont(family: 'Display'),
          timer: CustomThemeFont(family: 'Timer'),
        ),
        background: const CustomThemeBackground.preset('theme'),
        navigation: CustomThemeNavigation.solid,
        assets: <CustomThemeAsset>[
          CustomThemeAsset(path: 'assets/A.ttf', bytes: <int>[1]),
          CustomThemeAsset(path: 'ASSETS/a.TTF', bytes: <int>[2]),
        ],
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });
}
