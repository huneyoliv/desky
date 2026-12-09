import 'package:flutter/material.dart';

import 'theme_spec.dart';

Color? _color(String value) {
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(value.trim());
  if (match == null) return null;
  return Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
}

/// Resolves one typography role for both the Studio preview and production.
TextStyle resolveThemeTextStyle(
  TextStyle base,
  TextStyleSpec? spec, {
  required Color fallbackColor,
  String? fontAlias,
}) {
  if (spec == null) return base;
  if (fontAlias != null) base = base.copyWith(fontFamily: fontAlias);
  var color = base.color ?? fallbackColor;
  if (spec.color != null) color = _color(spec.color!) ?? color;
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
    final outlineColor = _color(outline.color);
    if (outlineColor != null) {
      style = style.copyWith(
        foreground: Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = outline.width
          ..color = outlineColor.withValues(
            alpha: outline.opacity.clamp(0.0, 1.0),
          ),
      );
    }
  }
  final shadows = <Shadow>[];
  final shadow = spec.shadow;
  if (shadow != null) {
    final shadowColor = _color(shadow.color);
    if (shadowColor != null) {
      shadows.add(
        Shadow(
          color: shadowColor.withValues(
            alpha: shadow.opacity.clamp(0.0, 1.0),
          ),
          offset: Offset(shadow.offsetX, shadow.offsetY),
          blurRadius: shadow.blur,
        ),
      );
    }
  }
  final glow = spec.glow;
  if (glow != null) {
    final glowColor = _color(glow.color);
    if (glowColor != null) {
      shadows.add(
        Shadow(
          color: glowColor.withValues(
            alpha: glow.opacity.clamp(0.0, 1.0),
          ),
          blurRadius: glow.radius,
        ),
      );
    }
  }
  if (shadows.isNotEmpty) style = style.copyWith(shadows: shadows);
  return style;
}
