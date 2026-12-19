import 'package:desky/core/theme/app_theme.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // The desktop scrollbar thumb used to be the 8px framework default, which
  // users reported as too narrow to grab with the mouse (issue #5).
  test('scrollbar theme ships a thumb wide enough to grab', () {
    final theme = AppTheme.buildTheme(DeskyThemePalette.midnightNavy);
    final scrollbar = theme.scrollbarTheme;
    expect(scrollbar, isNotNull);

    final resting = scrollbar.thickness!.resolve(const <WidgetState>{})!;
    final hovered =
        scrollbar.thickness!.resolve(const <WidgetState>{WidgetState.hovered})!;
    final dragged =
        scrollbar.thickness!.resolve(const <WidgetState>{WidgetState.dragged})!;

    expect(resting, greaterThanOrEqualTo(10.0));
    expect(hovered, greaterThan(resting));
    expect(dragged, greaterThanOrEqualTo(hovered));
    expect(scrollbar.minThumbLength! >= 48, isTrue);
  });

  test('every preset theme ships the accessible scrollbar', () {
    for (final palette in DeskyThemePalette.presets) {
      final theme = AppTheme.buildTheme(palette);
      expect(
        theme.scrollbarTheme.minThumbLength,
        greaterThanOrEqualTo(48),
        reason: '${palette.id} must keep the wider thumb',
      );
    }
  });
}
