import 'dart:typed_data';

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
  late final void Function() _removeStateListener;

  @override
  void initState() {
    super.initState();
    _controller = ThemeStudioController(initial: widget.initialSpec);
    // The screen owns the controller and rebuilds itself on every change;
    // descendants receive it through the nested provider scope below.
    _removeStateListener = _controller.addListener(_onStateChanged);
  }

  void _onStateChanged(ThemeStudioState state) {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _removeStateListener();
    // The nested autoDispose provider owns the controller lifecycle and
    // disposes it when the scope unmounts; disposing here too would throw.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.view;
    final draft = state.draft;
    return ProviderScope(
      overrides: [
        themeStudioDraftProvider.overrideWith((ref) => _controller),
      ],
      child: Scaffold(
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
        body: Column(
          children: [
            Material(
              color: Theme.of(context).colorScheme.surface,
              child: Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _MetadataField(
                      label: 'Nome do tema',
                      initial: draft.name,
                      width: 180,
                      onCommit: (value) => _controller.mutate(
                        (spec) => spec.copyWith(name: value),
                      ),
                    ),
                    _MetadataField(
                      label: 'Autor',
                      initial: draft.author,
                      width: 140,
                      onCommit: (value) => _controller.mutate(
                        (spec) => spec.copyWith(author: value),
                      ),
                    ),
                    Text('Base: ${draft.basePresetId}',
                        style: Theme.of(context).textTheme.bodySmall),
                    if (state.dirty)
                      Text(
                        'Nao salvo',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                            fontSize: 12),
                      ),
                  ],
                ),
              ),
            ),
            Expanded(
              child: Row(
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
            ),
          ],
        ),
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
      {required this.label,
      required this.initial,
      required this.onCommit,
      this.width = 140});
  final String label;
  final String initial;
  final ValueChanged<String> onCommit;
  final double width;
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
      width: widget.width,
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
        title = 'Componentes e recursos';
        body = const _ResourcesPanel();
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

/// Resource manager (v1): lists every imported asset with size and
/// usage, and removes both the bytes and any spec references.
class _ResourcesPanel extends ConsumerWidget {
  const _ResourcesPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resources = ref.watch(studioResourcesProvider);
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final entries = resources.entries.toList(growable: false);
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Clique em um componente da previa para editar suas '
          'propriedades, ou importe imagens/videos no painel de Fundo '
          'e fontes no painel do Cronometro.',
        ),
      );
    }
    return ListView(
      shrinkWrap: true,
      children: [
        for (final entry in entries)
          ListTile(
            dense: true,
            leading: Icon(
              entry.key.startsWith('assets/fonts/')
                  ? Icons.text_fields
                  : entry.key.startsWith('assets/videos/')
                      ? Icons.movie
                      : Icons.image,
            ),
            title: Text(entry.key,
                style: const TextStyle(fontSize: 12),
                overflow: TextOverflow.ellipsis),
            subtitle: Text(_usageLabel(draft, entry),
                style: const TextStyle(fontSize: 11)),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: 'Remover recurso',
              onPressed: () => _remove(ref, entry.key),
            ),
          ),
      ],
    );
  }

  String _usageLabel(ThemeSpec draft, MapEntry<String, Uint8List> entry) {
    final size = '${(entry.value.length / 1024).toStringAsFixed(0)} KB';
    final usedAsWallpaper = draft.wallpaper.assetId == entry.key ||
        draft.wallpaper.perScreen.values
            .any((wallpaper) => wallpaper.assetId == entry.key);
    final usedAsFont =
        draft.typography.values.any((style) => style.fontAssetId == entry.key);
    final usage = usedAsWallpaper || usedAsFont ? 'em uso' : 'nao utilizado';
    return '$size · $usage';
  }

  void _remove(WidgetRef ref, String assetId) {
    ref.read(studioResourcesProvider.notifier).state = {
      for (final entry in ref.read(studioResourcesProvider).entries)
        if (entry.key != assetId) entry.key: entry.value,
    };
    ref.read(themeStudioDraftProvider.notifier).mutate((spec) {
      var wallpaper = spec.wallpaper;
      if (wallpaper.assetId == assetId) {
        wallpaper = const ThemeWallpaper(kind: 'color', color: '#000000');
      }
      final typography = Map.of(spec.typography);
      for (final role in typography.keys.toList()) {
        final style = typography[role]!;
        if (style.fontAssetId == assetId) {
          typography[role] = TextStyleSpec(
            weight: style.weight,
            size: style.size,
            letterSpacing: style.letterSpacing,
            height: style.height,
            color: style.color,
            opacity: style.opacity,
            outline: style.outline,
            shadow: style.shadow,
            glow: style.glow,
          );
        }
      }
      return ThemeSpec(
        id: spec.id,
        name: spec.name,
        author: spec.author,
        description: spec.description,
        version: spec.version,
        basePresetId: spec.basePresetId,
        palette: spec.palette,
        typography: typography,
        wallpaper: wallpaper,
        surfaces: spec.surfaces,
        overrides: spec.overrides,
        screenOverrides: spec.screenOverrides,
      );
    });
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
        OutlinedButton.icon(
          icon: const Icon(Icons.text_fields),
          label: const Text('Importar fonte (TTF/OTF)'),
          onPressed: () async {
            final picked = await FilePicker.pickFiles(
              type: FileType.custom,
              allowedExtensions: ['ttf', 'otf'],
              withData: true,
            );
            if (picked == null || picked.files.isEmpty) return;
            final file = picked.files.single;
            final bytes = file.bytes;
            if (bytes == null || bytes.isEmpty) return;
            final safeName =
                file.name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
            const assetId = 'assets/fonts/';
            final fontAssetId = assetId + safeName;
            ref.read(studioResourcesProvider.notifier).state = {
              ...ref.read(studioResourcesProvider),
              fontAssetId: Uint8List.fromList(bytes),
            };
            ref.read(themeStudioDraftProvider.notifier).mutate(
                  (s) => _withTimer(
                    s,
                    TextStyleSpec(
                      fontAssetId: fontAssetId,
                      weight: spec.weight,
                      size: spec.size,
                      letterSpacing: spec.letterSpacing,
                      height: spec.height,
                      color: spec.color,
                      opacity: spec.opacity,
                      outline: spec.outline,
                      shadow: spec.shadow,
                      glow: spec.glow,
                    ),
                  ),
                );
          },
        ),
        if (spec.fontAssetId != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text('Fonte: ${spec.fontAssetId}',
                style: Theme.of(context).textTheme.bodySmall),
          ),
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
