import 'dart:io';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../../features/timer/widgets/timer_video_background.dart';
import 'theme_component_ids.dart';
import 'theme_spec.dart';

BoxFit wallpaperBoxFit(WallpaperFit fit) => switch (fit) {
      WallpaperFit.cover => BoxFit.cover,
      WallpaperFit.contain => BoxFit.contain,
      WallpaperFit.fill => BoxFit.fill,
      WallpaperFit.none => BoxFit.none,
    };

Color? themeColor(String? hex) {
  if (hex == null) return null;
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(hex.trim());
  if (match == null) return null;
  return Color(0xff000000 | int.parse(match.group(1)!, radix: 16));
}

List<double> wallpaperEffectsMatrix({
  required double brightness,
  required double contrast,
  required double saturation,
  double opacity = 1,
}) {
  final s = saturation;
  final sr = (1 - s) * 0.2126;
  final sg = (1 - s) * 0.7152;
  final sb = (1 - s) * 0.0722;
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
    opacity,
    0,
  ];
}

/// Shared production renderer for a v2 wallpaper and its visual effects.
class ResolvedWallpaper extends StatelessWidget {
  const ResolvedWallpaper({
    super.key,
    required this.wallpaper,
    required this.fallbackColor,
    this.imageFile,
    this.videoFile,
    this.videoBackendFactory = MediaKitTimerVideoBackend.new,
  });

  final ThemeWallpaper wallpaper;
  final Color fallbackColor;
  final File? imageFile;
  final File? videoFile;
  final TimerVideoBackendFactory videoBackendFactory;

  @override
  Widget build(BuildContext context) {
    final fallback = ColoredBox(color: fallbackColor);
    final Widget base;
    switch (wallpaper.kind) {
      case 'image':
        final file = imageFile;
        base = file == null
            ? fallback
            : Image.file(
                file,
                fit: wallpaperBoxFit(wallpaper.fit),
                cacheWidth: 1920,
                gaplessPlayback: true,
                errorBuilder: (_, __, ___) => fallback,
              );
      case 'video':
        final file = videoFile;
        base = file == null
            ? fallback
            : TimerVideoBackground(
                path: file.path,
                fallback: fallback,
                backendFactory: videoBackendFactory,
                fit: wallpaperBoxFit(wallpaper.fit),
              );
      default:
        base = ColoredBox(
          color: themeColor(wallpaper.color) ?? fallbackColor,
        );
    }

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
        wallpaper.saturation != 1 ||
        wallpaper.opacity < 1) {
      decorated = ColorFiltered(
        colorFilter: ColorFilter.matrix(
          wallpaperEffectsMatrix(
            brightness: wallpaper.brightness,
            contrast: wallpaper.contrast,
            saturation: wallpaper.saturation,
            opacity: wallpaper.opacity,
          ),
        ),
        child: decorated,
      );
    }
    if (wallpaper.scale != 1 ||
        wallpaper.offsetX != 0 ||
        wallpaper.offsetY != 0) {
      decorated = Transform(
        transform: Matrix4.identity()
          ..translate(wallpaper.offsetX, wallpaper.offsetY, 0)
          ..scale(wallpaper.scale),
        alignment: Alignment.center,
        child: decorated,
      );
    }

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          decorated,
          if (wallpaper.dim > 0)
            ColoredBox(
              color: Colors.black.withValues(alpha: wallpaper.dim),
            ),
          if (wallpaper.overlayColor != null)
            ColoredBox(
              color: themeColor(wallpaper.overlayColor) ?? Colors.transparent,
            ),
          if (wallpaper.gradient != null && wallpaper.gradient!.length >= 2)
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: wallpaper.gradient!
                      .map((color) => themeColor(color) ?? Colors.transparent)
                      .toList(growable: false),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

String themeScreenIdForRoute(String location) {
  final path = Uri.tryParse(location)?.path ?? location;
  if (path == '/' || path.startsWith('/home')) {
    return ThemeComponentIds.screenTimer;
  }
  const routes = <String, String>{
    '/login': ThemeComponentIds.screenLogin,
    '/groups': ThemeComponentIds.screenGroups,
    '/todo': ThemeComponentIds.screenTodo,
    '/planner': ThemeComponentIds.screenPlanner,
    '/ranks': ThemeComponentIds.screenRanks,
    '/store': ThemeComponentIds.screenStore,
    '/flashcards': ThemeComponentIds.screenFlashcards,
    '/smartbook': ThemeComponentIds.screenSmartbook,
    '/profile': ThemeComponentIds.screenProfile,
    '/challenges': ThemeComponentIds.screenChallenges,
    '/notifications': ThemeComponentIds.screenNotifications,
  };
  for (final entry in routes.entries) {
    if (path == entry.key || path.startsWith('${entry.key}/')) {
      return entry.value;
    }
  }
  return 'screen.unknown';
}
