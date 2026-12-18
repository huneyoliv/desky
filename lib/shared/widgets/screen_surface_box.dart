import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/resolved_surface.dart';
import '../../core/theme/theme_spec.dart';
import '../../core/theme/custom_theme_providers.dart';

/// Screen-scoped [ThemeSurface] for any (surfaceId, screenId) pair from the
/// active spec. Null when the spec does not define it, which keeps the
/// preset/palette look at the call site.
final screenSurfaceProvider =
    Provider.family<ThemeSurface?, (String, String)>((ref, ids) {
  final (surfaceId, screenId) = ids;
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaceFor(surfaceId, screenId: screenId);
});

/// The GLOBAL [dialogs] surface of the active spec. Dialogs are app-wide, so
/// they are never screen-scoped. Null keeps each dialog's palette color.
final dialogsSurfaceProvider = Provider<ThemeSurface?>((ref) {
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaceFor(ThemeSurfaceIds.dialogs);
});

/// Resolved FILL color for the dialogs surface, falling back to the dialog's
/// palette color when the theme does not define one.
Color dialogsSurfaceFillColor(ThemeSurface? surface, Color fallback) =>
    surface == null
        ? fallback
        : (ResolvedSurface.fillColor(surface, fallback) ?? fallback);

/// Contêiner que renderiza a superfície resolvida de UMA tela do tema ativo,
/// caindo exatamente na aparência atual (cor/borda do tema) quando não há
/// superfície definida.
///
/// É o ponto de integração das telas reais com o theming por tela: um
/// override "vidro fosco" para a tela X muda só os cartões da tela X.
class ScreenSurfaceBox extends ConsumerWidget {
  const ScreenSurfaceBox({
    super.key,
    required this.screenId,
    required this.surfaceId,
    required this.fallbackColor,
    this.fallbackBorderColor,
    this.fallbackBorder,
    this.borderRadius = 16,
    this.padding,
    this.child,
  });

  final String screenId;
  final String surfaceId;
  final Color fallbackColor;

  /// Uniform fallback border color. Ignored when [fallbackBorder] is given.
  final Color? fallbackBorderColor;

  /// Custom fallback border (e.g. bottom-only separators, right panel
  /// dividers). When provided it replaces the uniform one entirely and the
  /// box drops its own radius (the caller owns the shape).
  final Border? fallbackBorder;
  final double borderRadius;
  final EdgeInsetsGeometry? padding;
  final Widget? child;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final surface = ref.watch(screenSurfaceProvider((surfaceId, screenId)));
    if (surface == null) {
      return Container(
        padding: padding,
        decoration: BoxDecoration(
          color: fallbackColor,
          borderRadius: fallbackBorder == null
              ? BorderRadius.circular(borderRadius)
              : null,
          border: fallbackBorder ??
              (fallbackBorderColor == null
                  ? null
                  : Border.all(color: fallbackBorderColor!)),
        ),
        child: child,
      );
    }
    // A card-shaped box keeps its rounded corners when the custom surface
    // does not define its own radius (ResolvedSurface defaults to zero).
    final effective = surface.radius == null
        ? surface.copyWith(radius: borderRadius)
        : surface;
    return ResolvedSurface.glassSurface(
      surface: effective,
      fallbackColor: fallbackColor,
      child: padding == null
          ? (child ?? const SizedBox.shrink())
          : Padding(padding: padding!, child: child),
    );
  }
}
