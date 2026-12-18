import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, Object?> _manifest() => <String, Object?>{
      'format': 'desky.theme',
      'schemaVersion': 2,
      'id': '123e4567-e89b-42d3-a456-426614174000',
      'name': 'Studio Theme',
      'author': 'Autor',
      'description': 'Descricao',
      'version': 3,
      'basePresetId': 'amoled_lilac',
      'palette': {
        'background': '#000000',
        'surface': '#0A0A0F',
        'surfaceLight': '#111118',
        'card': '#0D0D14',
        'border': '#1E1E2E',
        'primary': '#A78BFA',
        'primaryDark': '#6D4CA7',
        'primaryLight': '#CFD3F0',
        'accent': '#6D8DBA',
        'accentDark': '#4A6C98',
        'outline': '#483960',
        'textPrimary': '#F5F3FF',
        'textSecondary': '#A89FBD',
        'textMuted': '#837999',
        'heatmapL1': '#191225',
        'heatmapL2': '#311F4F',
        'heatmapL3': '#65439C',
        'heatmapL4': '#A78BFA',
      },
      'typography': {
        'app': {'size': 14.0, 'color': '#F5F3FF'},
        'timer': {
          'fontAssetId': 'assets/fonts/digital.ttf',
          'weight': 700,
          'size': 64.0,
          'color': '#FFFFFF',
          'outline': {
            'enabled': true,
            'color': '#000000',
            'width': 2.0,
            'opacity': 0.9
          },
          'shadow': {
            'color': '#000000',
            'opacity': 0.5,
            'offsetX': 0.0,
            'offsetY': 2.0,
            'blur': 6.0
          },
          'glow': {'color': '#A78BFA', 'radius': 12.0, 'opacity': 0.6},
        },
      },
      'wallpaper': {
        'kind': 'video',
        'assetId': 'assets/videos/loop.mp4',
        'fit': 'cover',
        'opacity': 0.9,
        'blur': 0.0,
        'dim': 0.2,
        'perScreen': {
          'screen.pdfReader': {'kind': 'color', 'color': '#000000'},
        },
      },
      'surfaces': {
        'surface.navigationBar': {
          'style': 'frosted',
          'fillColor': '#000000',
          'fillOpacity': 0.3,
          'blurSigma': 18.0,
          'tintColor': '#A78BFA',
          'tintOpacity': 0.1,
          'borderColor': '#FFFFFF',
          'borderOpacity': 0.1,
          'borderWidth': 1.0,
          'radius': 0.0,
        },
      },
      'overrides': {
        'timer.startButton': {'fillColor': '#FF00FF', 'radius': 24.0},
      },
      'screenOverrides': {
        'screen.timer': {
          'timer.startButton': {'fillColor': '#00FF00'},
        },
      },
    };

/// A spec where every editable field differs from the manifest defaults, so a
/// silently dropped field shows up as a failing assertion. `paletteBrightness`
/// is 'light' while the background stays '#000000' (the derived brightness
/// would be 'dark'), proving the explicit value wins over the derived one.
ThemeSpec _fullSpec() {
  final base = ThemeSpec.fromManifest(_manifest());
  return base.copyWith(
    name: 'Tema Completo',
    author: 'Autora',
    description: 'Descricao completa do tema',
    version: 7,
    basePresetId: 'ocean_blue',
    paletteBrightness: 'light',
    palette: <String, String>{
      ...base.palette,
      'primary': '#112233',
      'accent': '#445566',
    },
    typography: <TypographyRole, TextStyleSpec>{
      ...base.typography,
      TypographyRole.title: const TextStyleSpec(
        fontAssetId: 'assets/fonts/title.ttf',
        weight: 600,
        size: 28.0,
        color: '#0A0B0C',
      ),
    },
    wallpaper: const ThemeWallpaper(
      kind: 'image',
      assetId: 'assets/images/wall.png',
      opacity: 0.75,
      blur: 4.0,
      dim: 0.25,
      perScreen: <String, ThemeWallpaper>{
        'screen.timer': ThemeWallpaper(kind: 'color', color: '#101010'),
      },
    ),
    surfaces: <String, ThemeSurface>{
      ...base.surfaces,
      ThemeSurfaceIds.cards: const ThemeSurface(
        style: SurfaceStyle.solid,
        fillColor: '#202020',
        radius: 12.0,
      ),
    },
  );
}

void main() {
  test('spec roundtrip preserves every studio property', () {
    final spec = ThemeSpec.fromManifest(_manifest());
    final decoded = ThemeSpec.fromManifest(spec.toManifest());

    expect(decoded.id, spec.id);
    expect(decoded.version, 3);
    expect(decoded.basePresetId, 'amoled_lilac');
    expect(decoded.palette['primary'], '#A78BFA');
    expect(decoded.typography[TypographyRole.timer]!.fontAssetId,
        'assets/fonts/digital.ttf');
    expect(decoded.typography[TypographyRole.timer]!.outline!.width, 2.0);
    expect(decoded.typography[TypographyRole.timer]!.glow!.radius, 12.0);
    expect(decoded.wallpaper.kind, 'video');
    expect(decoded.wallpaper.forScreen('screen.pdfReader').kind, 'color');
    expect(decoded.wallpaper.forScreen('screen.timer').kind, 'video');
    final nav = decoded.surfaces[ThemeSurfaceIds.navigationBar]!;
    expect(nav.style, SurfaceStyle.frosted);
    expect(nav.blurSigma, 18.0);
    expect(nav.fillOpacity, 0.3);
  });

  test('overrideFor honors global then screen inheritance', () {
    final spec = ThemeSpec.fromManifest(_manifest());

    expect(
      spec.overrideFor(
          componentId: 'timer.startButton',
          property: 'fillColor',
          screenId: 'screen.timer'),
      '#00FF00',
    );
    expect(
      spec.overrideFor(
          componentId: 'timer.startButton',
          property: 'fillColor',
          screenId: 'screen.pdfReader'),
      '#FF00FF',
    );
    expect(
      spec.overrideFor(componentId: 'timer.startButton', property: 'radius'),
      24.0,
    );
    expect(
      spec.overrideFor(componentId: 'timer.digits', property: 'fillColor'),
      isNull,
    );
  });

  test('rejects wrong format, schema and invalid colors', () {
    final badFormat = _manifest()..['format'] = 'other';
    expect(() => ThemeSpec.fromManifest(badFormat),
        throwsA(isA<ThemeSpecValidationException>()));

    final badSchema = _manifest()..['schemaVersion'] = 99;
    expect(() => ThemeSpec.fromManifest(badSchema),
        throwsA(isA<ThemeSpecValidationException>()));

    final badColor = _manifest();
    (badColor['palette'] as Map)['primary'] = 'roxo';
    expect(() => ThemeSpec.fromManifest(badColor),
        throwsA(isA<ThemeSpecValidationException>()));

    final badBlur = _manifest();
    ((badBlur['surfaces'] as Map)['surface.navigationBar']
        as Map)['blurSigma'] = 999;
    expect(() => ThemeSpec.fromManifest(badBlur),
        throwsA(isA<ThemeSpecValidationException>()));
  });

  test('sanitizes metadata and enforces asset reference rules', () {
    final manifest = _manifest();
    manifest['name'] = '  Tema\u200b Studio  ';
    final spec = ThemeSpec.fromManifest(manifest);
    expect(spec.name, 'Tema Studio');

    final badRef = _manifest();
    ((badRef['typography'] as Map)['timer'] as Map)['fontAssetId'] =
        'C:/fonts/evil.ttf';
    expect(() => ThemeSpec.fromManifest(badRef),
        throwsA(isA<ThemeSpecValidationException>()));
  });

  test('copyWith roundtrip preserves every editable field', () {
    final spec = _fullSpec();
    final round = spec.copyWith();
    final touched = spec.copyWith(author: 'Outra Pessoa');

    for (final copy in <ThemeSpec>[round, touched]) {
      // Identity and metadata.
      expect(copy.id, spec.id);
      expect(copy.name, 'Tema Completo');
      expect(copy.description, 'Descricao completa do tema');
      expect(copy.version, 7);
      expect(copy.basePresetId, 'ocean_blue');
      expect(copy.sourceSchemaVersion, 2);

      // The palette and its brightness must survive (they used to be dropped).
      expect(copy.paletteBrightness, 'light');
      expect(copy.effectivePaletteBrightness, 'light');
      expect(copy.palette['primary'], '#112233');
      expect(copy.palette['accent'], '#445566');
      expect(copy.palette['background'], '#000000');
      expect(copy.palette.length, spec.palette.length);
      expect(copy.palette.length, 18);

      // Typography keeps every role, including the imported font.
      expect(copy.typography.length, 3);
      expect(copy.typography[TypographyRole.title]!.fontAssetId,
          'assets/fonts/title.ttf');
      expect(copy.typography[TypographyRole.title]!.weight, 600);
      expect(copy.typography[TypographyRole.title]!.size, 28.0);
      expect(copy.typography[TypographyRole.title]!.color, '#0A0B0C');
      expect(copy.typography[TypographyRole.timer]!.outline!.width, 2.0);
      expect(copy.typography[TypographyRole.app]!.size, 14.0);

      // Wallpaper and its per-screen overrides.
      expect(copy.wallpaper.kind, 'image');
      expect(copy.wallpaper.assetId, 'assets/images/wall.png');
      expect(copy.wallpaper.opacity, 0.75);
      expect(copy.wallpaper.blur, 4.0);
      expect(copy.wallpaper.dim, 0.25);
      expect(copy.wallpaper.forScreen('screen.timer').kind, 'color');
      expect(copy.wallpaper.forScreen('screen.groups').kind, 'image');

      // Surfaces, overrides and screen overrides.
      expect(copy.surfaces.length, 2);
      expect(copy.surfaces[ThemeSurfaceIds.navigationBar]!.style,
          SurfaceStyle.frosted);
      expect(copy.surfaces[ThemeSurfaceIds.navigationBar]!.blurSigma, 18.0);
      expect(copy.surfaces[ThemeSurfaceIds.cards]!.style, SurfaceStyle.solid);
      expect(copy.surfaces[ThemeSurfaceIds.cards]!.radius, 12.0);
      expect(
        copy.overrideFor(
            componentId: 'timer.startButton', property: 'fillColor'),
        '#FF00FF',
      );
      expect(
        copy.overrideFor(
            componentId: 'timer.startButton',
            property: 'fillColor',
            screenId: 'screen.timer'),
        '#00FF00',
      );
    }

    // Only the touched field changed; the original stays untouched.
    expect(touched.author, 'Outra Pessoa');
    expect(touched.name, spec.name);
    expect(spec.author, 'Autora');
    expect(identical(spec, round), isFalse);
  });

  test('withPaletteColor changes exactly one token', () {
    final spec = _fullSpec();
    final next = spec.withPaletteColor('primary', '#00AA55');

    expect(identical(spec, next), isFalse);
    expect(next.palette['primary'], '#00AA55');
    // The original spec is never mutated.
    expect(spec.palette['primary'], '#112233');

    // Every other token and every other ThemeSpec field is untouched.
    expect(next.palette.length, spec.palette.length);
    expect(next.palette['accent'], spec.palette['accent']);
    expect(next.palette['background'], spec.palette['background']);
    expect(next.paletteBrightness, spec.paletteBrightness);
    expect(next.id, spec.id);
    expect(next.name, spec.name);
    expect(next.author, spec.author);
    expect(next.description, spec.description);
    expect(next.version, spec.version);
    expect(next.basePresetId, spec.basePresetId);
    expect(next.typography.length, spec.typography.length);
    expect(next.wallpaper.kind, spec.wallpaper.kind);
    expect(next.surfaces.length, spec.surfaces.length);
    expect(next.overrides, spec.overrides);
    expect(next.screenOverrides, spec.screenOverrides);

    // The change reaches the serialized manifest.
    final palette = next.toManifest()['palette'] as Map;
    expect(palette, containsPair('primary', '#00AA55'));
    expect(palette, containsPair('accent', '#445566'));
  });

  test('withPaletteColor rejects unknown and empty tokens', () {
    final spec = _fullSpec();

    expect(
      () => spec.withPaletteColor('notAToken', '#FFFFFF'),
      throwsA(isA<ThemeSpecValidationException>().having(
          (e) => e.message, 'message', contains('Unknown palette token'))),
    );
    expect(
      () => spec.withPaletteColor('', '#FFFFFF'),
      throwsA(isA<ThemeSpecValidationException>()),
    );

    // A rejected call leaves no trace behind.
    expect(spec.palette.containsKey('notAToken'), isFalse);
    expect(spec.palette.length, 18);
    expect(spec.palette.keys, everyElement(isIn(themeSpecPaletteColorKeys)));
  });

  test('withPaletteColor accepts every key of the 18-token palette', () {
    expect(themeSpecPaletteColorKeys.length, 18);

    var spec = ThemeSpec.fromManifest(_manifest())
        .copyWith(palette: const <String, String>{});
    for (final token in themeSpecPaletteColorKeys) {
      final before = spec.palette.length;
      spec = spec.withPaletteColor(token, '#010203');
      expect(spec.palette[token], '#010203', reason: 'token $token');
      expect(spec.palette.length, before + 1, reason: 'token $token');
    }

    expect(spec.palette.length, 18);
    expect(spec.palette.keys, containsAll(themeSpecPaletteColorKeys));
    // Non-palette fields survive the whole loop.
    expect(spec.name, 'Studio Theme');
    expect(spec.typography[TypographyRole.timer]!.fontAssetId,
        'assets/fonts/digital.ttf');
  });

  test('withTypographyRole sets, replaces and removes roles', () {
    final spec = _fullSpec();
    const body = TextStyleSpec(size: 15.0, color: '#222222');

    final added = spec.withTypographyRole(TypographyRole.body, body);
    expect(added.typography[TypographyRole.body]!.size, 15.0);
    expect(added.typography[TypographyRole.body]!.color, '#222222');
    // Sibling roles and the original draft are untouched.
    expect(added.typography[TypographyRole.timer]!.fontAssetId,
        'assets/fonts/digital.ttf');
    expect(added.typography.length, spec.typography.length + 1);
    expect(spec.typography.containsKey(TypographyRole.body), isFalse);

    const bigger = TextStyleSpec(size: 22.0);
    final replaced = added.withTypographyRole(TypographyRole.body, bigger);
    expect(replaced.typography[TypographyRole.body]!.size, 22.0);
    expect(replaced.typography[TypographyRole.body]!.color, isNull);
    expect(replaced.typography.length, added.typography.length);
    expect(added.typography[TypographyRole.body]!.size, 15.0);

    final removed = replaced.withTypographyRole(TypographyRole.body, null);
    expect(removed.typography.containsKey(TypographyRole.body), isFalse);
    expect(removed.typography.containsKey(TypographyRole.timer), isTrue);
    expect(removed.typography.length, replaced.typography.length - 1);
    expect(removed.typography[TypographyRole.title]!.fontAssetId,
        'assets/fonts/title.ttf');
  });

  test('typography roles survive a manifest roundtrip', () {
    final spec = _fullSpec()
        .withTypographyRole(
            TypographyRole.navigation,
            const TextStyleSpec(
                weight: 500, size: 13.0, letterSpacing: 0.5, color: '#ABCDEF'))
        .withTypographyRole(
            TypographyRole.number,
            const TextStyleSpec(
                fontAssetId: 'assets/fonts/numeric.otf',
                size: 42.0,
                color: '#00FF00',
                glow:
                    TextGlowSpec(color: '#00FF00', radius: 8.0, opacity: 0.4)));

    final decoded = ThemeSpec.fromManifest(spec.toManifest());

    final navigation = decoded.typography[TypographyRole.navigation]!;
    expect(navigation.weight, 500);
    expect(navigation.size, 13.0);
    expect(navigation.letterSpacing, 0.5);
    expect(navigation.color, '#ABCDEF');

    final number = decoded.typography[TypographyRole.number]!;
    expect(number.fontAssetId, 'assets/fonts/numeric.otf');
    expect(number.size, 42.0);
    expect(number.glow!.radius, 8.0);
    expect(number.glow!.opacity, 0.4);

    // Previously existing roles keep traveling through the manifest.
    expect(decoded.typography[TypographyRole.timer]!.outline!.width, 2.0);
    expect(decoded.typography[TypographyRole.title]!.fontAssetId,
        'assets/fonts/title.ttf');
  });

  test('palette brightness is serialized inside palette and restored', () {
    final spec = _fullSpec();
    final manifest = spec.toManifest();
    final palette = manifest['palette'] as Map;

    expect(palette.containsKey('brightness'), isTrue);
    expect(palette['brightness'], 'light');

    final decoded = ThemeSpec.fromManifest(manifest);
    // 'brightness' is a pseudo-token: it leaves the palette map and becomes
    // the declared brightness again.
    expect(decoded.palette.containsKey('brightness'), isFalse);
    expect(decoded.palette.length, 18);
    expect(decoded.paletteBrightness, 'light');
    expect(decoded.effectivePaletteBrightness, 'light');

    // Without an explicit brightness the value is derived from the background.
    final derived = ThemeSpec.fromManifest(_manifest());
    expect(derived.paletteBrightness, isNull);
    expect(derived.palette['background'], '#000000');
    expect(derived.effectivePaletteBrightness, 'dark');
    expect(derived.toManifest()['palette'], containsPair('brightness', 'dark'));
  });

  test('screen-scoped surfaces override the global surface per screen', () {
    final base = _fullSpec();
    final globalCards = base.surfaceFor(ThemeSurfaceIds.cards);
    const frosted = ThemeSurface(
        style: SurfaceStyle.frosted,
        fillColor: '#101010',
        blurSigma: 12,
        radius: 16);

    final scoped = base.withSurfaceOverride(ThemeSurfaceIds.cards, frosted,
        screenId: ThemeComponentIds.screenGroups);

    // The global surface map is untouched: other screens keep the theme.
    expect(scoped.surfaces[ThemeSurfaceIds.cards], same(globalCards));
    expect(
      scoped.surfaceFor(ThemeSurfaceIds.cards,
          screenId: ThemeComponentIds.screenGroups),
      isNot(same(globalCards)),
    );
    expect(
      scoped
          .surfaceFor(ThemeSurfaceIds.cards,
              screenId: ThemeComponentIds.screenGroups)
          ?.style,
      SurfaceStyle.frosted,
    );
    expect(
      scoped
          .surfaceFor(ThemeSurfaceIds.cards,
              screenId: ThemeComponentIds.screenGroups)
          ?.blurSigma,
      12,
    );
    // A different screen and the global lookup still resolve the theme's
    // surface: the override is scoped, not a silent global rewrite.
    expect(
      scoped.surfaceFor(ThemeSurfaceIds.cards,
          screenId: ThemeComponentIds.screenTodo),
      same(globalCards),
    );
    expect(scoped.surfaceFor(ThemeSurfaceIds.cards), same(globalCards));
    expect(
      scoped.screenOverrides[ThemeComponentIds.screenGroups]
          ?[ThemeSurfaceIds.cards]?['surface'],
      isA<Map>(),
    );
  });

  test('removing a screen surface override cleans up and falls back', () {
    const frosted = ThemeSurface(style: SurfaceStyle.frosted);
    final scoped = _fullSpec()
        .withSurfaceOverride(ThemeSurfaceIds.cards, frosted,
            screenId: ThemeComponentIds.screenGroups)
        .withSurfaceOverride(ThemeSurfaceIds.cards, null,
            screenId: ThemeComponentIds.screenGroups);

    // The whole per-screen entry disappears when its last override goes.
    expect(
      scoped.screenOverrides.containsKey(ThemeComponentIds.screenGroups),
      isFalse,
    );
    expect(
      scoped.surfaceFor(ThemeSurfaceIds.cards,
          screenId: ThemeComponentIds.screenGroups),
      scoped.surfaceFor(ThemeSurfaceIds.cards),
    );
  });

  test('screen surface overrides survive the codec round trip', () {
    const frosted = ThemeSurface(
        style: SurfaceStyle.frosted, fillColor: '#101010', blurSigma: 12);
    final scoped = _fullSpec().withSurfaceOverride(
        ThemeSurfaceIds.cards, frosted,
        screenId: ThemeComponentIds.screenGroups);

    final decoded = ThemeSpec.fromManifest(scoped.toManifest());
    final resolved = decoded.surfaceFor(ThemeSurfaceIds.cards,
        screenId: ThemeComponentIds.screenGroups);
    expect(resolved?.style, SurfaceStyle.frosted);
    expect(resolved?.fillColor, '#101010');
    expect(resolved?.blurSigma, 12);
    // Other screens still resolve the encoded global surface.
    expect(
      decoded
          .surfaceFor(ThemeSurfaceIds.cards,
              screenId: ThemeComponentIds.screenTodo)
          ?.style,
      decoded.surfaces[ThemeSurfaceIds.cards]?.style,
    );
  });

  test('screen-scoped typography overrides the global role per screen', () {
    final base = _fullSpec();
    final globalTimer = base.typographyFor(TypographyRole.timer);
    const scoped = TextStyleSpec(color: '#FF00FF', size: 99);

    final edited = base.withTypographyOverride(TypographyRole.timer, scoped,
        screenId: ThemeComponentIds.screenTimer);

    // The global typography map is untouched.
    expect(edited.typography[TypographyRole.timer], same(globalTimer));
    expect(
      edited
          .typographyFor(TypographyRole.timer,
              screenId: ThemeComponentIds.screenTimer)
          ?.size,
      99,
    );
    expect(
      edited.typographyFor(TypographyRole.timer,
          screenId: ThemeComponentIds.screenTodo),
      same(globalTimer),
    );
    expect(edited.typographyFor(TypographyRole.timer), same(globalTimer));
  });

  test('removing a screen typography override cleans up and falls back', () {
    final edited = _fullSpec()
        .withTypographyOverride(
            TypographyRole.title, const TextStyleSpec(color: '#FF00FF'),
            screenId: ThemeComponentIds.screenTodo)
        .withTypographyOverride(TypographyRole.title, null,
            screenId: ThemeComponentIds.screenTodo);

    expect(
      edited.screenOverrides.containsKey(ThemeComponentIds.screenTodo),
      isFalse,
    );
    expect(
      edited.typographyFor(TypographyRole.title,
          screenId: ThemeComponentIds.screenTodo),
      edited.typographyFor(TypographyRole.title),
    );
  });

  test('screen typography overrides survive the codec round trip', () {
    const scoped = TextStyleSpec(color: '#FF00FF', size: 99);
    final edited = _fullSpec().withTypographyOverride(
        TypographyRole.timer, scoped,
        screenId: ThemeComponentIds.screenTimer);

    final decoded = ThemeSpec.fromManifest(edited.toManifest());
    expect(
      decoded
          .typographyFor(TypographyRole.timer,
              screenId: ThemeComponentIds.screenTimer)
          ?.size,
      99,
    );
    expect(
      decoded
          .typographyFor(TypographyRole.timer,
              screenId: ThemeComponentIds.screenTimer)
          ?.color,
      '#FF00FF',
    );
    expect(
      decoded
          .typographyFor(TypographyRole.timer,
              screenId: ThemeComponentIds.screenTodo)
          ?.size,
      decoded.typography[TypographyRole.timer]?.size,
    );
  });
}
