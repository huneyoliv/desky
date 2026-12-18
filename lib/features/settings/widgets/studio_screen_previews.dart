import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/resolved_surface.dart';
import '../../../core/theme/resolved_text_style.dart';
import '../../../core/theme/theme_component_ids.dart';
import '../../../core/theme/theme_spec.dart';
import '../theme_studio_controller.dart';
import 'studio_fonts.dart';
// The Studio defines its own `SelectableRegion`; prefix the import so it never
// shadows Flutter's widget of the same name.
import 'theme_studio_preview.dart' as preview;

/// Body of the preview for the screen picked in "Tela da prévia".
///
/// This is a *specimen*, not the real screen: each entry is a small
/// representative composition so that picking a screen visibly changes what is
/// being previewed, and so per-screen wallpapers/overrides can be judged in
/// context. The real screens need repositories, routing and auth, so they are
/// deliberately not instantiated inside the Studio.
class StudioScreenPreviewBody extends ConsumerWidget {
  const StudioScreenPreviewBody({super.key, required this.screenId});

  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final aliases = ref.watch(studioFontAliasesProvider).valueOrNull ??
        const <String, String>{};
    final theme = Theme.of(context);
    final onSurface = theme.colorScheme.onSurface;

    TextStyle styleFor(TypographyRole role, double size) {
      // Per-screen typography overrides win over the global role style,
      // exactly like the surfaces do.
      final spec = draft.typographyFor(role, screenId: screenId);
      final base = theme.textTheme.bodyMedium?.copyWith(fontSize: size) ??
          TextStyle(fontSize: size);
      return resolveThemeTextStyle(
        base,
        spec,
        fallbackColor: onSurface,
        fontAlias: spec == null ? null : aliases[spec.fontAssetId],
      );
    }

    if (screenId == ThemeComponentIds.screenTimer) {
      return _TimerSpecimen(styleFor: styleFor);
    }

    final content = _contentFor(screenId);
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          preview.SelectableRegion(
            componentId: ThemeComponentIds.appBarTitle,
            child: Text(
              content.title,
              style: styleFor(TypographyRole.title, 22),
            ),
          ),
          if (content.subtitle != null) ...[
            const SizedBox(height: 4),
            Text(
              content.subtitle!,
              style: styleFor(TypographyRole.body, 12),
            ),
          ],
          const SizedBox(height: 16),
          if (content.fieldLabel != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: preview.SelectableRegion(
                componentId: ThemeComponentIds.fieldsInput,
                child: _surfaceBox(
                  context,
                  draft.surfaceFor(ThemeSurfaceIds.fields, screenId: screenId),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 14,
                  ),
                  child: Text(
                    content.fieldLabel!,
                    style: styleFor(TypographyRole.field, 13),
                  ),
                ),
              ),
            ),
          for (final row in content.rows)
            _PreviewCard(row: row, styleFor: styleFor, screenId: screenId),
          if (content.actionLabel != null)
            preview.SelectableRegion(
              componentId: ThemeComponentIds.buttonsPrimary,
              child: _surfaceBox(
                context,
                draft.surfaceFor(
                  ThemeSurfaceIds.containers,
                  screenId: screenId,
                ),
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
                child: Center(
                  child: Text(
                    content.actionLabel!,
                    style: styleFor(TypographyRole.button, 13),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _TimerSpecimen extends ConsumerWidget {
  const _TimerSpecimen({required this.styleFor});

  final TextStyle Function(TypographyRole, double) styleFor;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          preview.SelectableRegion(
            componentId: ThemeComponentIds.timerDigits,
            child: Text('25:00', style: styleFor(TypographyRole.timer, 64)),
          ),
          const SizedBox(height: 24),
          preview.SelectableRegion(
            componentId: ThemeComponentIds.timerStartButton,
            child: _surfaceBox(
              context,
              draft.surfaces[ThemeSurfaceIds.cards],
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 14),
              child: Text(
                'INICIAR',
                style: styleFor(
                  TypographyRole.button,
                  14,
                ).copyWith(fontWeight: FontWeight.bold),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewRow {
  const _PreviewRow(this.label, this.trailing, {this.detail});
  final String label;
  final String trailing;
  final String? detail;
}

class _PreviewContent {
  const _PreviewContent(
    this.title, {
    this.subtitle,
    this.rows = const <_PreviewRow>[],
    this.fieldLabel,
    this.actionLabel,
  });
  final String title;
  final String? subtitle;
  final List<_PreviewRow> rows;
  final String? fieldLabel;
  final String? actionLabel;
}

/// One specimen per screen the shell can resolve, so the selector is never a
/// no-op. Content is demonstrative only.
_PreviewContent _contentFor(String screenId) {
  switch (screenId) {
    case ThemeComponentIds.screenGroups:
      return const _PreviewContent(
        'Meus grupos',
        subtitle: '2 grupos ativos',
        rows: [
          _PreviewRow('Cálculo I', '3 membros', detail: 'Estudo às terças'),
          _PreviewRow('Anatomia', '6 membros', detail: 'Revisão semanal'),
        ],
      );
    case ThemeComponentIds.screenTodo:
      return const _PreviewContent(
        'Tarefas',
        subtitle: '3 tarefas para hoje',
        rows: [
          _PreviewRow('Lista de exercícios', 'Hoje'),
          _PreviewRow('Resumo do capítulo 4', 'Amanhã'),
          _PreviewRow('Simulado de física', 'Sexta'),
        ],
      );
    case ThemeComponentIds.screenPlanner:
      return const _PreviewContent(
        'Planejador',
        subtitle: 'Semana de 14 a 20 de dezembro',
        rows: [
          _PreviewRow('Segunda • 2 blocos', '01:40'),
          _PreviewRow('Terça • 3 blocos', '02:15'),
        ],
      );
    case ThemeComponentIds.screenRanks:
      return const _PreviewContent(
        'Ranking',
        subtitle: 'Sua posição: 42º',
        rows: [
          _PreviewRow('1º • Ana', '18h 20m'),
          _PreviewRow('2º • Bruno', '16h 05m'),
          _PreviewRow('3º • Carla', '14h 40m'),
        ],
      );
    case ThemeComponentIds.screenStore:
      return const _PreviewContent(
        'Loja',
        subtitle: 'Itens para o seu Studicon',
        rows: [
          _PreviewRow('Chapéu de estudante', '120 moedas'),
          _PreviewRow('Óculos de foco', '250 moedas'),
        ],
      );
    case ThemeComponentIds.screenFlashcards:
      return const _PreviewContent(
        'Flashcards',
        subtitle: 'Baralho: Mitose',
        rows: [
          _PreviewRow('O que é mitose?', 'Pergunta'),
          _PreviewRow('Divisão celular em 2 células idênticas', 'Resposta'),
        ],
      );
    case ThemeComponentIds.screenSmartbook:
      return const _PreviewContent(
        'Smartbook',
        subtitle: 'Capítulo 3 — Fotossíntese',
        rows: [
          _PreviewRow(
            'Resumo gerado',
            'Rever',
            detail: 'A fotossíntese converte luz em energia química',
          ),
        ],
      );
    case ThemeComponentIds.screenChallenges:
      return const _PreviewContent(
        'Desafios',
        subtitle: 'Completos nesta semana: 3 de 5',
        rows: [
          _PreviewRow('Estudar 5 dias seguidos', '3/5'),
          _PreviewRow('2h de foco em um dia', 'Concluído'),
        ],
      );
    case ThemeComponentIds.screenNotifications:
      return const _PreviewContent(
        'Notificações',
        subtitle: '2 não lidas',
        rows: [
          _PreviewRow('Nova conquista desbloqueada', 'agora'),
          _PreviewRow('Seu grupo publicou um material', '2h'),
        ],
      );
    case ThemeComponentIds.screenProfile:
      return const _PreviewContent(
        'Perfil',
        subtitle: 'Estudante desde 2024',
        rows: [
          _PreviewRow('Horas estudadas', '132h'),
          _PreviewRow('Sequência atual', '9 dias'),
        ],
      );
    case ThemeComponentIds.screenLogin:
      return const _PreviewContent(
        'Entrar',
        subtitle: 'Bem-vindo de volta',
        fieldLabel: 'seu@email.com',
        actionLabel: 'Entrar',
      );
    default:
      return const _PreviewContent(
        'Prévia',
        subtitle: 'Componentes genéricos do tema',
        rows: [_PreviewRow('Cartão de exemplo', 'Ação')],
      );
  }
}

class _PreviewCard extends ConsumerWidget {
  const _PreviewCard({
    required this.row,
    required this.styleFor,
    required this.screenId,
  });

  final _PreviewRow row;
  final TextStyle Function(TypographyRole, double) styleFor;
  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final body = styleFor(TypographyRole.body, 13);
    final detail = styleFor(TypographyRole.body, 11).copyWith(
      color: styleFor(TypographyRole.body, 11).color?.withValues(alpha: 0.72),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: preview.SelectableRegion(
        componentId: ThemeComponentIds.cardsContainer,
        child: _surfaceBox(
          context,
          draft.surfaceFor(ThemeSurfaceIds.cards, screenId: screenId),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(row.label,
                        overflow: TextOverflow.ellipsis, style: body),
                    if (row.detail != null)
                      Text(
                        row.detail!,
                        overflow: TextOverflow.ellipsis,
                        style: detail,
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(row.trailing, style: styleFor(TypographyRole.number, 12)),
            ],
          ),
        ),
      ),
    );
  }
}

/// Specimens reuse the same surface resolution the app uses, so the preview
/// never drifts from the rendered result.
Widget _surfaceBox(
  BuildContext context,
  ThemeSurface? surface, {
  required EdgeInsets padding,
  required Widget child,
}) {
  final resolved = surface ?? const ThemeSurface(style: SurfaceStyle.solid);
  return ResolvedSurface.glassSurface(
    surface: resolved,
    fallbackColor: Theme.of(context).colorScheme.surface,
    child: Padding(padding: padding, child: child),
  );
}
