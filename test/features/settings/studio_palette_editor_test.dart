import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/widgets/studio_palette_editor.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('palette groups cover every schema token exactly once', () {
    final shown = <String>[
      for (final group in studioPaletteGroups) ...group.tokens,
    ];
    expect(shown.toSet().length, shown.length,
        reason: 'a token is listed in more than one group');
    expect(shown.toSet(), themeSpecPaletteColorKeys.toSet());
    expect(shown.length, themeSpecPaletteColorKeys.length);
  });

  test('every token has a human label distinct from its identifier', () {
    for (final token in themeSpecPaletteColorKeys) {
      final label = studioPaletteTokenLabel(token);
      expect(label, isNotEmpty, reason: token);
      expect(label, isNot(token), reason: '$token has no localized label');
    }
  });

  test('preset palettes serialize to a complete schema palette', () {
    for (final preset in DeskyThemePalette.presets) {
      final palette = paletteColorsOf(preset, basePresetId: preset.id);
      expect(palette.keys.toSet(), themeSpecPaletteColorKeys.toSet(),
          reason: preset.id);
      for (final value in palette.values) {
        expect(RegExp(r'^#[0-9A-F]{6}$').hasMatch(value), isTrue,
            reason: '${preset.id}: $value');
      }
    }
  });
}
