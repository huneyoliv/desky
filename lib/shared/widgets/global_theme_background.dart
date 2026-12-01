import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/custom_theme.dart';
import '../../core/theme/custom_theme_providers.dart';
import '../../features/settings/theme_notifier.dart';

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

/// A navegacao (sidebar e tabs classicas) fica transparente quando o tema
/// custom ativo declara `navigation.transparent`. Presets e estados de
/// carregamento continuam solidos.
final customNavigationTransparentProvider = Provider<bool>((ref) {
  final active = ref.watch(activeCustomThemeProvider);
  return active.asData?.value?.navigation == CustomThemeNavigation.transparent;
});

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
  });

  final Widget child;

  /// Fixo em 0.45 nesta etapa; parametro existe para testes.
  final double scrimOpacity;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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
