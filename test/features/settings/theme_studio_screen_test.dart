import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _initialSpec() => DkyCodec.initialSpecFromPalette(
  DeskyThemePalette.midnightNavy,
  name: 'Teste Studio',
  author: 'Autor',
);

void main() {
  // PENDENCIA (Theme Studio): widget test da tela completa trava no
  // FakeAsync (IO real dos providers do shell). Sera habilitado junto
  // do escopo-demo aninhado dentro do preview (dados demonstrativos).

  test('controller groups continuous slider mutations into one undo step',
      () {
    final controller = ThemeStudioController(initial: _initialSpec());
    final base = controller.draft;

    controller.mutate(
      (spec) => spec.copyWith(version: spec.version + 1),
      group: 'version',
    );
    controller.mutate(
      (spec) => spec.copyWith(version: spec.version + 1),
      group: 'version',
    );
    expect(controller.state.draft.version, base.version + 2);
    expect(controller.state.canUndo, isTrue);

    controller.undo();
    // Both grouped edits collapse into a single history entry.
    expect(controller.state.draft.version, base.version);
  });

  test('resources and spec are restored together by undo and redo', () {
    final source = Uint8List.fromList(<int>[1, 2, 3]);
    final controller = ThemeStudioController(
      initial: _initialSpec(),
      initialResources: <String, List<int>>{'assets/images/base.png': source},
    );
    addTearDown(controller.dispose);
    source[0] = 9;
    expect(controller.resources['assets/images/base.png'], <int>[1, 2, 3]);

    final original = controller.spec;
    controller.putResource(
      'assets/images/new.png',
      <int>[4, 5, 6],
      updateSpec: (spec) => spec.copyWith(version: spec.version + 1),
    );
    expect(controller.spec.version, original.version + 1);
    expect(controller.resources['assets/images/new.png'], <int>[4, 5, 6]);
    expect(controller.state.dirty, isTrue);

    controller.undo();
    expect(controller.spec.version, original.version);
    expect(controller.resources.containsKey('assets/images/new.png'), isFalse);
    expect(controller.state.dirty, isFalse);

    controller.redo();
    expect(controller.spec.version, original.version + 1);
    expect(controller.resources['assets/images/new.png'], <int>[4, 5, 6]);
  });

  test('removing a resource clears global, per-screen and font references', () {
    const wallpaperId = 'assets/images/shared.png';
    const otherId = 'assets/images/other.png';
    const fontId = 'assets/fonts/timer.ttf';
    final base = _initialSpec();
    final typography = Map.of(base.typography);
    typography[TypographyRole.timer] = const TextStyleSpec(fontAssetId: fontId);
    final spec = ThemeSpec(
      id: base.id,
      name: base.name,
      author: base.author,
      description: base.description,
      version: base.version,
      basePresetId: base.basePresetId,
      palette: base.palette,
      typography: typography,
      wallpaper: const ThemeWallpaper(
        kind: 'image',
        assetId: wallpaperId,
        perScreen: <String, ThemeWallpaper>{
          'screen.timer': ThemeWallpaper(kind: 'image', assetId: otherId),
          'screen.other': ThemeWallpaper(kind: 'video', assetId: wallpaperId),
        },
      ),
      surfaces: base.surfaces,
      overrides: base.overrides,
      screenOverrides: base.screenOverrides,
    );
    final controller = ThemeStudioController(
      initial: spec,
      initialResources: const <String, List<int>>{
        wallpaperId: <int>[1],
        otherId: <int>[2],
        fontId: <int>[3],
      },
    );
    addTearDown(controller.dispose);

    controller.removeResource(wallpaperId);
    expect(controller.resources.containsKey(wallpaperId), isFalse);
    expect(controller.spec.wallpaper.kind, 'color');
    expect(controller.spec.wallpaper.assetId, isNull);
    expect(
      controller.spec.wallpaper.perScreen['screen.other']!.kind,
      'color',
    );
    expect(
      controller.spec.wallpaper.perScreen['screen.other']!.assetId,
      isNull,
    );
    expect(
      controller.spec.wallpaper.perScreen['screen.timer']!.assetId,
      otherId,
    );
    expect(
      controller.spec.typography[TypographyRole.timer]!.fontAssetId,
      fontId,
    );
    expect(controller.resources.containsKey(fontId), isTrue);

    controller.undo();
    expect(controller.resources[wallpaperId], <int>[1]);
    expect(controller.spec.wallpaper.assetId, wallpaperId);
    expect(
      controller.spec.wallpaper.perScreen['screen.other']!.assetId,
      wallpaperId,
    );
    expect(
      controller.spec.typography[TypographyRole.timer]!.fontAssetId,
      fontId,
    );
    controller.redo();
    expect(controller.spec.wallpaper.assetId, isNull);

    controller.removeResource(fontId);
    expect(controller.resources.containsKey(fontId), isFalse);
    expect(
      controller.spec.typography[TypographyRole.timer]!.fontAssetId,
      isNull,
    );
    controller.undo();
    expect(controller.resources[fontId], <int>[3]);
    expect(
      controller.spec.typography[TypographyRole.timer]!.fontAssetId,
      fontId,
    );
  });

  test('busy operations are exclusive and stale revisions cannot be saved',
      () async {
    final controller = ThemeStudioController(initial: _initialSpec());
    addTearDown(controller.dispose);
    final completer = Completer<void>();
    var secondCallbackRan = false;

    final operation = controller.runExclusive(
      (_) => completer.future,
    );
    expect(controller.state.busy, isTrue);
    expect(
      await controller.runExclusive((_) async => secondCallbackRan = true),
      isFalse,
    );
    expect(secondCallbackRan, isFalse);

    controller.mutate((spec) => spec.copyWith(version: spec.version + 1));
    expect(controller.markSaved(expectedRevision: 0), isFalse);
    expect(controller.state.dirty, isTrue);
    completer.complete();
    expect(await operation, isTrue);
    expect(controller.state.busy, isFalse);
    expect(controller.revision, 1);
    expect(controller.markSaved(expectedRevision: 1), isTrue);
    expect(controller.state.dirty, isFalse);
  });

  test('selecting null clears selection without creating history', () {
    final controller = ThemeStudioController(initial: _initialSpec());
    addTearDown(controller.dispose);
    controller.select('timer.digits');
    expect(controller.state.selection, 'timer.digits');
    controller.select(null);
    expect(controller.state.selection, isNull);
    expect(controller.state.canUndo, isFalse);
    expect(controller.revision, 0);
  });

  test('save via store installs the draft spec', () async {
    final temp = await Directory.systemTemp.createTemp('studio_save');
    addTearDown(() => temp.delete(recursive: true));
    final store = CustomThemeStore(rootDirectory: () async => temp);

    final draft = _initialSpec();
    await store.installSpec(draft);

    final loaded = await store.loadSpec(draft.id);
    expect(loaded, isNotNull);
    expect(loaded!.name, 'Teste Studio');
    expect(loaded.basePresetId, DeskyThemePalette.midnightNavy.id);
  });
}