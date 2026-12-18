import 'dart:io';

import 'package:archive/archive.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_signing.dart';
import 'package:desky/core/theme/theme_spec.dart';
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

ThemeSpec _spec({
  String id = _uuid,
  String name = 'Studio',
  String? wallpaperPath,
}) {
  final base = DkyCodec.initialSpecFromPalette(
    DeskyThemePalette.midnightNavy,
    name: name,
    author: 'Autor',
  );
  return ThemeSpec(
    id: id,
    name: name,
    author: base.author,
    description: base.description,
    version: base.version,
    basePresetId: base.basePresetId,
    palette: base.palette,
    typography: const {},
    wallpaper: wallpaperPath == null
        ? base.wallpaper
        : ThemeWallpaper(kind: 'image', assetId: wallpaperPath),
    surfaces: const {},
    overrides: const {},
    screenOverrides: const {},
  );
}

ThemeSigningService _testSigningService() => ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
      trustedSignerStorage: MemoryThemeTrustedSignerStorage(),
    );

void main() {
  late Directory temp;
  late CustomThemeStore store;
  late ThemeSigningService signing;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('desky_theme_store_');
    signing = _testSigningService();
    store = CustomThemeStore(
      rootDirectory: () async => temp,
      signingService: signing,
    );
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

    final restarted = CustomThemeStore(
      rootDirectory: () async => temp,
      signingService: _testSigningService(),
    );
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

    final decoded = await DkyCodec.decodeSignedSpec(
      before,
      signingService: signing,
    );
    expect(decoded.spec.name, 'Tema');
    expect(decoded.assets['assets/body.ttf'], _font);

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

  test('installSpec upserts a complete replacement and removes stale assets',
      () async {
    await store.installSpec(
      _spec(name: 'Antes', wallpaperPath: 'assets/images/old.png'),
      assets: const {'assets/images/old.png': _png},
    );
    final stale = File('${temp.path}/$_uuid/stale.txt');
    await stale.writeAsString('stale');

    await Future.wait([
      store.installSpec(
        _spec(name: 'Intermediario', wallpaperPath: 'assets/images/new.png'),
        assets: const {'assets/images/new.png': _png},
      ),
      store.installSpec(
        _spec(name: 'Depois', wallpaperPath: 'assets/images/new.png'),
        assets: const {'assets/images/new.png': _png},
      ),
    ]);

    final loaded = await store.loadSpec(_uuid);
    expect(loaded!.name, 'Depois');
    expect(loaded.wallpaper.assetId, 'assets/images/new.png');
    expect(await stale.exists(), isFalse);
    expect(
      await File('${temp.path}/$_uuid/assets/images/old.png').exists(),
      isFalse,
    );
    expect(
      await File('${temp.path}/$_uuid/assets/images/new.png').readAsBytes(),
      _png,
    );
    expect((await store.listThemes()).length, 1);
  });

  test('invalid editor updates preserve the previous installation', () async {
    await store.installSpec(_spec(name: 'Original'));

    await expectLater(
      () => store.installSpec(
        _spec(name: 'Invalido', wallpaperPath: 'assets/missing.png'),
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );
    await expectLater(
      () => store.installSpec(
        _spec(name: 'Invalido', wallpaperPath: 'assets/CON.png'),
        assets: const {'assets/CON.png': _png},
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );

    expect((await store.loadSpec(_uuid))!.name, 'Original');
    expect(
      await File('${temp.path}/$_uuid/theme.json').exists(),
      isTrue,
    );
  });

  test('legacy installs and spec installs share strict validation', () async {
    final invalid = CustomTheme.create(
      id: _uuid,
      name: 'Sem asset',
      author: 'Autor',
      palette: DeskyThemePalette.amoledLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.image('assets/missing.png'),
      navigation: CustomThemeNavigation.solid,
    );

    await expectLater(
      () => store.installTheme(invalid),
      throwsA(isA<CustomThemeValidationException>()),
    );
    expect(await store.load(_uuid), isNull);
  });

  test('spec upsert is allowed at count quota but a new theme is rejected',
      () async {
    await store.installSpec(_spec(name: 'Original'));
    for (var index = 0; index < CustomThemeStore.maxThemeCount - 1; index++) {
      final id = '123e4567-e89b-42d3-a456-'
          '${index.toString().padLeft(12, '0')}';
      await Directory('${temp.path}/$id').create();
    }

    await store.installSpec(_spec(name: 'Atualizado'));
    expect((await store.loadSpec(_uuid))!.name, 'Atualizado');
    await expectLater(
      () => store.installSpec(
        _spec(
          id: '123e4567-e89b-42d3-a456-426614174999',
          name: 'Excedente',
        ),
      ),
      throwsA(
        isA<CustomThemeValidationException>().having(
          (error) => error.message,
          'message',
          'Theme library is full.',
        ),
      ),
    );
  });

  test('exportSpec writes POSIX zip entries on every host', () async {
    const assetPath = 'assets/images/nested/wallpaper.png';
    await store.installSpec(
      _spec(wallpaperPath: assetPath),
      assets: const {assetPath: _png},
    );
    final destination = '${temp.path}/installed.dky';

    await store.exportSpec(_uuid, destination);

    final entries =
        ZipDecoder().decodeBytes(await File(destination).readAsBytes());
    expect(entries.map((entry) => entry.name), contains(assetPath));
    expect(entries.any((entry) => entry.name.contains('\\')), isFalse);
    final decoded = await DkyCodec.decodeSignedSpec(
      await File(destination).readAsBytes(),
      signingService: signing,
    );
    expect(decoded.spec.id, _uuid);
  });

  test('exportSpecDraft exports unsaved resources atomically', () async {
    const assetPath = 'assets/images/draft.png';
    final destination = '${temp.path}/draft.dky';
    final draft = _spec(name: 'Rascunho', wallpaperPath: assetPath);

    await store.exportSpecDraft(
      draft,
      destination,
      assets: const {assetPath: _png},
    );

    expect(await store.loadSpec(draft.id), isNull);
    final bytes = await File(destination).readAsBytes();
    final decoded = await DkyCodec.decodeSignedSpec(
      bytes,
      signingService: signing,
    );
    expect(decoded.spec.name, 'Rascunho');
    expect(
      ZipDecoder().decodeBytes(bytes).map((entry) => entry.name),
      contains(assetPath),
    );
    final before = await File(destination).readAsBytes();
    await expectLater(
      () => store.exportSpecDraft(
        draft,
        destination,
        assets: const {assetPath: _png},
      ),
      throwsStateError,
    );
    expect(await File(destination).readAsBytes(), before);
  });
}
