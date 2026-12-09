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
/// [initialResources] opens an existing v2 theme with its bytes hydrated.
/// Both spec and resources remain isolated from the active theme until Apply.
class ThemeStudioScreen extends ConsumerStatefulWidget {
  const ThemeStudioScreen({
    super.key,
    required this.initialSpec,
    this.initialResources = const <String, List<int>>{},
  });

  final ThemeSpec initialSpec;
  final Map<String, List<int>> initialResources;

  @override
  ConsumerState<ThemeStudioScreen> createState() => _ThemeStudioScreenState();
}

class _ThemeStudioScreenState extends ConsumerState<ThemeStudioScreen> {
  late final ThemeStudioController _controller;
  late final void Function() _removeStateListener;

  @override
  void initState() {
    super.initState();
    _controller = ThemeStudioController(
      initial: widget.initialSpec,
      initialResources: widget.initialResources,
    );
    _removeStateListener = _controller.addListener(_onStateChanged);
  }

  void _onStateChanged(ThemeStudioState state) {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _removeStateListener();
    // The nested autoDispose provider owns the controller lifecycle.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.view;
    final draft = state.spec;
    return ProviderScope(
      overrides: [
        themeStudioDraftProvider.overrideWith((ref) => _controller),
      ],
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Desky Theme Studio'),
          actions: [
            if (state.busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12),
                child: Center(
                  child: SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              ),
            IconButton(
              icon: const Icon(Icons.undo),
              tooltip: 'Desfazer',
              onPressed: state.canUndo && !state.busy ? _controller.undo : null,
            ),
            IconButton(
              icon: const Icon(Icons.redo),
              tooltip: 'Refazer',
              onPressed: state.canRedo && !state.busy ? _controller.redo : null,
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed:
                  state.dirty && !state.busy ? () => _save(context) : null,
              child: const Text('Salvar'),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: state.busy ? null : () => _apply(context),
              child: const Text('Aplicar'),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: state.busy ? null : () => _export(context),
              child: const Text('Exportar .dky'),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: 'Sair do editor',
              onPressed:
                  state.busy ? null : () => Navigator.of(context).maybePop(),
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
                      enabled: !state.busy,
                      group: 'metadata:name',
                      onCommit: (value) => _controller.mutate(
                        (spec) => spec.copyWith(name: value),
                        group: 'metadata:name',
                      ),
                    ),
                    _MetadataField(
                      label: 'Autor',
                      initial: draft.author,
                      width: 140,
                      enabled: !state.busy,
                      group: 'metadata:author',
                      onCommit: (value) => _controller.mutate(
                        (spec) => spec.copyWith(author: value),
                        group: 'metadata:author',
                      ),
                    ),
                    Text(
                      'Base: ${draft.basePresetId}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (state.dirty)
                      Text(
                        'Não salvo',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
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
                          screenId: ThemeComponentIds.screenTimer,
                        ),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 340,
                    child: AbsorbPointer(
                      absorbing: state.busy,
                      child: _ContextualPanel(state: state),
                    ),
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
    final revision = _controller.revision;
    var savedName = _controller.spec.name;
    try {
      final ran = await _controller.runExclusive((snapshot) async {
        savedName = snapshot.spec.name;
        await store.installSpec(snapshot.spec, assets: snapshot.resources);
      });
      if (!ran) return;
      final saved = _controller.markSaved(expectedRevision: revision);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            saved
                ? 'Tema salvo: $savedName'
                : 'Revisão salva; alterações recentes continuam pendentes.',
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao salvar: $error')),
        );
      }
    }
  }

  Future<void> _apply(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final themeNotifier = ref.read(themeNotifierProvider.notifier);
    final revision = _controller.revision;
    var applied = false;
    try {
      final ran = await _controller.runExclusive((snapshot) async {
        await store.installSpec(snapshot.spec, assets: snapshot.resources);
        if (!_controller.isCurrentRevision(revision)) return;
        final legacy = await store.load(snapshot.spec.id);
        if (legacy == null) {
          throw StateError('Tema instalado não pôde ser carregado.');
        }
        if (!_controller.isCurrentRevision(revision)) return;
        await themeNotifier.setCustomTheme(legacy);
        applied = true;
      });
      if (!ran) return;
      final saved = _controller.markSaved(expectedRevision: revision);
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            applied
                ? (saved
                    ? 'Tema aplicado.'
                    : 'Revisão aplicada; alterações recentes continuam pendentes.')
                : 'O rascunho mudou; a revisão anterior não foi aplicada.',
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao aplicar: $error')),
        );
      }
    }
  }

  Future<void> _export(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    var exported = false;
    try {
      final ran = await _controller.runExclusive((snapshot) async {
        final safeName =
            snapshot.spec.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
        final destination = await FilePicker.saveFile(
          dialogTitle: 'Exportar tema',
          fileName: '$safeName.dky',
        );
        if (destination == null ||
            destination.isEmpty ||
            !_controller.mounted) {
          return;
        }
        await store.exportSpecDraft(
          snapshot.spec,
          destination,
          assets: snapshot.resources,
        );
        exported = true;
      });
      if (!ran || !exported || !context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Pacote .dky exportado')),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Erro ao exportar: $error')),
        );
      }
    }
  }
}

/// Compact metadata fields shown inline in the top bar.
class _MetadataField extends ConsumerStatefulWidget {
  const _MetadataField({
    required this.label,
    required this.initial,
    required this.onCommit,
    required this.group,
    required this.enabled,
    this.width = 140,
  });

  final String label;
  final String initial;
  final ValueChanged<String> onCommit;
  final String group;
  final bool enabled;
  final double width;

  @override
  ConsumerState<_MetadataField> createState() => _MetadataFieldState();
}

class _MetadataFieldState extends ConsumerState<_MetadataField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.initial);
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(() {
      final controller = ref.read(themeStudioDraftProvider.notifier);
      if (_focusNode.hasFocus) {
        controller.beginGroup(widget.group);
      } else {
        controller.endGroup();
      }
    });
  }

  @override
  void didUpdateWidget(covariant _MetadataField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initial != oldWidget.initial &&
        _controller.text != widget.initial) {
      _controller.value = TextEditingValue(
        text: widget.initial,
        selection: TextSelection.collapsed(offset: widget.initial.length),
      );
    }
  }

  @override
  void dispose() {
    _focusNode.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.width,
      child: TextField(
        controller: _controller,
        focusNode: _focusNode,
        enabled: widget.enabled,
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
        title = 'Cronômetro (tipografia)';
        body = const _TimerTypographyEditor();
        break;
      case ThemeComponentIds.timerStartButton:
        title = 'Botão INICIAR';
        body = const SurfaceEditor(surfaceId: ThemeSurfaceIds.cards);
        break;
      case ThemeComponentIds.backgroundWallpaper:
        title = 'Fundo e wallpaper';
        body = const WallpaperEditor(screenId: ThemeComponentIds.screenTimer);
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

/// Lists imported bytes and their actual global/per-screen usage.
class _ResourcesPanel extends ConsumerWidget {
  const _ResourcesPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final resources = ref.watch(studioResourcesProvider);
    final draft = ref.watch(themeStudioDraftProvider).spec;
    final entries = resources.entries.toList(growable: false)
      ..sort((a, b) => a.key.compareTo(b.key));
    if (entries.isEmpty) {
      return const Padding(
        padding: EdgeInsets.all(16),
        child: Text(
          'Clique em um componente da prévia para editar suas '
          'propriedades, ou importe imagens/vídeos no painel de Fundo '
          'e fontes no painel do Cronômetro.',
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
            title: Text(
              entry.key,
              style: const TextStyle(fontSize: 12),
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(
              _usageLabel(draft, entry),
              style: const TextStyle(fontSize: 11),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: 'Remover recurso',
              onPressed: () => ref
                  .read(themeStudioDraftProvider.notifier)
                  .removeResource(entry.key),
            ),
          ),
      ],
    );
  }

  String _usageLabel(ThemeSpec draft, MapEntry<String, Uint8List> entry) {
    final size = '${(entry.value.length / 1024).toStringAsFixed(0)} KB';
    final usage =
        studioSpecUsesResource(draft, entry.key) ? 'em uso' : 'não utilizado';
    return '$size · $usage';
  }
}

/// Edits the timer typography role of the draft (font, color, size, outline).
class _TimerTypographyEditor extends ConsumerWidget {
  const _TimerTypographyEditor();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final spec = ref
            .watch(themeStudioDraftProvider)
            .spec
            .typography[TypographyRole.timer] ??
        const TextStyleSpec();
    return ListView(
      shrinkWrap: true,
      children: [
        OutlinedButton.icon(
          icon: const Icon(Icons.text_fields),
          label: const Text('Importar fonte (TTF/OTF)'),
          onPressed: () => _importFont(ref),
        ),
        if (spec.fontAssetId != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Fonte: ${spec.fontAssetId}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          TextButton.icon(
            onPressed: () => ref
                .read(themeStudioDraftProvider.notifier)
                .removeResource(spec.fontAssetId!),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Remover fonte'),
          ),
        ],
        StudioColorField(
          label: 'Cor dos números',
          value: spec.color,
          onChanged: (hex) => _patchTimer(
            ref,
            (current) => _copyTextStyle(current, color: hex),
          ),
        ),
        StudioSlider(
          label: 'Tamanho',
          value: spec.size ?? 64,
          max: 400,
          group: 'timer:size',
          onChanged: (value) => _patchTimer(
            ref,
            (current) => _copyTextStyle(current, size: value),
            group: 'timer:size',
          ),
        ),
        StudioSlider(
          label: 'Opacidade dos números',
          value: spec.opacity ?? 1,
          max: 1,
          group: 'timer:opacity',
          onChanged: (value) => _patchTimer(
            ref,
            (current) => _copyTextStyle(current, opacity: value),
            group: 'timer:opacity',
          ),
        ),
        SwitchListTile(
          title: const Text('Contorno dos números'),
          value: spec.outline?.enabled ?? false,
          onChanged: (enabled) => _patchTimer(
            ref,
            (current) => _copyTextStyle(
              current,
              outline: TextOutlineSpec(
                enabled: enabled,
                color: current.outline?.color ?? '#000000',
                width: current.outline?.width ?? 2,
                opacity: current.outline?.opacity ?? 0.9,
              ),
            ),
          ),
        ),
        if (spec.outline?.enabled ?? false) ...[
          StudioColorField(
            label: 'Cor do contorno',
            value: spec.outline!.color,
            onChanged: (hex) => _patchTimer(
              ref,
              (current) => _copyTextStyle(
                current,
                outline: TextOutlineSpec(
                  enabled: true,
                  color: hex,
                  width: current.outline!.width,
                  opacity: current.outline!.opacity,
                ),
              ),
            ),
          ),
          StudioSlider(
            label: 'Espessura do contorno',
            value: spec.outline!.width,
            max: 24,
            group: 'timer:outlineWidth',
            onChanged: (value) => _patchTimer(
              ref,
              (current) => _copyTextStyle(
                current,
                outline: TextOutlineSpec(
                  enabled: true,
                  color: current.outline!.color,
                  width: value,
                  opacity: current.outline!.opacity,
                ),
              ),
              group: 'timer:outlineWidth',
            ),
          ),
        ],
      ],
    );
  }

  Future<void> _importFont(WidgetRef ref) async {
    final controller = ref.read(themeStudioDraftProvider.notifier);
    await controller.runExclusive((_) async {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['ttf', 'otf'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !controller.mounted) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;
      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
      final fontAssetId = 'assets/fonts/$safeName';
      controller.putResource(
        fontAssetId,
        Uint8List.fromList(bytes),
        updateSpec: (spec) => _patchTimerSpec(
          spec,
          (current) => _copyTextStyle(current, fontAssetId: fontAssetId),
        ),
      );
    });
  }

  void _patchTimer(
    WidgetRef ref,
    TextStyleSpec Function(TextStyleSpec current) update, {
    String? group,
  }) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
          (spec) => _patchTimerSpec(spec, update),
          group: group,
        );
  }
}

ThemeSpec _patchTimerSpec(
  ThemeSpec spec,
  TextStyleSpec Function(TextStyleSpec current) update,
) {
  final typography = Map.of(spec.typography);
  final current = typography[TypographyRole.timer] ?? const TextStyleSpec();
  typography[TypographyRole.timer] = update(current);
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

TextStyleSpec _copyTextStyle(
  TextStyleSpec style, {
  String? fontAssetId,
  int? weight,
  double? size,
  double? letterSpacing,
  double? height,
  String? color,
  double? opacity,
  TextOutlineSpec? outline,
  TextShadowSpec? shadow,
  TextGlowSpec? glow,
}) {
  return TextStyleSpec(
    fontAssetId: fontAssetId ?? style.fontAssetId,
    weight: weight ?? style.weight,
    size: size ?? style.size,
    letterSpacing: letterSpacing ?? style.letterSpacing,
    height: height ?? style.height,
    color: color ?? style.color,
    opacity: opacity ?? style.opacity,
    outline: outline ?? style.outline,
    shadow: shadow ?? style.shadow,
    glow: glow ?? style.glow,
  );
}
