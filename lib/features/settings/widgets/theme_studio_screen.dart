import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_component_ids.dart';
import '../../../core/theme/theme_spec.dart';
import '../theme_notifier.dart';
import '../theme_studio_controller.dart';
import 'studio_surface_editor.dart';
import 'studio_wallpaper_editor.dart';
import 'theme_studio_preview.dart';

/// Desky Theme Studio: full-screen visual theme editor.
///
/// Layout: top bar (metadata + actions), central mini-Desky preview built
/// from real shell components over the draft wallpaper, and a contextual
/// right panel that follows the selected component.
class ThemeStudioScreen extends ConsumerStatefulWidget {
  const ThemeStudioScreen({super.key, required this.initialSpec});
  final ThemeSpec initialSpec;

  @override
  ConsumerState<ThemeStudioScreen> createState() => _ThemeStudioScreenState();
}

class _ThemeStudioScreenState extends ConsumerState<ThemeStudioScreen> {
  late final ThemeStudioController _controller;

  @override
  void initState() {
    super.initState();
    _controller = ThemeStudioController(initial: widget.initialSpec);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(themeStudioDraftProvider);
    final draft = state.draft;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Desky Theme Studio'),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: 'Desfazer',
            onPressed: state.canUndo ? () => _controller.undo() : null,
          ),
          IconButton(
            icon: const Icon(Icons.redo),
            tooltip: 'Refazer',
            onPressed: state.canRedo ? () => _controller.redo() : null,
          ),
          const SizedBox(width: 8),
          _MetadataField(
            label: 'Nome',
            initial: draft.name,
            onCommit: (value) => _controller.mutate(
              (spec) => spec.copyWith(name: value),
            ),
          ),
          _MetadataField(
            label: 'Autor',
            initial: draft.author,
            onCommit: (value) => _controller.mutate(
              (spec) => spec.copyWith(author: value),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: state.dirty ? () => _save(context) : null,
            child: const Text('Salvar'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: () => _apply(context),
            child: const Text('Aplicar'),
          ),
          const SizedBox(width: 8),
          TextButton(
            onPressed: () => _export(context),
            child: const Text('Exportar .dky'),
          ),
          IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Sair do editor',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          const SizedBox(width: 12),
        ],
      ),
      body: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: const ThemeStudioPreview(
                    screenId: ThemeComponentIds.screenTimer),
              ),
            ),
          ),
          SizedBox(
            width: 340,
            child: _ContextualPanel(state: state),
          ),
        ],
      ),
    );
  }

  Future<void> _save(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final draft = _controller.draft;
    final resources = ref.read(studioResourcesProvider);
    try {
      await store.installSpec(draft, assets: resources);
      _controller.markSaved();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Tema salvo: ${draft.name}')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar: ${error.toString()}')),
        );
      }
    }
  }

  Future<void> _apply(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final draft = _controller.draft;
    final resources = ref.read(studioResourcesProvider);
    try {
      await store.installSpec(draft, assets: resources);
      // The v2-aware load() returns the legacy view with real asset bytes,
      // so image/video wallpapers and fonts render through the v1 pipeline.
      final legacy = await store.load(draft.id);
      if (legacy != null) {
        await ref.read(themeNotifierProvider.notifier).setCustomTheme(legacy);
      }
      _controller.markSaved();
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao aplicar: ${error.toString()}')),
        );
      }
    }
  }

  Future<void> _export(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final draft = _controller.draft;
    final destination = await FilePicker.saveFile(
      dialogTitle: 'Exportar tema',
      fileName: '${draft.name}.dky',
    );
    if (destination == null) return;
    try {
      await store.exportSpec(draft.id, destination);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Pacote .dky exportado')),
        );
      }
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao exportar: ${error.toString()}')),
        );
      }
    }
  }
}

/// Compact metadata fields shown inline in the top bar.
class _MetadataField extends StatefulWidget {
  const _MetadataField(
      {required this.label, required this.initial, required this.onCommit});
  final String label;
  final String initial;
  final ValueChanged<String> onCommit;
  @override
  State<_MetadataField> createState() => _MetadataFieldState();
}

class _MetadataFieldState extends State<_MetadataField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 140,
      child: TextField(
        controller: _controller,
        decoration: InputDecoration(labelText: widget.label, isDense: true),
        onSubmitted: widget.onCommit,
        onChanged: widget.onCommit,
      ),
    );
  }
}

/// Right panel: switches the editor by selected component id.
class _ContextualPanel extends ConsumerWidget {
  const _ContextualPanel({required this.state});
  final ThemeStudioState state;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = state.selection;
    Widget body;
    String title;
    switch (selection) {
      case ThemeComponentIds.sidebarContainer:
        title = 'Barra lateral';
        body = const SurfaceEditor(surfaceId: ThemeSurfaceIds.navigationBar);
        break;
      case ThemeComponentIds.topTabsContainer:
        title = 'Barra superior';
        body = const SurfaceEditor(surfaceId: ThemeSurfaceIds.topBar);
        break;
      case ThemeComponentIds.timerDigits:
        title = 'Cronometro (tipografia)';
        body = const _TimerTypographyEditor();
        break;
      case ThemeComponentIds.timerStartButton:
        title = 'Botao INICIAR';
        body = const SurfaceEditor(surfaceId: ThemeSurfaceIds.cards);
        break;
      case ThemeComponentIds.backgroundWallpaper:
        title = 'Fundo e wallpaper';
        body = WallpaperEditor(screenId: ThemeComponentIds.screenTimer);
        break;
      default:
        title = 'Selecionar componente';
        body = const Padding(
          padding: EdgeInsets.all(16),
          child: Text(
            'Clique em um componente da previa para editar suas '
            'propriedades: barra lateral, barra superior, cronometro '
            'ou botao INICIAR.',
          ),
        );
    }
    return Card(
      margin: const EdgeInsets.all(12),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const Divider(),
            Expanded(child: body),
          ],
        ),
      ),
    );
  }
}

/// Edits the timer typography role of the draft (color, size, outline).
class _TimerTypographyEditor extends ConsumerWidget {
  const _TimerTypographyEditor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final spec =
        draft.typography[TypographyRole.timer] ?? const TextStyleSpec();
    return ListView(
      shrinkWrap: true,
      children: [
        _hexField(ref, 'Cor dos numeros', spec.color, (hex) {
          ref.read(themeStudioDraftProvider.notifier).mutate(
                (s) => _withTimer(
                    s,
                    TextStyleSpec(
                        fontAssetId: spec.fontAssetId,
                        weight: spec.weight,
                        size: spec.size,
                        letterSpacing: spec.letterSpacing,
                        height: spec.height,
                        color: hex,
                        opacity: spec.opacity,
                        outline: spec.outline,
                        shadow: spec.shadow,
                        glow: spec.glow)),
              );
        }),
        _sliderField(ref, 'Tamanho', spec.size ?? 64, 400, (v) {
          ref.read(themeStudioDraftProvider.notifier).mutate(
                (s) => _withTimer(
                    s,
                    TextStyleSpec(
                        fontAssetId: spec.fontAssetId,
                        weight: spec.weight,
                        size: v,
                        letterSpacing: spec.letterSpacing,
                        height: spec.height,
                        color: spec.color,
                        opacity: spec.opacity,
                        outline: spec.outline,
                        shadow: spec.shadow,
                        glow: spec.glow)),
              );
        }),
        SwitchListTile(
          title: const Text('Contorno dos numeros'),
          value: spec.outline?.enabled ?? false,
          onChanged: (enabled) {
            final outline = TextOutlineSpec(
              enabled: enabled,
              color: spec.outline?.color ?? '#000000',
              width: spec.outline?.width ?? 2,
              opacity: spec.outline?.opacity ?? 0.9,
            );
            ref.read(themeStudioDraftProvider.notifier).mutate(
                  (s) => _withTimer(
                      s,
                      TextStyleSpec(
                          fontAssetId: spec.fontAssetId,
                          weight: spec.weight,
                          size: spec.size,
                          letterSpacing: spec.letterSpacing,
                          height: spec.height,
                          color: spec.color,
                          opacity: spec.opacity,
                          outline: outline,
                          shadow: spec.shadow,
                          glow: spec.glow)),
                );
          },
        ),
        if (spec.outline?.enabled ?? false) ...[
          _hexField(ref, 'Cor do contorno', spec.outline!.color, (hex) {
            final outline = TextOutlineSpec(
              enabled: true,
              color: hex,
              width: spec.outline!.width,
              opacity: spec.outline!.opacity,
            );
            ref.read(themeStudioDraftProvider.notifier).mutate(
                  (s) => _withTimer(
                      s,
                      TextStyleSpec(
                          fontAssetId: spec.fontAssetId,
                          weight: spec.weight,
                          size: spec.size,
                          letterSpacing: spec.letterSpacing,
                          height: spec.height,
                          color: spec.color,
                          opacity: spec.opacity,
                          outline: outline,
                          shadow: spec.shadow,
                          glow: spec.glow)),
                );
          }),
        ],
      ],
    );
  }
}

ThemeSpec _withTimer(ThemeSpec spec, TextStyleSpec timer) {
  final typography = Map.of(spec.typography);
  typography[TypographyRole.timer] = timer;
  return ThemeSpec(
    id: spec.id,
    name: spec.name,
    author: spec.author,
    description: spec.description,
    version: spec.version,
    basePresetId: spec.basePresetId,
    palette: spec.palette,
    typography: typography,
    wallpaper: spec.wallpaper,
    surfaces: spec.surfaces,
    overrides: spec.overrides,
    screenOverrides: spec.screenOverrides,
  );
}

Widget _hexField(WidgetRef ref, String label, String? value,
    ValueChanged<String> onChanged) {
  final controller = TextEditingController(text: value ?? '');
  return Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: TextField(
      controller: controller,
      decoration: InputDecoration(labelText: label, hintText: '#RRGGBB'),
      onChanged: (text) {
        final match = RegExp(r'^#?[0-9A-Fa-f]{6}$').firstMatch(text.trim());
        if (match != null) {
          final hex = text.trim();
          final normalized =
              (hex.startsWith('#') ? hex.substring(1) : hex).toUpperCase();
          onChanged('#$normalized');
        }
      },
    ),
  );
}

Widget _sliderField(WidgetRef ref, String label, double value, double max,
    ValueChanged<double> onChanged) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 12)),
      Slider(
        value: value.clamp(0.0, max),
        max: max,
        onChanged: onChanged,
      ),
    ],
  );
}
