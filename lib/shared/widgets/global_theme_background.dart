import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/custom_theme.dart';
import '../../core/theme/resolved_wallpaper.dart';
import '../../core/theme/theme_spec.dart';
import '../../core/theme/custom_theme_providers.dart';
import '../../features/settings/theme_notifier.dart';
import '../../features/timer/widgets/timer_video_background.dart';

/// Opacidade fixa do scrim escuro aplicado sobre a imagem de fundo global.
/// Mantida como constante nomeada para ajustes futuros sem espalhar literais.
const double kCustomThemeBackgroundScrimOpacity = 0.45;

/// Arquivo de imagem de fundo do tema customizado ativo.
///
/// `null` quando nao ha tema custom, o fundo e preset (incluindo 'theme',
/// que mantem a cor solida atual) ou o asset nao existe mais no disco.
final customThemeBackgroundImageProvider = FutureProvider<File?>((ref) async {
  // ref.watch de um FutureProvider devolve AsyncValue: so usamos o valor
  // quando ja resolvido (sem custom, preset ou carregando => null => fundo
  // solido atual).
  final active = ref.watch(activeCustomThemeProvider);
  final theme = active.asData?.value;
  if (theme == null) return null;
  if (theme.background.kind != CustomThemeBackgroundKind.image) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.assetFile(theme, theme.background.asset);
});

/// Arquivo de video de fundo do tema customizado ativo (mesmas regras da
/// imagem: null quando sem custom, fundo preset ou asset ausente).
final customThemeBackgroundVideoProvider = FutureProvider<File?>((ref) async {
  final active = ref.watch(activeCustomThemeProvider);
  final theme = active.asData?.value;
  if (theme == null) return null;
  if (theme.background.kind != CustomThemeBackgroundKind.video) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.assetFile(theme, theme.background.asset);
});

/// A navegacao (sidebar e tabs classicas) fica transparente quando o tema
/// custom ativo declara `navigation.transparent`. Presets e estados de
/// carregamento continuam solidos.
final customNavigationTransparentProvider = Provider<bool>((ref) {
  final active = ref.watch(activeCustomThemeProvider);
  return active.asData?.value?.navigation == CustomThemeNavigation.transparent;
});

/// Resolves the ThemeSurface for the navigation bar from the active spec.
/// Returns null for presets and when no spec defines a navigationBar
/// surface (preserving the current solid-palette behavior).
final navigationBarSurfaceProvider = Provider<ThemeSurface?>((ref) {
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaces[ThemeSurfaceIds.navigationBar];
});

/// Screen-scoped navigationBar surface: per-screen overrides
/// (`screenOverrides[screenId]['surface.navigationBar']`) win over the global
/// surface, so each screen can diverge from the theme. Null for presets.
final navigationBarSurfaceForScreenProvider =
    Provider.family<ThemeSurface?, String>((ref, screenId) {
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaceFor(ThemeSurfaceIds.navigationBar, screenId: screenId);
});

/// Resolves the ThemeSurface for the top bar from the active spec.
/// Returns null for presets and when no spec defines a topBar surface.
final topBarSurfaceProvider = Provider<ThemeSurface?>((ref) {
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaces[ThemeSurfaceIds.topBar];
});

/// Screen-scoped topBar surface, same precedence as the navigation bar one.
final topBarSurfaceForScreenProvider =
    Provider.family<ThemeSurface?, String>((ref, screenId) {
  final spec = ref.watch(activeSpecProvider).valueOrNull;
  return spec?.surfaceFor(ThemeSurfaceIds.topBar, screenId: screenId);
});

final activeWallpaperFileProvider = FutureProvider.family<File?, String>(
  (ref, screenId) async {
    final spec = await ref.watch(activeSpecProvider.future);
    if (spec == null || spec.sourceSchemaVersion != themeSpecSchemaVersion) {
      return null;
    }
    final wallpaper = spec.wallpaper.forScreen(screenId);
    if (wallpaper.kind == 'color') return null;
    return ref
        .watch(customThemeStoreProvider)
        .specAssetFile(spec.id, wallpaper.assetId);
  },
);

/// Pinta a imagem de fundo do tema customizado ATRAS de todo o conteudo
/// (inclusive sidebar/top tabs), com scrim fixo de
/// [kCustomThemeBackgroundScrimOpacity].
///
/// Sem imagem resolvivel (sem custom, preset 'theme' ou arquivo
/// nulo/ausente) o filho e devolvido diretamente: aparencia identica a
/// atual, sem Stack e sem custo extra.
class GlobalThemeBackground extends ConsumerWidget {
  const GlobalThemeBackground({
    super.key,
    required this.child,
    this.scrimOpacity = kCustomThemeBackgroundScrimOpacity,
    this.videoBackendFactory = MediaKitTimerVideoBackend.new,
  });

  final Widget child;

  /// Fixo em 0.45 nesta etapa; parametro existe para testes.
  final double scrimOpacity;

  /// Injetavel para testes: o player real (media_kit) nao roda em widget
  /// tests. O video toca mutado e em loop, com fallback automatico.
  final TimerVideoBackendFactory videoBackendFactory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = ref.watch(activeSpecProvider).valueOrNull;
    if (spec != null && spec.sourceSchemaVersion == themeSpecSchemaVersion) {
      final location = GoRouter.maybeOf(context)
              ?.routeInformationProvider
              .value
              .uri
              .toString() ??
          '/home';
      final screenId = themeScreenIdForRoute(location);
      final wallpaper = spec.wallpaper.forScreen(screenId);
      final file = ref.watch(activeWallpaperFileProvider(screenId)).valueOrNull;
      return Stack(
        fit: StackFit.expand,
        children: [
          ResolvedWallpaper(
            wallpaper: wallpaper,
            fallbackColor: ref.watch(themeNotifierProvider).background,
            imageFile: wallpaper.kind == 'image' ? file : null,
            videoFile: wallpaper.kind == 'video' ? file : null,
            videoBackendFactory: videoBackendFactory,
          ),
          child,
        ],
      );
    }

    final videoFile = ref.watch(customThemeBackgroundVideoProvider).valueOrNull;
    if (videoFile != null) {
      final fallbackColor = ref.watch(themeNotifierProvider).background;
      return Stack(
        fit: StackFit.expand,
        children: [
          // Video em loop, mutado; se falhar, o fallback (cor solida do tema)
          // permanece visivel atras do conteudo.
          TimerVideoBackground(
            path: videoFile.path,
            fallback: ColoredBox(color: fallbackColor),
            backendFactory: videoBackendFactory,
          ),
          ColoredBox(color: Colors.black.withValues(alpha: scrimOpacity)),
          child,
        ],
      );
    }
    final imageFile = ref.watch(customThemeBackgroundImageProvider).valueOrNull;
    if (imageFile == null) return child;
    return Stack(
      fit: StackFit.expand,
      children: [
        Image.file(
          imageFile,
          fit: BoxFit.cover,
          cacheWidth: 1920,
          gaplessPlayback: true,
          // Arquivo corrompido depois da instalacao: volta ao fundo solido
          // em vez de espalhar excecoes de decode pela arvore.
          errorBuilder: (_, __, ___) => const SizedBox.shrink(),
        ),
        ColoredBox(color: Colors.black.withValues(alpha: scrimOpacity)),
        child,
      ],
    );
  }
}
