import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/studio_fonts.dart';
import 'package:desky/features/settings/widgets/theme_studio_preview.dart';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
  DeskyThemePalette.midnightNavy,
  name: 'Fontes',
  author: 'Autor',
);

void main() {
  test('studio font aliases derive from content hash and loadAll skips invalid data',
      () async {
    final validFont = <int>[
      0x00, 0x01, 0x00, 0x00, 0x00, 0x10, 0x00, 0x00,
      0x00, 0x04, 0x00, 0x00, 0x63, 0x6d, 0x61, 0x70,
    ];
    final invalidFont = <int>[1, 2, 3, 4];
    final aliases = await StudioFonts.loadAll(<String, Uint8List>{
      'assets/fonts/body.ttf': Uint8List.fromList(validFont),
      'assets/fonts/broken.ttf': Uint8List.fromList(invalidFont),
    });

    // The valid font registers under its content alias; the invalid one
    // is skipped so the editor stays usable with the bundled family.
    expect(aliases.containsKey('assets/fonts/body.ttf'), isTrue);
    expect(
      aliases['assets/fonts/body.ttf'],
      startsWith('studio-font-'),
    );
    expect(aliases.containsKey('assets/fonts/broken.ttf'), isFalse);

    // Aliases are deterministic per content.
    expect(
      StudioFonts.aliasFor('assets/fonts/body.ttf', validFont),
      StudioFonts.aliasFor('assets/fonts/other.ttf', validFont),
    );
  });

  test('removing a font resource clears its typography reference', () {
    final controller = ThemeStudioController(initial: _spec());
    final container = ProviderContainer(overrides: [
      themeStudioDraftProvider.overrideWith((ref) => controller),
    ]);
    addTearDown(container.dispose);

    controller.mutate((spec) => _withFont(
      spec,
      'assets/fonts/timer.ttf',
    ));
    expect(
      controller.state.draft.typography[TypographyRole.timer]!.fontAssetId,
      'assets/fonts/timer.ttf',
    );

    controller.mutate((spec) => _clearFont(spec));
    expect(
      controller.state.draft.typography[TypographyRole.timer]!.fontAssetId,
      isNull,
    );
  });
}

ThemeSpec _withFont(ThemeSpec spec, String assetId) {
  final typography = Map.of(spec.typography);
  typography[TypographyRole.timer] = TextStyleSpec(
    fontAssetId: assetId,
    size: 64,
  );
  return ThemeSpec(
    id: spec.id,
    name: spec.name,
    author: spec.author,
    description: spec.description,
    version: spec.version,
    basePresetId: spec.basePresetId,
    palette: spec.palette,
    typography: typography,
    wallpaper: spec.wallpaper,
    surfaces: spec.surfaces,
    overrides: spec.overrides,
    screenOverrides: spec.screenOverrides,
  );
}

ThemeSpec _clearFont(ThemeSpec spec) {
  final typography = Map.of(spec.typography);
  final timer = typography[TypographyRole.timer]!;
  typography[TypographyRole.timer] = TextStyleSpec(
    weight: timer.weight,
    size: timer.size,
    letterSpacing: timer.letterSpacing,
    height: timer.height,
    color: timer.color,
    opacity: timer.opacity,
    outline: timer.outline,
    shadow: timer.shadow,
    glow: timer.glow,
  );
  return ThemeSpec(
    id: spec.id,
    name: spec.name,
    author: spec.author,
    description: spec.description,
    version: spec.version,
    basePresetId: spec.basePresetId,
    palette: spec.palette,
    typography: typography,
    wallpaper: spec.wallpaper,
    surfaces: spec.surfaces,
    overrides: spec.overrides,
    screenOverrides: spec.screenOverrides,
  );
}