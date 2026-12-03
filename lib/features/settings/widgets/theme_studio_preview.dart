import 'dart:typed_data';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/resolved_surface.dart';
import '../../../core/theme/theme_component_ids.dart';
import '../../../core/theme/theme_spec.dart';
import '../../../shared/widgets/sidebar_nav.dart';
import '../../../shared/widgets/classic_top_tabs.dart';
import '../theme_studio_controller.dart';
import 'studio_fonts.dart';

/// Bytes backing for an imported resource during the editing session.
/// Keys are the stable relative asset ids used in the exported package.
final studioResourcesProvider =
    StateProvider<Map<String, Uint8List>>((ref) => <String, Uint8List>{});

/// Selection-region wrapper. Visual highlight/outline live ONLY in the
/// editor and are never part of the exported theme.
class SelectableRegion extends ConsumerStatefulWidget {
  const SelectableRegion(
      {super.key, required this.componentId, required this.child});
  final String componentId;
  final Widget child;
  @override
  ConsumerState<SelectableRegion> createState() => _SelectableRegionState();
}

class _SelectableRegionState extends ConsumerState<SelectableRegion> {
  bool _hovering = false;

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(themeStudioDraftProvider);
    final selected = state.selection == widget.componentId;
    final palette = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovering = true),
      onExit: (_) => setState(() => _hovering = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => ref
            .read(themeStudioDraftProvider.notifier)
            .select(widget.componentId),
        child: Container(
          foregroundDecoration: selected || _hovering
              ? BoxDecoration(
                  border: Border.all(
                    color: selected
                        ? palette.primary
                        : palette.primary.withValues(alpha: 0.45),
                    width: selected ? 2 : 1,
                  ),
                )
              : null,
          child: widget.child,
        ),
      ),
    );
  }
}

/// Renders the wallpaper layer from the DRAFT spec (not the active theme).
class PreviewWallpaper extends ConsumerWidget {
  const PreviewWallpaper({super.key, required this.screenId});
  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(themeStudioDraftProvider);
    final resources = ref.watch(studioResourcesProvider);
    final wallpaper = state.draft.wallpaper.forScreen(screenId);
    Widget base;
    if (wallpaper.kind == 'image' || wallpaper.kind == 'video') {
      final bytes = resources[wallpaper.assetId];
      base = bytes == null
          ? const ColoredBox(color: Color(0xFF101018))
          : Image.memory(bytes,
              fit: _fit(wallpaper.fit), gaplessPlayback: true);
    } else {
      base =
          ColoredBox(color: _color(wallpaper.color) ?? const Color(0xFF000000));
    }
    // Effects from the spec: blur, brightness/contrast/saturation matrix,
    // opacity, dim, overlay color and gradient.
    Widget decorated = base;
    if (wallpaper.blur > 0) {
      decorated = ClipRect(
        child: ImageFiltered(
          imageFilter: ImageFilter.blur(
            sigmaX: wallpaper.blur,
            sigmaY: wallpaper.blur,
          ),
          child: decorated,
        ),
      );
    }
    if (wallpaper.brightness != 1 ||
        wallpaper.contrast != 1 ||
        wallpaper.saturation != 1) {
      decorated = ColorFiltered(
        colorFilter: ColorFilter.matrix(
          _effectsMatrix(
            brightness: wallpaper.brightness,
            contrast: wallpaper.contrast,
            saturation: wallpaper.saturation,
          ),
        ),
        child: decorated,
      );
    }
    if (wallpaper.opacity < 1) {
      decorated = Opacity(
        opacity: wallpaper.opacity.clamp(0.0, 1.0),
        child: decorated,
      );
    }
    Widget scaled = decorated;
    if (wallpaper.scale != 1 ||
        wallpaper.offsetX != 0 ||
        wallpaper.offsetY != 0) {
      scaled = Transform(
        transform: Matrix4.identity()
          ..translate(wallpaper.offsetX, wallpaper.offsetY, 0)
          ..scale(wallpaper.scale),
        alignment: Alignment.center,
        child: decorated,
      );
    }
    final children = <Widget>[Positioned.fill(child: scaled)];
    if (wallpaper.dim > 0) {
      children.add(
        Positioned.fill(
          child: ColoredBox(
            color: Colors.black.withValues(alpha: wallpaper.dim),
          ),
        ),
      );
    }
    if (wallpaper.overlayColor != null) {
      children.add(
        Positioned.fill(
          child: ColoredBox(
              color: _color(wallpaper.overlayColor) ?? Colors.transparent),
        ),
      );
    }
    if (wallpaper.gradient != null && wallpaper.gradient!.isNotEmpty) {
      children.add(
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: wallpaper.gradient!
                    .map((c) => _color(c) ?? Colors.transparent)
                    .toList(growable: false),
              ),
            ),
          ),
        ),
      );
    }
    return Stack(children: children);
  }
}

BoxFit _fit(WallpaperFit fit) {
  switch (fit) {
    case WallpaperFit.cover:
      return BoxFit.cover;
    case WallpaperFit.contain:
      return BoxFit.contain;
    case WallpaperFit.fill:
      return BoxFit.fill;
    case WallpaperFit.none:
      return BoxFit.none;
  }
}

List<double> _effectsMatrix({
  required double brightness,
  required double contrast,
  required double saturation,
}) {
  final s = saturation;
  final sr = (1 - s) * 0.2126, sg = (1 - s) * 0.7152, sb = (1 - s) * 0.0722;
  final c = contrast;
  final t = (1.0 - c) / 2;
  final b = brightness * c;
  return <double>[
    (sr + s) * b,
    sg * b,
    sb * b,
    0,
    t * 255,
    sr * b,
    (sg + s) * b,
    sb * b,
    0,
    t * 255,
    sr * b,
    sg * b,
    (sb + s) * b,
    0,
    t * 255,
    0,
    0,
    0,
    1,
    0,
  ];
}

Color? _color(String? hex) {
  if (hex == null) return null;
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(hex.trim());
  if (match == null) return null;
  return Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
}

/// The mini-Desky: real shell components rendered inside an isolated
/// scope with demonstrative data, over the draft wallpaper. Selection
/// outlines are editor-only.
class ThemeStudioPreview extends ConsumerWidget {
  const ThemeStudioPreview({super.key, required this.screenId});
  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final navSurface = draft.surfaces[ThemeSurfaceIds.navigationBar];
    final topSurface = draft.surfaces[ThemeSurfaceIds.topBar];
    final fallbackSurface = Theme.of(context).scaffoldBackgroundColor;
    return ClipRect(
      child: Stack(
        fit: StackFit.expand,
        children: [
          PreviewWallpaper(screenId: screenId),
          Positioned(
            top: 8,
            right: 8,
            child: Material(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(8),
              child: InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => ref
                    .read(themeStudioDraftProvider.notifier)
                    .select(ThemeComponentIds.backgroundWallpaper),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.wallpaper, size: 16, color: Colors.white),
                    SizedBox(width: 4),
                    Text('Fundo',
                        style: TextStyle(color: Colors.white, fontSize: 12)),
                  ]),
                ),
              ),
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SelectableRegion(
                componentId: ThemeComponentIds.sidebarContainer,
                child: ResolvedSurface.glassSurface(
                  surface: navSurface ??
                      const ThemeSurface(style: SurfaceStyle.solid),
                  fallbackColor: fallbackSurface,
                  child: SizedBox(
                      width: 200, child: SidebarNav(currentRoute: '/home')),
                ),
              ),
              Expanded(
                child: Column(
                  children: [
                    SelectableRegion(
                      componentId: ThemeComponentIds.topTabsContainer,
                      child: ResolvedSurface.glassSurface(
                        surface: topSurface ??
                            const ThemeSurface(style: SurfaceStyle.solid),
                        fallbackColor: fallbackSurface,
                        child: SizedBox(
                          height: ClassicTopTabs.height,
                          child: ClassicTopTabs(currentRoute: '/home'),
                        ),
                      ),
                    ),
                    const Expanded(child: _TimerPreviewPanel()),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Timer preview panel: renders the draft typography (timer role) and a
/// sample button using the same resolution the app uses, with editor-only
/// selectable regions for timer.digits and timer.startButton.
class _TimerPreviewPanel extends ConsumerWidget {
  const _TimerPreviewPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final timerStyle = draft.typography[TypographyRole.timer];
    final aliases = ref.watch(studioFontAliasesProvider).valueOrNull ??
        const <String, String>{};
    final baseStyle = Theme.of(context).textTheme.displayLarge ??
        const TextStyle(fontSize: 64);
    final digitsStyle = _applySpec(baseStyle, timerStyle,
        fallbackColor: Theme.of(context).colorScheme.onSurface,
        fontAlias: timerStyle == null ? null : aliases[timerStyle.fontAssetId]);
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SelectableRegion(
            componentId: ThemeComponentIds.timerDigits,
            child: Text('25:00', style: digitsStyle),
          ),
          const SizedBox(height: 24),
          SelectableRegion(
            componentId: ThemeComponentIds.timerStartButton,
            child: Builder(builder: (context) {
              final startSurface = draft.surfaces[ThemeSurfaceIds.cards];
              return ResolvedSurface.glassSurface(
                surface: startSurface ??
                    const ThemeSurface(style: SurfaceStyle.solid),
                fallbackColor: Theme.of(context).colorScheme.primary,
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32, vertical: 14),
                  child: Text('INICIAR',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}

TextStyle _applySpec(
  TextStyle base,
  TextStyleSpec? spec, {
  required Color fallbackColor,
  String? fontAlias,
}) {
  if (spec == null) return base;
  if (fontAlias != null) {
    base = base.copyWith(fontFamily: fontAlias);
  }
  Color color = base.color ?? fallbackColor;
  if (spec.color != null) {
    final match =
        RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(spec.color!.trim());
    if (match != null) {
      color = Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
    }
  }
  if (spec.opacity != null) {
    color = color.withValues(alpha: spec.opacity!.clamp(0.0, 1.0));
  }
  var style = base.copyWith(
    color: color,
    fontSize: spec.size,
    fontWeight: spec.weight == null
        ? null
        : FontWeight.values[(spec.weight! ~/ 100) - 1],
    letterSpacing: spec.letterSpacing,
    height: spec.height,
  );
  final outline = spec.outline;
  if (outline != null && outline.enabled) {
    final outlineColor =
        RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(outline.color.trim());
    if (outlineColor != null) {
      final oc =
          Color(0xff000000 | int.parse(outlineColor.group(1)!, radix: 16))
              .withValues(alpha: outline.opacity.clamp(0.0, 1.0));
      style = style.copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outline.width
          ..color = oc,
      );
    }
  }
  final shadow = spec.shadow;
  if (shadow != null) {
    final shadowColor =
        RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(shadow.color.trim());
    if (shadowColor != null) {
      style = style.copyWith(shadows: [
        Shadow(
          color: Color(0xff000000 | int.parse(shadowColor.group(1)!, radix: 16))
              .withValues(alpha: shadow.opacity.clamp(0.0, 1.0)),
          offset: Offset(shadow.offsetX, shadow.offsetY),
          blurRadius: shadow.blur,
        ),
      ]);
    }
  }
  final glow = spec.glow;
  if (glow != null) {
    final glowColor =
        RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(glow.color.trim());
    if (glowColor != null) {
      style = style.copyWith(shadows: [
        ...(style.shadows ?? const <Shadow>[]),
        Shadow(
          color: Color(0xff000000 | int.parse(glowColor.group(1)!, radix: 16))
              .withValues(alpha: glow.opacity.clamp(0.0, 1.0)),
          blurRadius: glow.radius,
        ),
      ]);
    }
  }
  return style;
}
