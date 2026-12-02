import 'dart:io';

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