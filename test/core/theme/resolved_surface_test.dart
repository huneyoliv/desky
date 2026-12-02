import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:desky/core/theme/resolved_surface.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';

void main() {
  group('ResolvedSurface.decoration', () {
    test('solid style uses fallback when no fill defined', () {
      final surface = ThemeSurface(style: SurfaceStyle.solid);
      final decoration = ResolvedSurface.decoration(
          surface, DeskyThemePalette.midnightNavy.surface);
      expect(decoration!.color, DeskyThemePalette.midnightNavy.surface);
    });

    test('transparent style returns null decoration', () {
      final decoration = ResolvedSurface.decoration(
          const ThemeSurface(style: SurfaceStyle.transparent),
          DeskyThemePalette.midnightNavy.surface);
      expect(decoration, isNull);
      expect(ResolvedSurface.wantsBlur(
          const ThemeSurface(style: SurfaceStyle.transparent)), isFalse);
    });

    test('frosted glass keeps fill with opacity and border', () {
      final surface = const ThemeSurface(
            style: SurfaceStyle.frosted,
            fillColor: '#000000',
            fillOpacity: 0.3,
            blurSigma: 18.0,
            borderColor: '#FFFFFF',
            borderOpacity: 0.1,
            borderWidth: 1.0,
          );
      expect(ResolvedSurface.wantsBlur(surface), isTrue);
      final decoration = ResolvedSurface.decoration(
          surface, DeskyThemePalette.midnightNavy.surface)!;
      expect(decoration.color!.alpha, 77);
      expect((decoration.border! as Border).top.color.alpha, 26);
    });

    test('gradient and radius are preserved', () {
      final surface = const ThemeSurface(
            style: SurfaceStyle.gradient,
            gradient: ['#FF00FF', '#00FF00'],
            radius: 16.0,
          );
      final decoration = ResolvedSurface.decoration(
          surface, DeskyThemePalette.midnightNavy.surface)!;
      final gradient = decoration.gradient! as LinearGradient;
      expect(gradient.colors.first, const Color(0xFFFF00FF));
      expect(gradient.colors.last, const Color(0xFF00FF00));
      expect((decoration.borderRadius! as BorderRadius).topLeft.x, 16.0);
    });
  });

  group('ResolvedSurface.glassSurface', () {
    testWidgets('frosted surface wraps child in BackdropFilter', (tester) async {
      const surface = ThemeSurface(
            style: SurfaceStyle.frosted,
            fillColor: '#000000',
            fillOpacity: 0.3,
            blurSigma: 12.0,
          );
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            fit: StackFit.expand,
            children: [
              const ColoredBox(color: Color(0xFF336699)),
              ResolvedSurface.glassSurface(
                surface: surface,
                fallbackColor: Colors.black,
                child: const Text('NITIDO'),
              ),
            ],
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(BackdropFilter), findsOneWidget);
      expect(find.text('NITIDO'), findsOneWidget);
    });

    testWidgets('transparent surface renders child without any layer',
        (tester) async {
      const surface = ThemeSurface(style: SurfaceStyle.transparent);
      await tester.pumpWidget(
        MaterialApp(
          home: ResolvedSurface.glassSurface(
            surface: surface,
            fallbackColor: Colors.black,
            child: const Text('LIVRE'),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(BackdropFilter), findsNothing);
      expect(find.text('LIVRE'), findsOneWidget);
    });
  });
}