import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_component_ids.dart';
import '../../../core/theme/theme_spec.dart';
import '../../../core/localization/app_translation.dart';
import '../theme_notifier.dart';
import '../theme_studio_controller.dart';
import 'studio_palette_editor.dart';
import 'studio_screens.dart';
import 'studio_surface_editor.dart';
import 'studio_typography_editor.dart';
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

  /// Which screen the preview renders and which screen the wallpaper editor
  /// scopes its per-screen override to. Kept in screen state (not in the
  /// spec) because it is pure editor UI, never exported.
  String _previewScreenId = ThemeComponentIds.screenTimer;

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
    final t = ref.watch(appTranslationProvider);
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
              tooltip: t.tr('undo', fallback: 'Desfazer'),
              onPressed: state.canUndo && !state.busy ? _controller.undo : null,
            ),
            IconButton(
              icon: const Icon(Icons.redo),
              tooltip: t.tr('redo', fallback: 'Refazer'),
              onPressed: state.canRedo && !state.busy ? _controller.redo : null,
            ),
            const SizedBox(width: 8),
            FilledButton(
              onPressed:
                  state.dirty && !state.busy ? () => _save(context) : null,
              child: Text(t.tr('save', fallback: 'Salvar')),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: state.busy ? null : () => _apply(context),
              // Not the app-wide `apply` key: its core fallback is the group
              // action "Definir para este Grupo", which overflowed the bar.
              child: Text(t.tr('studio_apply', fallback: 'Aplicar')),
            ),
            const SizedBox(width: 8),
            TextButton(
              onPressed: state.busy ? null : () => _export(context),
              child: Text(
                t.tr('studio_export_dky', fallback: 'Exportar .dky'),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close),
              tooltip: t.tr('studio_exit_editor', fallback: 'Sair do editor'),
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
                      label:
                          t.tr('studio_theme_name', fallback: 'Nome do tema'),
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
                      label: t.tr('author', fallback: 'Autor'),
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
                      t.tr(
                        'studio_base_preset',
                        args: [draft.basePresetId],
                        fallback: 'Base: ${draft.basePresetId}',
                      ),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    if (state.dirty)
                      Text(
                        t.tr('studio_unsaved', fallback: 'Não salvo'),
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                          fontSize: 12,
                        ),
                      ),
                    const SizedBox(width: 4),
                    ActionChip(
                      avatar: const Icon(Icons.palette_outlined, size: 16),
                      label: Text(t.tr('studio_tab_colors', fallback: 'Cores')),
                      tooltip: t.tr(
                        'studio_tab_colors_tooltip',
                        fallback: 'Editar a paleta do tema',
                      ),
                      onPressed: state.busy
                          ? null
                          : () => _controller
                              .select(ThemeComponentIds.paletteColors),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.text_fields, size: 16),
                      label: Text(
                        t.tr('studio_tab_typography', fallback: 'Tipografia'),
                      ),
                      tooltip: t.tr(
                        'studio_tab_typography_tooltip',
                        fallback: 'Editar todos os papéis de tipografia',
                      ),
                      onPressed: state.busy
                          ? null
                          : () => _controller
                              .select(ThemeComponentIds.typographyRoles),
                    ),
                    ActionChip(
                      avatar: const Icon(Icons.extension_outlined, size: 16),
                      label: Text(
                        t.tr('studio_tab_resources', fallback: 'Recursos'),
                      ),
                      tooltip: t.tr(
                        'studio_tab_resources_tooltip',
                        fallback: 'Ver e remover recursos importados',
                      ),
                      onPressed: state.busy
                          ? null
                          : () => _controller.select(
                                ThemeComponentIds.studioResources,
                              ),
                    ),
                    // Per-screen overrides were unreachable before: both the
                    // preview and the wallpaper editor were pinned to the
                    // timer screen. This selector drives both.
                    SizedBox(
                      width: 190,
                      child: DropdownButtonFormField<String>(
                        initialValue: _previewScreenId,
                        isDense: true,
                        isExpanded: true,
                        decoration: InputDecoration(
                          labelText: t.tr(
                            'studio_preview_screen',
                            fallback: 'Tela da prévia',
                          ),
                          isDense: true,
                        ),
                        items: [
                          for (final id in studioScreenIds)
                            DropdownMenuItem(
                              value: id,
                              child: Text(
                                studioScreenLabel(id, t),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: state.busy
                            ? null
                            : (id) {
                                if (id == null) return;
                                setState(() => _previewScreenId = id);
                              },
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
                        child: ThemeStudioPreview(screenId: _previewScreenId),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 340,
                    child: AbsorbPointer(
                      absorbing: state.busy,
                      child: _ContextualPanel(
                        state: state,
                        previewScreenId: _previewScreenId,
                      ),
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
    final t = ref.read(appTranslationProvider);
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
                ? t.tr(
                    'studio_saved',
                    args: [savedName],
                    fallback: 'Tema salvo: $savedName',
                  )
                : t.tr(
                    'studio_saved_revision',
                    fallback: 'Revisão salva; alterações recentes continuam '
                        'pendentes.',
                  ),
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t.tr(
                'studio_save_error',
                args: ['$error'],
                fallback: 'Erro ao salvar: $error',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _apply(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final themeNotifier = ref.read(themeNotifierProvider.notifier);
    final t = ref.read(appTranslationProvider);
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
                    ? t.tr('studio_applied', fallback: 'Tema aplicado.')
                    : t.tr(
                        'studio_applied_revision',
                        fallback: 'Revisão aplicada; alterações recentes '
                            'continuam pendentes.',
                      ))
                : t.tr(
                    'studio_apply_stale',
                    fallback: 'O rascunho mudou; a revisão anterior não foi '
                        'aplicada.',
                  ),
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t.tr(
                'studio_apply_error',
                args: ['$error'],
                fallback: 'Erro ao aplicar: $error',
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _export(BuildContext context) async {
    final store = ref.read(customThemeStoreProvider);
    final t = ref.read(appTranslationProvider);
    var exported = false;
    try {
      final ran = await _controller.runExclusive((snapshot) async {
        final safeName =
            snapshot.spec.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
        final destination = await FilePicker.saveFile(
          dialogTitle: t.tr('studio_export_title', fallback: 'Exportar tema'),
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
        SnackBar(
          content: Text(
            t.tr('studio_exported', fallback: 'Pacote .dky exportado'),
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              t.tr(
                'studio_export_error',
                args: ['$error'],
                fallback: 'Erro ao exportar: $error',
              ),
            ),
          ),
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
  const _ContextualPanel({
    required this.state,
    required this.previewScreenId,
  });
  final ThemeStudioState state;
  final String previewScreenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final selection = state.selection;
    final t = ref.watch(appTranslationProvider);
    Widget body;
    String title;
    switch (selection) {
      case ThemeComponentIds.sidebarContainer:
        title = t.tr('studio_panel_sidebar', fallback: 'Barra lateral');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.navigationBar,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.topTabsContainer:
        title = t.tr('studio_panel_top_bar', fallback: 'Barra superior');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.topBar,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.timerDigits:
        title = t.tr(
          'studio_panel_timer_typography',
          fallback: 'Cronômetro (tipografia)',
        );
        body = TypographyEditor(
          initialRole: TypographyRole.timer,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.timerStartButton:
        title = t.tr('studio_panel_start_button', fallback: 'Botão INICIAR');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.cards,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.backgroundWallpaper:
        title = t.tr(
          'studio_panel_wallpaper',
          fallback: 'Fundo e wallpaper',
        );
        body = WallpaperEditor(screenId: previewScreenId);
        break;
      case ThemeComponentIds.paletteColors:
        title = t.tr('studio_panel_colors', fallback: 'Cores do tema');
        body = const PaletteEditor();
        break;
      case ThemeComponentIds.typographyRoles:
        title = t.tr('studio_panel_typography', fallback: 'Tipografia');
        body = TypographyEditor(
          initialRole: TypographyRole.app,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.dialogsContainer:
        title = t.tr('studio_panel_dialogs', fallback: 'Diálogos');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.dialogs,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.fieldsInput:
        title = t.tr('studio_panel_fields', fallback: 'Campos de texto');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.fields,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.cardsContainer:
      case ThemeComponentIds.buttonsPrimary:
        title = t.tr(
          'studio_panel_cards_buttons',
          fallback: 'Cartões e botões',
        );
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.cards,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.buttonsSecondary:
        title = t.tr(
          'studio_panel_secondary_buttons',
          fallback: 'Botões secundários',
        );
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.containers,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.appBarTitle:
        title = t.tr('studio_panel_title', fallback: 'Título da barra');
        body = SurfaceEditor(
          surfaceId: ThemeSurfaceIds.titleBar,
          screenId: previewScreenId,
        );
        break;
      case ThemeComponentIds.studioResources:
        title = t.tr(
          'studio_panel_resources',
          fallback: 'Recursos importados',
        );
        body = const _ResourcesPanel();
        break;
      default:
        title = t.tr(
          'studio_panel_components',
          fallback: 'Componentes do tema',
        );
        body = const _NoSelectionPanel();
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
    final t = ref.watch(appTranslationProvider);
    final entries = resources.entries.toList(growable: false)
      ..sort((a, b) => a.key.compareTo(b.key));
    if (entries.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Text(
          t.tr(
            'studio_resources_empty',
            fallback: 'Clique em um componente da prévia para editar suas '
                'propriedades, ou importe imagens/vídeos no painel de Fundo '
                'e fontes no painel do Cronômetro.',
          ),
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
              _usageLabel(t, draft, entry),
              style: const TextStyle(fontSize: 11),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline, size: 18),
              tooltip: t.tr(
                'studio_remove_resource',
                fallback: 'Remover recurso',
              ),
              onPressed: () => ref
                  .read(themeStudioDraftProvider.notifier)
                  .removeResource(entry.key),
            ),
          ),
      ],
    );
  }

  String _usageLabel(
    AppTranslation t,
    ThemeSpec draft,
    MapEntry<String, Uint8List> entry,
  ) {
    final size = '${(entry.value.length / 1024).toStringAsFixed(0)} KB';
    final usage = studioSpecUsesResource(draft, entry.key)
        ? t.tr('studio_in_use', fallback: 'em uso')
        : t.tr('studio_unused', fallback: 'não utilizado');
    return '$size · $usage';
  }
}

/// Shown when nothing specific is selected: explains the three entry points
/// instead of silently reusing another editor's panel.
class _NoSelectionPanel extends ConsumerWidget {
  const _NoSelectionPanel();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final controller = ref.read(themeStudioDraftProvider.notifier);
    final t = ref.watch(appTranslationProvider);
    return ListView(
      shrinkWrap: true,
      children: [
        Text(
          t.tr(
            'studio_no_selection_hint',
            fallback: 'Selecione um componente na prévia para editar '
                'superfícies, ou use os atalhos abaixo.',
          ),
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        ListTile(
          dense: true,
          leading: const Icon(Icons.palette_outlined),
          title: Text(t.tr('studio_panel_colors', fallback: 'Cores do tema')),
          subtitle: Text(
            t.tr(
              'studio_shortcut_colors_sub',
              fallback: 'Paleta completa, 18 cores',
            ),
          ),
          onTap: () => controller.select(ThemeComponentIds.paletteColors),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.text_fields),
          title: Text(t.tr('studio_panel_typography', fallback: 'Tipografia')),
          subtitle: Text(
            t.tr(
              'studio_shortcut_typography_sub',
              fallback: 'Os 8 papéis de texto',
            ),
          ),
          onTap: () => controller.select(ThemeComponentIds.typographyRoles),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.wallpaper_outlined),
          title: Text(
            t.tr('studio_panel_wallpaper', fallback: 'Fundo e wallpaper'),
          ),
          subtitle: Text(
            t.tr(
              'studio_shortcut_wallpaper_sub',
              fallback: 'Cor, imagem ou vídeo',
            ),
          ),
          onTap: () => controller.select(ThemeComponentIds.backgroundWallpaper),
        ),
        ListTile(
          dense: true,
          leading: const Icon(Icons.extension_outlined),
          title: Text(
            t.tr('studio_panel_resources', fallback: 'Recursos importados'),
          ),
          subtitle: Text(
            t.tr(
              'studio_shortcut_resources_sub',
              fallback: 'Fontes, imagens e vídeos em uso',
            ),
          ),
          onTap: () => controller.select(ThemeComponentIds.studioResources),
        ),
      ],
    );
  }
}
