import 'dart:io';

import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:flutter_test/flutter_test.dart';

const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];
const _uuid = '123e4567-e89b-42d3-a456-426614174000';

CustomTheme _theme({String id = _uuid, String name = 'Tema'}) =>
    CustomTheme.create(
      id: id,
      name: name,
      author: 'Autor',
      palette: DeskyThemePalette.amoledLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body', asset: 'assets/body.ttf'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.image('assets/wallpaper.png'),
      navigation: CustomThemeNavigation.transparent,
      assets: [
        CustomThemeAsset(path: 'assets/wallpaper.png', bytes: _png),
        CustomThemeAsset(path: 'assets/body.ttf', bytes: _font),
      ],
    );

void main() {
  late Directory temp;
  late CustomThemeStore store;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('desky_theme_store_');
    store = CustomThemeStore(rootDirectory: () async => temp);
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('installs, deduplicates and reloads complete themes', () async {
    final theme = _theme();
    final installed = await store.installTheme(theme);
    expect(installed.deduplicated, isFalse);
    expect(installed.theme.id, _uuid);

    final duplicate = await store.installTheme(theme);
    expect(duplicate.deduplicated, isTrue);
    expect((await store.listThemes()).length, 1);

    final restarted = CustomThemeStore(rootDirectory: () async => temp);
    final loaded = await restarted.load(_uuid);
    expect(loaded, isNotNull);
    expect(loaded!.contentHash, theme.contentHash);
    expect(loaded.name, 'Tema');
    expect(loaded.palette.id, _uuid);

    final wallpaper = await restarted.assetFile(loaded, 'assets/wallpaper.png');
    expect(wallpaper, isNotNull);
    expect(await wallpaper!.readAsBytes(), _png);
    expect(await restarted.assetFile(loaded, '../wallpaper.png'), isNull);
    expect(await restarted.assetFile(loaded, 'assets/missing.png'), isNull);
  });

  test('collision creates a new id without overwriting the original', () async {
    final original = _theme();
    await store.installTheme(original);
    final changed = _theme(name: 'Outro tema');
    final installed = await store.installTheme(changed);

    expect(installed.deduplicated, isFalse);
    expect(installed.theme.id, isNot(original.id));
    expect((await store.listThemes()).length, 2);
    expect((await store.load(original.id))!.name, 'Tema');
    expect((await store.load(installed.theme.id))!.name, 'Outro tema');
  });

  test(
      'exports and imports self-contained packages without changing the source',
      () async {
    final theme = _theme();
    await store.installTheme(theme);
    final destination = '${temp.path}/export.dky';
    await store.exportTheme(theme.id, destination);

    final source = File(destination);
    final before = await source.readAsBytes();
    final result = await store.importDky(destination);
    expect(result.deduplicated, isTrue);
    expect(result.theme.contentHash, theme.contentHash);
    expect(await source.readAsBytes(), before);

    final decoded = DkyCodec.decode(before);
    expect(decoded.contentHash, theme.contentHash);
    expect(decoded.assets['assets/body.ttf']!.bytes, _font);

    await expectLater(
      () => store.exportTheme(theme.id, destination),
      throwsStateError,
    );
    expect(await source.readAsBytes(), before);
  });

  test('missing installed theme and invalid asset paths are safe', () async {
    expect(await store.load(_uuid), isNull);
    final theme = _theme();
    expect(await store.assetFile(theme, '/absolute.png'), isNull);
    await expectLater(
      () => store.exportTheme(_uuid, '${temp.path}/missing.dky'),
      throwsStateError,
    );
  });
}
