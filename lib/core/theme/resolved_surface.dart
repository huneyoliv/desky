import 'dart:ui';

import 'package:flutter/material.dart';

import 'theme_spec.dart';

/// Resolves a [ThemeSurface] into a real decoration and widget layers,
/// including true backdrop blur (glassmorphism) over the global wallpaper.
///
/// Content passed as child is painted ON TOP of the fill/tint layers and
/// is never blurred: only what sits BEHIND the surface in the same stacking
/// context (the wallpaper) gets the BackdropFilter effect.
class ResolvedSurface {
  const ResolvedSurface._();

  /// Effective fill color for a surface, falling back to [fallbackColor]
  /// when the spec does not define one. Transparent style returns null.
  static Color? fillColor(ThemeSurface surface, Color fallbackColor) {
    switch (surface.style) {
      case SurfaceStyle.transparent:
        return null;
      case SurfaceStyle.solid:
        return surface.fillColor == null
            ? fallbackColor
            : _parseColor(surface.fillColor!) ?? fallbackColor;
      case SurfaceStyle.translucent:
      case SurfaceStyle.frosted:
      case SurfaceStyle.gradient:
      case SurfaceStyle.custom:
        final parsed =
            surface.fillColor == null ? null : _parseColor(surface.fillColor!);
        return parsed ?? fallbackColor;
    }
  }

  /// Builds the decoration for a themed surface. Returns null for the
  /// transparent style (no decoration painted; wallpaper shows through).
  static BoxDecoration? decoration(
    ThemeSurface surface,
    Color fallbackColor,
  ) {
    final fill = fillColor(surface, fallbackColor);
    final fillOpacity = surface.fillOpacity ?? 1.0;
    if (surface.style == SurfaceStyle.transparent) return null;
    final gradient = surface.gradient == null
        ? null
        : LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: surface.gradient!
                .map((c) => _parseColor(c) ?? fallbackColor)
                .toList(growable: false),
          );
    return BoxDecoration(
      color: fill?.withValues(alpha: fillOpacity.clamp(0.0, 1.0)),
      gradient: gradient,
      borderRadius: surface.radius == null
          ? null
          : BorderRadius.circular(surface.radius!),
      border: surface.borderColor == null && surface.borderWidth == null
          ? null
          : Border.all(
              color: (surface.borderColor == null
                      ? fallbackColor
                      : _parseColor(surface.borderColor!) ?? fallbackColor)
                  .withValues(
                      alpha: (surface.borderOpacity ?? 1.0).clamp(0.0, 1.0)),
              width: surface.borderWidth ?? 1.0,
            ),
      boxShadow: surface.shadowColor == null
          ? null
          : [
              BoxShadow(
                color: (_parseColor(surface.shadowColor!) ?? fallbackColor)
                    .withValues(
                        alpha: (surface.shadowOpacity ?? 0.3).clamp(0.0, 1.0)),
                blurRadius: surface.shadowBlur ?? 8.0,
              ),
            ],
    );
  }

  /// Whether the surface requests a backdrop blur.
  static bool wantsBlur(ThemeSurface surface) =>
      surface.style == SurfaceStyle.frosted ||
      surface.style == SurfaceStyle.custom && (surface.blurSigma ?? 0) > 0;

  /// Wraps [child] with the glass layers for [surface]: backdrop blur of
  /// whatever is behind, fill, tint, border and radius. Text and icons
  /// inside child stay sharp because the blur is applied by a
  /// BackdropFilter that only samples the backdrop.
  static Widget glassSurface({
    required ThemeSurface surface,
    required Color fallbackColor,
    required Widget child,
  }) {
    final boxDecoration = decoration(surface, fallbackColor);
    if (boxDecoration == null) return child;
    final radius = surface.radius == null
        ? BorderRadius.zero
        : BorderRadius.circular(surface.radius!);
    final tint = surface.tintColor == null
        ? null
        : _parseColor(surface.tintColor!)?.withValues(
            alpha: (surface.tintOpacity ?? 0).clamp(0.0, 1.0),
          );
    Widget content = DecoratedBox(
      decoration: boxDecoration,
      child: tint == null
          ? child
          : DecoratedBox(
              decoration: BoxDecoration(color: tint, borderRadius: radius),
              child: child,
            ),
    );
    if (wantsBlur(surface) && (surface.blurSigma ?? 0) > 0) {
      content = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(
            sigmaX: surface.blurSigma!,
            sigmaY: surface.blurSigma!,
          ),
          child: content,
        ),
      );
    } else if (surface.radius != null) {
      content = ClipRRect(borderRadius: radius, child: content);
    }
    return content;
  }
}

Color? _parseColor(String hex) {
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(hex.trim());
  if (match == null) return null;
  return Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
}
