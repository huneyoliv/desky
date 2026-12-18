const String themeSpecFormat = 'desky.theme';
const int themeSpecSchemaVersion = 2;

const Set<String> themeSpecPaletteColorKeys = <String>{
  'background',
  'surface',
  'surfaceLight',
  'card',
  'border',
  'primary',
  'primaryDark',
  'primaryLight',
  'accent',
  'accentDark',
  'outline',
  'textPrimary',
  'textSecondary',
  'textMuted',
  'heatmapL1',
  'heatmapL2',
  'heatmapL3',
  'heatmapL4',
};

class ThemeSpecValidationException implements Exception {
  const ThemeSpecValidationException(this.message);
  final String message;
  @override
  String toString() => 'ThemeSpecValidationException: $message';
}

enum TypographyRole {
  app,
  title,
  body,
  button,
  navigation,
  field,
  number,
  timer
}

enum SurfaceStyle { solid, transparent, translucent, frosted, gradient, custom }

enum WallpaperFit { cover, contain, fill, none }

/// Stable ids for themed surfaces. Adding new ids never breaks old themes.
class ThemeSurfaceIds {
  static const String navigationBar = 'surface.navigationBar';
  static const String topBar = 'surface.topBar';
  static const String titleBar = 'surface.titleBar';
  static const String cards = 'surface.cards';
  static const String dialogs = 'surface.dialogs';
  static const String fields = 'surface.fields';
  static const String containers = 'surface.containers';
  static const List<String> all = <String>[
    navigationBar,
    topBar,
    titleBar,
    cards,
    dialogs,
    fields,
    containers
  ];
}

Map<String, dynamic> _specMap(Object? value, String field) {
  if (value is! Map) {
    throw ThemeSpecValidationException('$field must be an object.');
  }
  return value.map((k, v) => MapEntry(k.toString(), v));
}

List<Object?> _specList(Object? value, String field) {
  if (value is! List) {
    throw ThemeSpecValidationException('$field must be a list.');
  }
  return value;
}

String _specText(Object? value, String field) {
  if (value is! String || value.trim().isEmpty) {
    throw ThemeSpecValidationException('$field must be a non-empty string.');
  }
  return value;
}

bool _specBool(Object? value, String field) {
  if (value is! bool) {
    throw ThemeSpecValidationException('$field must be a boolean.');
  }
  return value;
}

int _specInteger(Object? value, String field) {
  if (value is! int) {
    throw ThemeSpecValidationException('$field must be an integer.');
  }
  return value;
}

double _specFinite(Object? value, String field) {
  if (value is! num) {
    throw ThemeSpecValidationException('$field must be a number.');
  }
  final result = value.toDouble();
  if (!result.isFinite) {
    throw ThemeSpecValidationException('$field must be finite.');
  }
  return result;
}

double _specUnit(Object? value, String field) {
  final v = _specFinite(value, field);
  if (v < 0 || v > 1) {
    throw ThemeSpecValidationException('$field must be between 0 and 1.');
  }
  return v;
}

double _specPositive(Object? value, String field, double max) {
  final v = _specFinite(value, field);
  if (v < 0 || v > max) {
    throw ThemeSpecValidationException('$field must be between 0 and $max.');
  }
  return v;
}

int _specWeight(Object? value, String field) {
  final v = _specInteger(value, field);
  if (v < 100 || v > 900 || v % 100 != 0) {
    throw ThemeSpecValidationException(
        '$field must be a multiple of 100 between 100 and 900.');
  }
  return v;
}

String _specColor(Object? value, String field) {
  final color = _specText(value, field);
  if (!RegExp(r'^#[0-9A-Fa-f]{6}$').hasMatch(color)) {
    throw ThemeSpecValidationException('Invalid color for $field: $color');
  }
  return color.toUpperCase();
}

List<String> _specGradient(Object? value, String field) {
  final colors = _specList(value, field)
      .map((color) => _specColor(color, '$field.color'))
      .toList(growable: false);
  if (colors.length < 2) {
    throw ThemeSpecValidationException(
        '$field must contain at least two colors.');
  }
  return colors;
}

String _specBrightness(Object? value) {
  final brightness = _specText(value, 'palette.brightness');
  if (brightness != 'light' && brightness != 'dark') {
    throw const ThemeSpecValidationException(
        'palette.brightness must be light or dark.');
  }
  return brightness;
}

String _derivedBrightness(String background) {
  final rgb = int.parse(background.substring(1), radix: 16);
  final luminance =
      0.299 * (rgb >> 16) + 0.587 * ((rgb >> 8) & 0xff) + 0.114 * (rgb & 0xff);
  return luminance > 160 ? 'light' : 'dark';
}

String _specId(Object? value, String field) {
  final id = _specText(value, field);
  if (!RegExp(
          r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[1-8][0-9a-fA-F]{3}-[89abAB][0-9a-fA-F]{3}-[0-9a-fA-F]{12}$')
      .hasMatch(id)) {
    throw ThemeSpecValidationException('$field must be an RFC 4122 UUID.');
  }
  return id.toLowerCase();
}

String _specAssetRef(Object? value, String field) {
  final path = _specText(value, field);
  if (path.length > 160 ||
      path.contains('\\') ||
      path.contains(':') ||
      path.startsWith('/') ||
      path.endsWith('/')) {
    throw ThemeSpecValidationException('Unsafe asset reference: $path');
  }
  final parts = path.split('/');
  if (parts.first != 'assets' ||
      parts.any((p) => p.isEmpty || p == '.' || p == '..')) {
    throw ThemeSpecValidationException('Unsafe asset reference: $path');
  }
  return path;
}

String _sanitizeSpecText(String value, String field, int maxCodePoints) {
  final clean = value
      .replaceAll(
          RegExp(
              r'[\u0000-\u001f\u007f-\u009f\u200b-\u200f\u202a-\u202e\u2060-\u206f\ufeff]'),
          '')
      .trim();
  if (clean.isEmpty) {
    throw ThemeSpecValidationException('$field must not be empty.');
  }
  if (clean.runes.length > maxCodePoints) {
    throw ThemeSpecValidationException(
        '$field must contain at most $maxCodePoints code points.');
  }
  return clean;
}

Map<String, Map<String, Object>> _specOverrides(Object? value, String field) {
  final result = <String, Map<String, Object>>{};
  for (final entry in _specMap(value, field).entries) {
    final properties = _specMap(entry.value, '$field.${entry.key}');
    result[entry.key] = properties.map((k, v) => MapEntry(k, v as Object));
  }
  return result;
}

Map<String, Map<String, Map<String, Object>>> _specScreenOverrides(
    Object? value, String field) {
  final result = <String, Map<String, Map<String, Object>>>{};
  for (final screen in _specMap(value, field).entries) {
    result[screen.key] = _specOverrides(screen.value, '$field.${screen.key}');
  }
  return result;
}

/// Text outline (stroke around glyphs, not the container border).
class TextOutlineSpec {
  const TextOutlineSpec(
      {required this.enabled,
      required this.color,
      required this.width,
      required this.opacity});
  final bool enabled;
  final String color;
  final double width;
  final double opacity;
  Map<String, Object?> toManifest() => <String, Object?>{
        'enabled': enabled,
        'color': color,
        'width': width,
        'opacity': opacity
      };
  static TextOutlineSpec fromManifest(Object? value) {
    final map = _specMap(value, 'text.outline');
    return TextOutlineSpec(
        enabled: _specBool(map['enabled'], 'outline.enabled'),
        color: _specColor(map['color'], 'outline.color'),
        width: _specPositive(map['width'], 'outline.width', 24),
        opacity: _specUnit(map['opacity'], 'outline.opacity'));
  }
}

/// Text drop shadow.
class TextShadowSpec {
  const TextShadowSpec(
      {required this.color,
      required this.opacity,
      required this.offsetX,
      required this.offsetY,
      required this.blur});
  final String color;
  final double opacity;
  final double offsetX;
  final double offsetY;
  final double blur;
  Map<String, Object?> toManifest() => <String, Object?>{
        'color': color,
        'opacity': opacity,
        'offsetX': offsetX,
        'offsetY': offsetY,
        'blur': blur
      };
  static TextShadowSpec fromManifest(Object? value) {
    final map = _specMap(value, 'text.shadow');
    return TextShadowSpec(
        color: _specColor(map['color'], 'shadow.color'),
        opacity: _specUnit(map['opacity'], 'shadow.opacity'),
        offsetX: _specFinite(map['offsetX'], 'shadow.offsetX'),
        offsetY: _specFinite(map['offsetY'], 'shadow.offsetY'),
        blur: _specPositive(map['blur'], 'shadow.blur', 60));
  }
}

/// Soft glow around glyphs (timer legibility over busy wallpapers).
class TextGlowSpec {
  const TextGlowSpec(
      {required this.color, required this.radius, required this.opacity});
  final String color;
  final double radius;
  final double opacity;
  Map<String, Object?> toManifest() =>
      <String, Object?>{'color': color, 'radius': radius, 'opacity': opacity};
  static TextGlowSpec fromManifest(Object? value) {
    final map = _specMap(value, 'text.glow');
    return TextGlowSpec(
        color: _specColor(map['color'], 'glow.color'),
        radius: _specPositive(map['radius'], 'glow.radius', 60),
        opacity: _specUnit(map['opacity'], 'glow.opacity'));
  }
}

/// Per-role typography. Properties are optional: null inherits from the `app` role (or the built-in style when the role is `app`).
class TextStyleSpec {
  const TextStyleSpec(
      {this.fontAssetId,
      this.weight,
      this.size,
      this.letterSpacing,
      this.height,
      this.color,
      this.opacity,
      this.outline,
      this.shadow,
      this.glow});
  final String? fontAssetId;
  final int? weight;
  final double? size;
  final double? letterSpacing;
  final double? height;
  final String? color;
  final double? opacity;
  final TextOutlineSpec? outline;
  final TextShadowSpec? shadow;
  final TextGlowSpec? glow;
  Map<String, Object?> toManifest() => <String, Object?>{
        if (fontAssetId != null) 'fontAssetId': fontAssetId,
        if (weight != null) 'weight': weight,
        if (size != null) 'size': size,
        if (letterSpacing != null) 'letterSpacing': letterSpacing,
        if (height != null) 'height': height,
        if (color != null) 'color': color,
        if (opacity != null) 'opacity': opacity,
        if (outline != null) 'outline': outline!.toManifest(),
        if (shadow != null) 'shadow': shadow!.toManifest(),
        if (glow != null) 'glow': glow!.toManifest(),
      };
  static TextStyleSpec fromManifest(Object? value) {
    if (value == null) return const TextStyleSpec();
    final map = _specMap(value, 'textStyle');
    return TextStyleSpec(
      fontAssetId: map['fontAssetId'] == null
          ? null
          : _specAssetRef(map['fontAssetId'], 'fontAssetId'),
      weight:
          map['weight'] == null ? null : _specWeight(map['weight'], 'weight'),
      size:
          map['size'] == null ? null : _specPositive(map['size'], 'size', 400),
      letterSpacing: map['letterSpacing'] == null
          ? null
          : _specFinite(map['letterSpacing'], 'letterSpacing'),
      height: map['height'] == null
          ? null
          : _specPositive(map['height'], 'height', 4),
      color: map['color'] == null ? null : _specColor(map['color'], 'color'),
      opacity:
          map['opacity'] == null ? null : _specUnit(map['opacity'], 'opacity'),
      outline: map['outline'] == null
          ? null
          : TextOutlineSpec.fromManifest(map['outline']),
      shadow: map['shadow'] == null
          ? null
          : TextShadowSpec.fromManifest(map['shadow']),
      glow: map['glow'] == null ? null : TextGlowSpec.fromManifest(map['glow']),
    );
  }
}

/// Glassmorphism-capable surface style.
class ThemeSurface {
  const ThemeSurface(
      {required this.style,
      this.fillColor,
      this.fillOpacity,
      this.blurSigma,
      this.tintColor,
      this.tintOpacity,
      this.borderColor,
      this.borderOpacity,
      this.borderWidth,
      this.radius,
      this.shadowColor,
      this.shadowOpacity,
      this.shadowBlur,
      this.gradient});
  final SurfaceStyle style;
  final String? fillColor;
  final double? fillOpacity;
  final double? blurSigma;
  final String? tintColor;
  final double? tintOpacity;
  final String? borderColor;
  final double? borderOpacity;
  final double? borderWidth;
  final double? radius;
  final String? shadowColor;
  final double? shadowOpacity;
  final double? shadowBlur;
  final List<String>? gradient;
  Map<String, Object?> toManifest() => <String, Object?>{
        'style': style.name,
        if (fillColor != null) 'fillColor': fillColor,
        if (fillOpacity != null) 'fillOpacity': fillOpacity,
        if (blurSigma != null) 'blurSigma': blurSigma,
        if (tintColor != null) 'tintColor': tintColor,
        if (tintOpacity != null) 'tintOpacity': tintOpacity,
        if (borderColor != null) 'borderColor': borderColor,
        if (borderOpacity != null) 'borderOpacity': borderOpacity,
        if (borderWidth != null) 'borderWidth': borderWidth,
        if (radius != null) 'radius': radius,
        if (shadowColor != null) 'shadowColor': shadowColor,
        if (shadowOpacity != null) 'shadowOpacity': shadowOpacity,
        if (shadowBlur != null) 'shadowBlur': shadowBlur,
        if (gradient != null) 'gradient': gradient,
      };
  static ThemeSurface fromManifest(Object? value) {
    final map = _specMap(value, 'surface');
    final styleName = _specText(map['style'], 'surface.style');
    final style =
        SurfaceStyle.values.where((s) => s.name == styleName).firstOrNull;
    if (style == null) {
      throw ThemeSpecValidationException('Unknown surface style: $styleName');
    }
    final gradient = map['gradient'] == null
        ? null
        : _specGradient(map['gradient'], 'surface.gradient');
    if (style == SurfaceStyle.gradient && gradient == null) {
      throw const ThemeSpecValidationException(
          'Gradient surfaces must define a gradient.');
    }
    return ThemeSurface(
      style: style,
      fillColor: map['fillColor'] == null
          ? null
          : _specColor(map['fillColor'], 'fillColor'),
      fillOpacity: map['fillOpacity'] == null
          ? null
          : _specUnit(map['fillOpacity'], 'fillOpacity'),
      blurSigma: map['blurSigma'] == null
          ? null
          : _specPositive(map['blurSigma'], 'blurSigma', 30),
      tintColor: map['tintColor'] == null
          ? null
          : _specColor(map['tintColor'], 'tintColor'),
      tintOpacity: map['tintOpacity'] == null
          ? null
          : _specUnit(map['tintOpacity'], 'tintOpacity'),
      borderColor: map['borderColor'] == null
          ? null
          : _specColor(map['borderColor'], 'borderColor'),
      borderOpacity: map['borderOpacity'] == null
          ? null
          : _specUnit(map['borderOpacity'], 'borderOpacity'),
      borderWidth: map['borderWidth'] == null
          ? null
          : _specPositive(map['borderWidth'], 'borderWidth', 12),
      radius: map['radius'] == null
          ? null
          : _specPositive(map['radius'], 'radius', 64),
      shadowColor: map['shadowColor'] == null
          ? null
          : _specColor(map['shadowColor'], 'shadowColor'),
      shadowOpacity: map['shadowOpacity'] == null
          ? null
          : _specUnit(map['shadowOpacity'], 'shadowOpacity'),
      shadowBlur: map['shadowBlur'] == null
          ? null
          : _specPositive(map['shadowBlur'], 'shadowBlur', 60),
      gradient: map['gradient'] == null
          ? null
          : _specList(map['gradient'], 'gradient')
              .map((c) => _specColor(c, 'gradient.color'))
              .toList(growable: false),
    );
  }

  /// Copy with the given fields replaced. Null keeps the previous value;
  /// [clearGradient] removes the gradient (which null alone cannot express).
  ThemeSurface copyWith(
      {SurfaceStyle? style,
      String? fillColor,
      double? fillOpacity,
      double? blurSigma,
      String? tintColor,
      double? tintOpacity,
      String? borderColor,
      double? borderOpacity,
      double? borderWidth,
      double? radius,
      String? shadowColor,
      double? shadowOpacity,
      double? shadowBlur,
      List<String>? gradient,
      bool clearGradient = false}) {
    return ThemeSurface(
        style: style ?? this.style,
        fillColor: fillColor ?? this.fillColor,
        fillOpacity: fillOpacity ?? this.fillOpacity,
        blurSigma: blurSigma ?? this.blurSigma,
        tintColor: tintColor ?? this.tintColor,
        tintOpacity: tintOpacity ?? this.tintOpacity,
        borderColor: borderColor ?? this.borderColor,
        borderOpacity: borderOpacity ?? this.borderOpacity,
        borderWidth: borderWidth ?? this.borderWidth,
        radius: radius ?? this.radius,
        shadowColor: shadowColor ?? this.shadowColor,
        shadowOpacity: shadowOpacity ?? this.shadowOpacity,
        shadowBlur: shadowBlur ?? this.shadowBlur,
        gradient: clearGradient
            ? null
            : (gradient ?? this.gradient?.toList(growable: false)));
  }
}

/// Wallpaper definition with image/video effects and per-screen overrides.
class ThemeWallpaper {
  const ThemeWallpaper(
      {required this.kind,
      this.color,
      this.assetId,
      this.fit = WallpaperFit.cover,
      this.scale = 1.0,
      this.offsetX = 0.0,
      this.offsetY = 0.0,
      this.opacity = 1.0,
      this.brightness = 1.0,
      this.contrast = 1.0,
      this.saturation = 1.0,
      this.blur = 0.0,
      this.dim = 0.0,
      this.overlayColor,
      this.gradient,
      this.perScreen = const <String, ThemeWallpaper>{}});
  final String kind;
  final String? color;
  final String? assetId;
  final WallpaperFit fit;
  final double scale;
  final double offsetX;
  final double offsetY;
  final double opacity;
  final double brightness;
  final double contrast;
  final double saturation;
  final double blur;
  final double dim;
  final String? overlayColor;
  final List<String>? gradient;
  final Map<String, ThemeWallpaper> perScreen;
  ThemeWallpaper forScreen(String screenId) => perScreen[screenId] ?? this;
  Map<String, Object?> toManifest() => <String, Object?>{
        'kind': kind,
        if (color != null) 'color': color,
        if (assetId != null) 'assetId': assetId,
        'fit': fit.name,
        'scale': scale,
        'offsetX': offsetX,
        'offsetY': offsetY,
        'opacity': opacity,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'blur': blur,
        'dim': dim,
        if (overlayColor != null) 'overlayColor': overlayColor,
        if (gradient != null) 'gradient': gradient,
        if (perScreen.isNotEmpty)
          'perScreen': perScreen.map((k, v) => MapEntry(k, v.toManifest())),
      };
  static ThemeWallpaper fromManifest(Object? value) {
    final map = _specMap(value, 'wallpaper');
    final kind = _specText(map['kind'], 'wallpaper.kind');
    if (kind != 'color' && kind != 'image' && kind != 'video') {
      throw ThemeSpecValidationException('Unknown wallpaper kind: $kind');
    }
    final perScreen = map['perScreen'] == null
        ? const <String, ThemeWallpaper>{}
        : _specMap(map['perScreen'], 'perScreen')
            .map((k, v) => MapEntry(k, ThemeWallpaper.fromManifest(v)));
    return ThemeWallpaper(
      kind: kind,
      color: map['color'] == null
          ? null
          : _specColor(map['color'], 'wallpaper.color'),
      assetId: map['assetId'] == null
          ? null
          : _specAssetRef(map['assetId'], 'wallpaper.assetId'),
      fit: WallpaperFit.values
              .where((f) => f.name == (map['fit'] ?? 'cover'))
              .firstOrNull ??
          WallpaperFit.cover,
      scale:
          map['scale'] == null ? 1.0 : _specPositive(map['scale'], 'scale', 8),
      offsetX:
          map['offsetX'] == null ? 0.0 : _specFinite(map['offsetX'], 'offsetX'),
      offsetY:
          map['offsetY'] == null ? 0.0 : _specFinite(map['offsetY'], 'offsetY'),
      opacity:
          map['opacity'] == null ? 1.0 : _specUnit(map['opacity'], 'opacity'),
      brightness: map['brightness'] == null
          ? 1.0
          : _specPositive(map['brightness'], 'brightness', 3),
      contrast: map['contrast'] == null
          ? 1.0
          : _specPositive(map['contrast'], 'contrast', 3),
      saturation: map['saturation'] == null
          ? 1.0
          : _specPositive(map['saturation'], 'saturation', 3),
      blur: map['blur'] == null ? 0.0 : _specPositive(map['blur'], 'blur', 30),
      dim: map['dim'] == null ? 0.0 : _specUnit(map['dim'], 'dim'),
      overlayColor: map['overlayColor'] == null
          ? null
          : _specColor(map['overlayColor'], 'overlayColor'),
      gradient: map['gradient'] == null
          ? null
          : _specList(map['gradient'], 'gradient')
              .map((c) => _specColor(c, 'gradient.color'))
              .toList(growable: false),
      perScreen: perScreen,
    );
  }
}

/// Complete, immutable theme specification (schema v2).
class ThemeSpec {
  const ThemeSpec(
      {required this.id,
      required this.name,
      required this.author,
      required this.description,
      required this.version,
      required this.basePresetId,
      required this.palette,
      required this.typography,
      required this.wallpaper,
      required this.surfaces,
      required this.overrides,
      required this.screenOverrides,
      this.paletteBrightness,
      this.sourceSchemaVersion = themeSpecSchemaVersion});
  final String id;
  final String name;
  final String author;
  final String description;
  final int version;
  final String basePresetId;
  final Map<String, String> palette;
  final String? paletteBrightness;
  String get effectivePaletteBrightness =>
      paletteBrightness ?? _derivedBrightness(palette['background']!);
  final Map<TypographyRole, TextStyleSpec> typography;
  final ThemeWallpaper wallpaper;
  final Map<String, ThemeSurface> surfaces;

  /// Global component overrides: componentId -> property -> value.
  final Map<String, Map<String, Object>> overrides;

  /// Per-screen overrides: screenId -> componentId -> property -> value.
  final Map<String, Map<String, Map<String, Object>>> screenOverrides;

  /// Runtime provenance used to preserve v1 behavior; never serialized.
  final int sourceSchemaVersion;

  /// Effective value for a component property, honoring global -> screen inheritance. Returns null when nothing overrides it.
  Object? overrideFor(
      {required String componentId,
      required String property,
      String? screenId}) {
    final screen = screenId == null ? null : screenOverrides[screenId];
    final scoped = screen == null ? null : screen[componentId]?[property];
    if (scoped != null) return scoped;
    return overrides[componentId]?[property];
  }

  /// Effective [TextStyleSpec] for [role], honoring the screen-scoped
  /// typography override before the global role style. Null when the role is
  /// not customized for this screen (or globally).
  TextStyleSpec? typographyFor(TypographyRole role, {String? screenId}) {
    if (screenId != null) {
      final scoped = screenOverrides[screenId]?['typography']?[role.name];
      if (scoped is Map) {
        return TextStyleSpec.fromManifest(scoped);
      }
    }
    return typography[role];
  }

  /// Copy with [style] set (or removed when null) for [role]. Without
  /// [screenId] the global typography map is edited; with [screenId] the
  /// change lives under `screenOverrides[screenId]['typography'][role]`, so
  /// one screen can diverge from the theme's typography.
  ThemeSpec withTypographyOverride(TypographyRole role, TextStyleSpec? style,
      {String? screenId}) {
    if (screenId == null) {
      return withTypographyRole(role, style);
    }
    final screenMap = Map<String, Map<String, Object>>.of(
        screenOverrides[screenId] ?? const <String, Map<String, Object>>{});
    final properties = Map<String, Object>.of(
        screenMap['typography'] ?? const <String, Object>{});
    if (style == null) {
      properties.remove(role.name);
    } else {
      properties[role.name] = style.toManifest();
    }
    if (properties.isEmpty) {
      screenMap.remove('typography');
    } else {
      screenMap['typography'] = properties;
    }
    final nextScreenOverrides =
        Map<String, Map<String, Map<String, Object>>>.of(screenOverrides);
    if (screenMap.isEmpty) {
      nextScreenOverrides.remove(screenId);
    } else {
      nextScreenOverrides[screenId] = screenMap;
    }
    return copyWith(screenOverrides: nextScreenOverrides);
  }

  /// Effective [ThemeSurface] for [surfaceId], honoring the screen-scoped
  /// override in [screenOverrides] before the global [surfaces] entry.
  ///
  /// Before this accessor existed the schema carried per-screen component
  /// overrides that NOTHING consumed: the shell always rendered the global
  /// surface, so "customize each screen" stopped at the wallpaper.
  ThemeSurface? surfaceFor(String surfaceId, {String? screenId}) {
    if (screenId != null) {
      final scoped = screenOverrides[screenId]?[surfaceId]?['surface'];
      if (scoped is Map) {
        return ThemeSurface.fromManifest(scoped);
      }
    }
    return surfaces[surfaceId];
  }

  /// Copy with [surface] set (or removed when null) for [surfaceId].
  ///
  /// Without [screenId] the GLOBAL surface map is edited, exactly like the
  /// original editors. With [screenId] the change is stored under
  /// `screenOverrides[screenId][surfaceId]['surface']`, leaving the global
  /// surface untouched, so each screen can diverge from the theme.
  ThemeSpec withSurfaceOverride(String surfaceId, ThemeSurface? surface,
      {String? screenId}) {
    if (screenId == null) {
      final next = Map<String, ThemeSurface>.of(surfaces);
      if (surface == null) {
        next.remove(surfaceId);
      } else {
        next[surfaceId] = surface;
      }
      return copyWith(surfaces: next);
    }
    final screenMap = Map<String, Map<String, Object>>.of(
        screenOverrides[screenId] ?? const <String, Map<String, Object>>{});
    final properties = Map<String, Object>.of(
        screenMap[surfaceId] ?? const <String, Object>{});
    if (surface == null) {
      properties.remove('surface');
    } else {
      properties['surface'] = surface.toManifest();
    }
    if (properties.isEmpty) {
      screenMap.remove(surfaceId);
    } else {
      screenMap[surfaceId] = properties;
    }
    final nextScreenOverrides =
        Map<String, Map<String, Map<String, Object>>>.of(screenOverrides);
    if (screenMap.isEmpty) {
      nextScreenOverrides.remove(screenId);
    } else {
      nextScreenOverrides[screenId] = screenMap;
    }
    return copyWith(screenOverrides: nextScreenOverrides);
  }

  /// Returns a copy with the given fields replaced.
  ///
  /// Every editable field is covered on purpose: before this, palette,
  /// typography and wallpaper could only be changed by hand-building a new
  /// [ThemeSpec], which silently dropped [paletteBrightness] on every call.
  ThemeSpec copyWith(
      {String? name,
      String? author,
      String? description,
      int? version,
      String? basePresetId,
      Map<String, String>? palette,
      String? paletteBrightness,
      Map<TypographyRole, TextStyleSpec>? typography,
      ThemeWallpaper? wallpaper,
      Map<String, ThemeSurface>? surfaces,
      Map<String, Map<String, Object>>? overrides,
      Map<String, Map<String, Map<String, Object>>>? screenOverrides}) {
    return ThemeSpec(
        id: id,
        name: name ?? this.name,
        author: author ?? this.author,
        description: description ?? this.description,
        version: version ?? this.version,
        basePresetId: basePresetId ?? this.basePresetId,
        palette: palette ?? this.palette,
        typography: typography ?? this.typography,
        wallpaper: wallpaper ?? this.wallpaper,
        surfaces: surfaces ?? this.surfaces,
        overrides: overrides ?? this.overrides,
        screenOverrides: screenOverrides ?? this.screenOverrides,
        paletteBrightness: paletteBrightness ?? this.paletteBrightness,
        sourceSchemaVersion: sourceSchemaVersion);
  }

  /// Copy with one palette token replaced. Unknown or malformed colors throw,
  /// so the Studio cannot write a spec that fails validation on reload.
  ThemeSpec withPaletteColor(String token, String hexColor) {
    if (!themeSpecPaletteColorKeys.contains(token)) {
      throw ThemeSpecValidationException('Unknown palette token: $token');
    }
    return copyWith(palette: <String, String>{...palette, token: hexColor});
  }

  /// Copy with one typography role replaced (or removed when [style] is null
  /// and [keepExisting] is false).
  ThemeSpec withTypographyRole(TypographyRole role, TextStyleSpec? style) {
    final next = Map<TypographyRole, TextStyleSpec>.of(typography);
    if (style == null) {
      next.remove(role);
    } else {
      next[role] = style;
    }
    return copyWith(typography: next);
  }

  Map<String, Object?> toManifest() => <String, Object?>{
        'format': themeSpecFormat,
        'schemaVersion': themeSpecSchemaVersion,
        'id': id,
        'name': name,
        'author': author,
        'description': description,
        'version': version,
        'basePresetId': basePresetId,
        'palette': <String, Object?>{
          ...palette,
          'brightness': effectivePaletteBrightness,
        },
        'typography': <String, Object?>{
          for (final role in TypographyRole.values)
            if (typography[role] != null)
              role.name: typography[role]!.toManifest()
        },
        'wallpaper': wallpaper.toManifest(),
        'surfaces': surfaces.map((k, v) => MapEntry(k, v.toManifest())),
        'overrides': overrides,
        'screenOverrides': screenOverrides,
      };
  static ThemeSpec fromManifest(Object? value) {
    final map = _specMap(value, 'theme');
    if (map['format'] != themeSpecFormat) {
      throw const ThemeSpecValidationException('Unsupported theme format.');
    }
    final schemaVersion = _specInteger(map['schemaVersion'], 'schemaVersion');
    if (schemaVersion != themeSpecSchemaVersion) {
      throw ThemeSpecValidationException(
          'Unsupported schema version: $schemaVersion');
    }
    final paletteMap = _specMap(map['palette'], 'palette');
    final paletteBrightness = paletteMap['brightness'] == null
        ? null
        : _specBrightness(paletteMap['brightness']);
    final palette = Map.fromEntries(paletteMap.entries
        .where((entry) => entry.key != 'brightness')
        .map((entry) =>
            MapEntry(entry.key, _specColor(entry.value, entry.key))));
    final typography = <TypographyRole, TextStyleSpec>{};
    final typographyMap = map['typography'] == null
        ? const <String, dynamic>{}
        : _specMap(map['typography'], 'typography');
    for (final role in TypographyRole.values) {
      if (typographyMap.containsKey(role.name)) {
        typography[role] = TextStyleSpec.fromManifest(typographyMap[role.name]);
      }
    }
    final surfaces = _specMap(map['surfaces'], 'surfaces')
        .map((k, v) => MapEntry(k, ThemeSurface.fromManifest(v)));
    return ThemeSpec(
      id: _specId(map['id'], 'id'),
      name: _sanitizeSpecText(_specText(map['name'], 'name'), 'name', 80),
      author:
          _sanitizeSpecText(_specText(map['author'], 'author'), 'author', 80),
      description: map['description'] is String &&
              (map['description'] as String).trim().isNotEmpty
          ? _sanitizeSpecText(map['description'] as String, 'description', 400)
          : '',
      version:
          map['version'] == null ? 1 : _specInteger(map['version'], 'version'),
      basePresetId: _specText(map['basePresetId'], 'basePresetId'),
      palette: palette,
      paletteBrightness: paletteBrightness,
      typography: typography,
      wallpaper: ThemeWallpaper.fromManifest(map['wallpaper']),
      surfaces: surfaces,
      overrides: map['overrides'] == null
          ? const <String, Map<String, Object>>{}
          : _specOverrides(map['overrides'], 'overrides'),
      screenOverrides: map['screenOverrides'] == null
          ? const <String, Map<String, Map<String, Object>>>{}
          : _specScreenOverrides(map['screenOverrides'], 'screenOverrides'),
    );
  }
}
