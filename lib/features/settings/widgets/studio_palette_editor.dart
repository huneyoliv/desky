import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_translation.dart';
import '../../../core/theme/dky_codec.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../core/theme/theme_spec.dart';
import '../theme_studio_controller.dart';
import 'studio_surface_editor.dart';

/// A group of related palette tokens, in the order the Studio shows them.
class StudioPaletteGroup {
  const StudioPaletteGroup(this.label, this.nameKey, this.tokens);

  final String label;
  final String nameKey;
  final List<String> tokens;
}

/// The 18 schema palette tokens, grouped by intent. [label] is the Portuguese
/// fallback; [nameKey] localizes it once the key ships in the locale files.
/// This is the ONLY place the Studio enumerates palette tokens: the groups
/// cover [themeSpecPaletteColorKeys] exactly once (see the palette editor
/// test), so a new token can never silently become uneditable again.
const List<StudioPaletteGroup> studioPaletteGroups = <StudioPaletteGroup>[
  StudioPaletteGroup('Superfícies', 'studio_group_surfaces', <String>[
    'background',
    'surface',
    'surfaceLight',
    'card',
  ]),
  StudioPaletteGroup('Bordas', 'studio_group_borders', <String>[
    'border',
    'outline',
  ]),
  StudioPaletteGroup('Marca', 'studio_group_brand', <String>[
    'primary',
    'primaryDark',
    'primaryLight',
    'accent',
    'accentDark',
  ]),
  StudioPaletteGroup('Texto', 'studio_group_text', <String>[
    'textPrimary',
    'textSecondary',
    'textMuted',
  ]),
  StudioPaletteGroup('Mapa de calor', 'studio_group_heatmap', <String>[
    'heatmapL1',
    'heatmapL2',
    'heatmapL3',
    'heatmapL4',
  ]),
];

/// Localized group heading; Portuguese literal without [t].
String studioPaletteGroupName(StudioPaletteGroup group, [AppTranslation? t]) =>
    t == null ? group.label : t.tr(group.nameKey, fallback: group.label);

/// Localized label for a palette token. Shared with tests; Portuguese
/// literal without [t].
String studioPaletteTokenLabel(String token, [AppTranslation? t]) {
  final String key;
  final String label;
  switch (token) {
    case 'background':
      key = 'studio_token_background';
      label = 'Fundo';
      break;
    case 'surface':
      key = 'studio_token_surface';
      label = 'Superfície';
      break;
    case 'surfaceLight':
      key = 'studio_token_surface_light';
      label = 'Superfície clara';
      break;
    case 'card':
      key = 'studio_token_card';
      label = 'Cartões';
      break;
    case 'border':
      key = 'studio_token_border';
      label = 'Borda';
      break;
    case 'outline':
      key = 'studio_token_outline';
      label = 'Contorno';
      break;
    case 'primary':
      key = 'studio_token_primary';
      label = 'Primária';
      break;
    case 'primaryDark':
      key = 'studio_token_primary_dark';
      label = 'Primária escura';
      break;
    case 'primaryLight':
      key = 'studio_token_primary_light';
      label = 'Primária clara';
      break;
    case 'accent':
      key = 'studio_token_accent';
      label = 'Destaque';
      break;
    case 'accentDark':
      key = 'studio_token_accent_dark';
      label = 'Destaque escuro';
      break;
    case 'textPrimary':
      key = 'studio_token_text_primary';
      label = 'Texto principal';
      break;
    case 'textSecondary':
      key = 'studio_token_text_secondary';
      label = 'Texto secundário';
      break;
    case 'textMuted':
      key = 'studio_token_text_muted';
      label = 'Texto apagado';
      break;
    case 'heatmapL1':
      key = 'studio_token_heatmap_l1';
      label = 'Calor 1 (menor)';
      break;
    case 'heatmapL2':
      key = 'studio_token_heatmap_l2';
      label = 'Calor 2';
      break;
    case 'heatmapL3':
      key = 'studio_token_heatmap_l3';
      label = 'Calor 3';
      break;
    case 'heatmapL4':
      key = 'studio_token_heatmap_l4';
      label = 'Calor 4 (maior)';
      break;
    default:
      return token;
  }
  if (t == null) return label;
  return t.tr(key, fallback: label);
}

/// Edits all 18 palette tokens of the draft, one [StudioColorField] per token,
/// grouped by intent, plus a reset to the base preset's palette.
///
/// Nothing in the Studio wrote `spec.palette` before this: custom themes could
/// only inherit the exact colors of the preset they started from.
class PaletteEditor extends ConsumerStatefulWidget {
  const PaletteEditor({super.key});

  @override
  ConsumerState<PaletteEditor> createState() => _PaletteEditorState();
}

class _PaletteEditorState extends ConsumerState<PaletteEditor> {
  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final theme = Theme.of(context);
    final t = ref.watch(appTranslationProvider);
    return ListView(
      shrinkWrap: true,
      children: [
        _PalettePreviewStrip(palette: draft.palette),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: _resetToPreset,
            icon: const Icon(Icons.restart_alt),
            label: Text(
              t.tr(
                'studio_reset_palette',
                args: [_presetName(t, draft.basePresetId)],
                fallback:
                    'Restaurar paleta de ${_presetName(t, draft.basePresetId)}',
              ),
            ),
          ),
        ),
        const SizedBox(height: 4),
        for (final group in studioPaletteGroups) ...[
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text(
              studioPaletteGroupName(group, t),
              style: theme.textTheme.titleSmall
                  ?.copyWith(color: theme.colorScheme.primary),
            ),
          ),
          for (final token in group.tokens)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: StudioColorField(
                label: studioPaletteTokenLabel(token, t),
                value: draft.palette[token],
                onChanged: (hex) => _setToken(token, hex),
              ),
            ),
        ],
      ],
    );
  }

  /// Preset display name, resolved exactly like the theme picker does
  /// (`t.tr(nameKey, fallback: id)`), so the Studio and the picker agree.
  String _presetName(AppTranslation t, String id) {
    final palette = DeskyThemePalette.presets
        .where((preset) => preset.id == id)
        .firstOrNull;
    if (palette == null) return id;
    return t.tr(palette.nameKey, fallback: palette.id);
  }

  void _setToken(String token, String hex) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
          (spec) => spec.withPaletteColor(token, hex),
          group: 'palette:$token',
        );
  }

  /// Replaces the palette with the base preset's full palette (all 18 tokens)
  /// and keeps the base preset's background as the solid wallpaper color, so
  /// the preview cannot end up with a stale background from the old palette.
  void _resetToPreset() {
    final basePresetId = ref.read(themeStudioDraftProvider).draft.basePresetId;
    final base = DeskyThemePalette.fromId(basePresetId);
    ref.read(themeStudioDraftProvider.notifier).mutate(
          (spec) => spec.copyWith(
            palette: paletteColorsOf(base, basePresetId: basePresetId),
            paletteBrightness:
                base.brightness == Brightness.light ? 'light' : 'dark',
          ),
          group: 'palette:reset',
        );
  }
}

/// The serialized 18-token palette of a built-in preset, in the format
/// [ThemeSpec.palette] stores (`#RRGGBB`, uppercase).
///
/// Uses [DkyCodec.initialSpecFromPalette] as the single source of truth so the
/// Studio reset can never drift from the codec's own token mapping.
Map<String, String> paletteColorsOf(
  DeskyThemePalette palette, {
  String? basePresetId,
}) {
  final spec = DkyCodec.initialSpecFromPalette(
    palette,
    name: basePresetId == null ? 'Paleta' : 'Paleta $basePresetId',
  );
  return spec.palette;
}

/// Row of the currently selected colors so a designer sees the palette as a
/// whole while editing it.
class _PalettePreviewStrip extends StatelessWidget {
  const _PalettePreviewStrip({required this.palette});

  final Map<String, String> palette;

  @override
  Widget build(BuildContext context) {
    final background = studioColorFromHex(palette['background']) ??
        Theme.of(context).colorScheme.surface;
    final primary = studioColorFromHex(palette['primary']) ??
        Theme.of(context).colorScheme.primary;
    final accent = studioColorFromHex(palette['accent']) ?? primary;
    final cards = studioColorFromHex(palette['card']) ?? background;
    final text = studioColorFromHex(palette['textPrimary']) ??
        Theme.of(context).colorScheme.onSurface;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: primary.withValues(alpha: 0.6)),
      ),
      child: Row(
        children: [
          for (final color in <Color>[primary, accent, cards])
            Container(
              width: 28,
              height: 28,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: primary.withValues(alpha: 0.5)),
              ),
            ),
          const Spacer(),
          Text(
            'Aa',
            style: TextStyle(
              color: text,
              fontSize: 20,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}
