import 'dart:io';
import 'dart:typed_data';

import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/custom_theme_store.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:desky/features/settings/theme_studio_controller.dart';
import 'package:desky/features/settings/widgets/theme_studio_preview.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

ThemeSpec _spec() => DkyCodec.initialSpecFromPalette(
  DeskyThemePalette.midnightNavy,
  name: 'Efeitos',
  author: 'Autor',
);

void main() {
  testWidgets('preview wallpaper renders effect layers from the draft spec',
      (tester) async {
    final spec = ThemeSpec(
      id: _spec().id,
      name: 'Efeitos',
      author: 'Autor',
      description: '',
      version: 1,
      basePresetId: 'midnight_navy',
      palette: _spec().palette,
      typography: const {},
      wallpaper: const ThemeWallpaper(
        kind: 'color',
        color: '#336699',
        blur: 4.0,
        dim: 0.3,
        overlayColor: '#0000FF',
      ),
      surfaces: const {},
      overrides: const {},
      screenOverrides: const {},
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith(
            (ref) => ThemeStudioController(initial: spec),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: ThemeStudioPreview(screenId: 'screen.timer')),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 300));

    // Effects from the spec appear as real layers: blur filter, dim
    // scrim and overlay color.
    expect(find.byType(ImageFiltered), findsOneWidget);
    expect(
      find.byWidgetPredicate((widget) =>
          widget is ColoredBox &&
          widget.color == Colors.black.withValues(alpha: 0.3)),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate((widget) =>
          widget is ColoredBox && widget.color == const Color(0xFF0000FF)),
      findsOneWidget,
    );
  });

  testWidgets('video wallpaper uses a placeholder instead of decoding bytes',
      (tester) async {
    final base = _spec();
    final spec = ThemeSpec(
      id: base.id,
      name: base.name,
      author: base.author,
      description: base.description,
      version: base.version,
      basePresetId: base.basePresetId,
      palette: base.palette,
      typography: base.typography,
      wallpaper: const ThemeWallpaper(
        kind: 'video',
        assetId: 'assets/videos/background.mp4',
      ),
      surfaces: base.surfaces,
      overrides: base.overrides,
      screenOverrides: base.screenOverrides,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          themeStudioDraftProvider.overrideWith(
            (ref) => ThemeStudioController(
              initial: spec,
              initialResources: const <String, List<int>>{
                'assets/videos/background.mp4': <int>[1, 2, 3, 4],
              },
            ),
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: PreviewWallpaper(screenId: 'screen.timer')),
        ),
      ),
    );
    await tester.pump();

    expect(find.byKey(const Key('studio-video-placeholder')), findsOneWidget);
    expect(find.byType(Image), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('installSpec with resources writes assets readable by the v2-aware load',
      () async {
    final temp = await Directory.systemTemp.createTemp('studio_assets');
    addTearDown(() => temp.delete(recursive: true));
    final store = CustomThemeStore(rootDirectory: () async => temp);

    final draft = _spec();
    final wallpaperBytes = Uint8List.fromList(<int>[
      0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a,
    ]);
    const assetId = 'assets/images/wall.png';
    final withWallpaper = ThemeSpec(
      id: draft.id,
      name: draft.name,
      author: draft.author,
      description: '',
      version: 1,
      basePresetId: draft.basePresetId,
      palette: draft.palette,
      typography: const {},
      wallpaper: const ThemeWallpaper(
          kind: 'image', assetId: assetId),
      surfaces: const {},
      overrides: const {},
      screenOverrides: const {},
    );

    await store.installSpec(
      withWallpaper,
      assets: {assetId: wallpaperBytes},
    );

    // The v2-aware load() returns the legacy view carrying the REAL
    // asset bytes so the v1 pipeline renders the image.
    final legacy = await store.load(draft.id);
    expect(legacy, isNotNull);
    expect(legacy!.background.kind, CustomThemeBackgroundKind.image);
    expect(legacy.assets[assetId]?.bytes, wallpaperBytes);
  });
}