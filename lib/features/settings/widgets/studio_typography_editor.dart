import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/resolved_text_style.dart';
import '../../../core/theme/theme_spec.dart';
import '../../../core/localization/app_translation.dart';
import '../theme_studio_controller.dart';
import 'studio_fonts.dart';
import 'studio_surface_editor.dart';

/// Display order for the role dropdown. Generic roles first, the
/// cronômetro-specific one last because it is the most detailed.
const List<TypographyRole> studioTypographyRoleOrder = <TypographyRole>[
  TypographyRole.app,
  TypographyRole.title,
  TypographyRole.body,
  TypographyRole.button,
  TypographyRole.navigation,
  TypographyRole.field,
  TypographyRole.number,
  TypographyRole.timer,
];

/// Human label for a typography role. Portuguese literal without [t].
String studioTypographyRoleLabel(TypographyRole role, [AppTranslation? t]) {
  final String key;
  final String label;
  switch (role) {
    case TypographyRole.app:
      key = 'studio_role_app';
      label = 'Aplicativo';
      break;
    case TypographyRole.title:
      key = 'studio_role_title';
      label = 'Títulos';
      break;
    case TypographyRole.body:
      key = 'studio_role_body';
      label = 'Texto corrido';
      break;
    case TypographyRole.button:
      key = 'studio_role_button';
      label = 'Botões';
      break;
    case TypographyRole.navigation:
      key = 'studio_role_navigation';
      label = 'Navegação';
      break;
    case TypographyRole.field:
      key = 'studio_role_field';
      label = 'Campos';
      break;
    case TypographyRole.number:
      key = 'studio_role_number';
      label = 'Números';
      break;
    case TypographyRole.timer:
      key = 'studio_role_timer';
      label = 'Cronômetro';
      break;
  }
  if (t == null) return label;
  return t.tr(key, fallback: label);
}

/// Immutable update for [TextStyleSpec]. Null arguments keep the previous
/// value, so changing one property never resets the rest of the role.
TextStyleSpec studioCopyTextStyle(
  TextStyleSpec style, {
  String? fontAssetId,
  bool clearFont = false,
  int? weight,
  double? size,
  double? letterSpacing,
  double? height,
  String? color,
  double? opacity,
  TextOutlineSpec? outline,
  bool clearOutline = false,
  TextShadowSpec? shadow,
  bool clearShadow = false,
  TextGlowSpec? glow,
  bool clearGlow = false,
}) {
  return TextStyleSpec(
    fontAssetId: clearFont ? null : (fontAssetId ?? style.fontAssetId),
    weight: weight ?? style.weight,
    size: size ?? style.size,
    letterSpacing: letterSpacing ?? style.letterSpacing,
    height: height ?? style.height,
    color: color ?? style.color,
    opacity: opacity ?? style.opacity,
    outline: clearOutline ? null : (outline ?? style.outline),
    shadow: clearShadow ? null : (shadow ?? style.shadow),
    glow: clearGlow ? null : (glow ?? style.glow),
  );
}

/// Edits ANY typography role of the draft: font asset, color, size, weight,
/// spacing, outline, shadow and glow.
///
/// Before this existed only `TypographyRole.timer` was reachable from the
/// Studio, so the other seven roles could never be authored even though the
/// schema, the resolver and the package format already supported them.
class TypographyEditor extends ConsumerStatefulWidget {
  const TypographyEditor({
    super.key,
    this.initialRole = TypographyRole.timer,
    this.screenId,
  });

  final TypographyRole initialRole;
  final String? screenId;

  @override
  ConsumerState<TypographyEditor> createState() => _TypographyEditorState();
}

class _TypographyEditorState extends ConsumerState<TypographyEditor> {
  late TypographyRole _role = widget.initialRole;

  String get _group => 'typo:${_role.name}';

  /// Whether the current role is scoped to the editor's screen.
  bool _isScoped(ThemeSpec spec) =>
      widget.screenId != null &&
      spec.screenOverrides[widget.screenId]?['typography']?[_role.name] != null;

  @override
  Widget build(BuildContext context) {
    final spec = ref.watch(themeStudioDraftProvider).draft;
    final t = ref.watch(appTranslationProvider);
    final scoped = _isScoped(spec);
    final style = spec.typographyFor(_role, screenId: widget.screenId) ??
        const TextStyleSpec();
    final aliases = ref.watch(studioFontAliasesProvider).valueOrNull ??
        const <String, String>{};
    final preview = resolveThemeTextStyle(
      Theme.of(context).textTheme.titleLarge ?? const TextStyle(fontSize: 20),
      style,
      fallbackColor: Theme.of(context).colorScheme.onSurface,
      fontAlias: style.fontAssetId == null ? null : aliases[style.fontAssetId],
    );
    return ListView(
      shrinkWrap: true,
      children: [
        if (widget.screenId != null) ...[
          // Scope first: it decides what every control below actually edits.
          SwitchListTile(
            title: Text(
              t.tr(
                'studio_scope_screen_only',
                fallback: 'Aplicar apenas nesta tela',
              ),
            ),
            subtitle: Text(
              scoped
                  ? t.tr(
                      'studio_scope_typography_override',
                      fallback:
                          'Esta tela tem tipografia própria; a global fica intacta',
                    )
                  : t.tr(
                      'studio_scope_typography_global',
                      fallback:
                          'Editando a tipografia global de todas as telas',
                    ),
            ),
            value: scoped,
            onChanged: (value) => _setScope(value),
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
        ],
        DropdownButtonFormField<TypographyRole>(
          initialValue: _role,
          isExpanded: true,
          decoration: InputDecoration(
            labelText: t.tr(
              'studio_role_label',
              fallback: 'Papel da tipografia',
            ),
            isDense: true,
          ),
          items: [
            for (final role in studioTypographyRoleOrder)
              DropdownMenuItem<TypographyRole>(
                value: role,
                child: Text(studioTypographyRoleLabel(role, t)),
              ),
          ],
          onChanged: (value) {
            if (value != null && value != _role) {
              setState(() => _role = value);
            }
          },
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
          decoration: BoxDecoration(
            color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text('Aa 123', style: preview, textAlign: TextAlign.center),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          icon: const Icon(Icons.text_fields),
          label: Text(
            t.tr('studio_import_font', fallback: 'Importar fonte (TTF/OTF)'),
          ),
          onPressed: _importFont,
        ),
        if (style.fontAssetId != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Text(
              'Fonte: ${style.fontAssetId}',
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              // removeResource already strips the reference from every role
              // and from the wallpaper, so the bytes and the spec stay in
              // sync as a single undo step.
              onPressed: () => ref
                  .read(themeStudioDraftProvider.notifier)
                  .removeResource(style.fontAssetId!),
              icon: const Icon(Icons.delete_outline),
              label:
                  Text(t.tr('studio_remove_font', fallback: 'Remover fonte')),
            ),
          ),
        ],
        StudioColorField(
          label: t.tr('studio_text_color', fallback: 'Cor do texto'),
          value: style.color,
          onChanged: (hex) => _patch(
            (current) => studioCopyTextStyle(current, color: hex),
          ),
        ),
        StudioSlider(
          label: t.tr('studio_font_size', fallback: 'Tamanho'),
          value: style.size ?? 16,
          max: 400,
          group: '$_group:size',
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, size: value),
            group: '$_group:size',
          ),
        ),
        StudioSlider(
          label: t.tr('studio_font_weight', fallback: 'Peso da fonte'),
          value: (style.weight ?? 400).toDouble(),
          min: 100,
          max: 900,
          group: '$_group:weight',
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, weight: value.round()),
            group: '$_group:weight',
          ),
        ),
        StudioSlider(
          label: t.tr(
            'studio_letter_spacing',
            fallback: 'Espaçamento entre letras',
          ),
          value: style.letterSpacing ?? 0,
          min: -5,
          max: 20,
          group: '$_group:letterSpacing',
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, letterSpacing: value),
            group: '$_group:letterSpacing',
          ),
        ),
        StudioSlider(
          label: t.tr('studio_line_height', fallback: 'Altura da linha'),
          value: style.height ?? 1.2,
          min: 0.8,
          max: 3,
          group: '$_group:height',
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, height: value),
            group: '$_group:height',
          ),
        ),
        StudioSlider(
          label: t.tr('studio_opacity', fallback: 'Opacidade'),
          value: style.opacity ?? 1,
          max: 1,
          group: '$_group:opacity',
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, opacity: value),
            group: '$_group:opacity',
          ),
        ),
        _OutlineControls(
          outline: style.outline,
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, outline: value),
          ),
          clear: () => _patch(
            (current) => studioCopyTextStyle(current, clearOutline: true),
          ),
          group: _group,
        ),
        _ShadowControls(
          shadow: style.shadow,
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, shadow: value),
          ),
          clear: () => _patch(
            (current) => studioCopyTextStyle(current, clearShadow: true),
          ),
          group: _group,
        ),
        _GlowControls(
          glow: style.glow,
          onChanged: (value) => _patch(
            (current) => studioCopyTextStyle(current, glow: value),
          ),
          clear: () => _patch(
            (current) => studioCopyTextStyle(current, clearGlow: true),
          ),
          group: _group,
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: spec.typography.containsKey(_role) ? _resetRole : null,
            icon: const Icon(Icons.restart_alt),
            label: Text(
              t.tr(
                'studio_remove_role_style',
                fallback: 'Remover estilo deste papel',
              ),
            ),
          ),
        ),
      ],
    );
  }

  void _patch(
    TextStyleSpec Function(TextStyleSpec current) update, {
    String? group,
  }) {
    final role = _role;
    final screenId = widget.screenId;
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final scoped = screenId != null &&
            spec.screenOverrides[screenId]?['typography']?[role.name] != null;
        return spec.withTypographyOverride(
          role,
          update(
            spec.typographyFor(role, screenId: screenId) ??
                const TextStyleSpec(),
          ),
          screenId: scoped ? screenId : null,
        );
      },
      group: group ?? _group,
    );
  }

  /// Enabling the scope copies the global role style into the override;
  /// disabling removes only this screen's typography override.
  void _setScope(bool scoped) {
    final role = _role;
    final screenId = widget.screenId;
    ref.read(themeStudioDraftProvider.notifier).mutate(
          (spec) => spec.withTypographyOverride(
            role,
            scoped ? (spec.typographyFor(role) ?? const TextStyleSpec()) : null,
            screenId: screenId,
          ),
          group: 'typo-scope:${screenId ?? 'global'}:${role.name}',
        );
  }

  void _resetRole() {
    final role = _role;
    final screenId = widget.screenId;
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final scoped = screenId != null &&
            spec.screenOverrides[screenId]?['typography']?[role.name] != null;
        return spec.withTypographyOverride(role, null,
            screenId: scoped ? screenId : null);
      },
      group: '$_group:reset',
    );
  }

  Future<void> _importFont() async {
    final role = _role;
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
        updateSpec: (spec) {
          final scoped = widget.screenId != null &&
              spec.screenOverrides[widget.screenId]?['typography']
                      ?[role.name] !=
                  null;
          return spec.withTypographyOverride(
            role,
            studioCopyTextStyle(
              spec.typographyFor(role,
                      screenId: scoped ? widget.screenId : null) ??
                  const TextStyleSpec(),
              fontAssetId: fontAssetId,
            ),
            screenId: scoped ? widget.screenId : null,
          );
        },
      );
    });
  }
}

/// Outline toggle plus its color and width sliders.
class _OutlineControls extends ConsumerWidget {
  const _OutlineControls({
    required this.outline,
    required this.onChanged,
    required this.clear,
    required this.group,
  });

  final TextOutlineSpec? outline;
  final ValueChanged<TextOutlineSpec> onChanged;
  final VoidCallback clear;
  final String group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = outline;
    final t = ref.watch(appTranslationProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title:
              Text(t.tr('studio_text_outline', fallback: 'Contorno do texto')),
          value: current != null,
          onChanged: (enabled) {
            if (!enabled) {
              clear();
              return;
            }
            onChanged(const TextOutlineSpec(
              enabled: true,
              color: '#000000',
              width: 2,
              opacity: 0.9,
            ));
          },
        ),
        if (current != null) ...[
          StudioColorField(
            label: t.tr('studio_outline_color', fallback: 'Cor do contorno'),
            value: current.color,
            onChanged: (hex) => onChanged(TextOutlineSpec(
              enabled: true,
              color: hex,
              width: current.width,
              opacity: current.opacity,
            )),
          ),
          StudioSlider(
            label: t.tr(
              'studio_outline_width',
              fallback: 'Espessura do contorno',
            ),
            value: current.width,
            max: 24,
            group: '$group:outlineWidth',
            onChanged: (value) => onChanged(TextOutlineSpec(
              enabled: true,
              color: current.color,
              width: value,
              opacity: current.opacity,
            )),
          ),
        ],
      ],
    );
  }
}

/// Shadow toggle plus its color, opacity and blur sliders.
class _ShadowControls extends ConsumerWidget {
  const _ShadowControls({
    required this.shadow,
    required this.onChanged,
    required this.clear,
    required this.group,
  });

  final TextShadowSpec? shadow;
  final ValueChanged<TextShadowSpec> onChanged;
  final VoidCallback clear;
  final String group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = shadow;
    final t = ref.watch(appTranslationProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(t.tr('studio_text_shadow', fallback: 'Sombra do texto')),
          value: current != null,
          onChanged: (enabled) {
            if (!enabled) {
              clear();
              return;
            }
            onChanged(const TextShadowSpec(
              color: '#000000',
              opacity: 0.7,
              offsetX: 0,
              offsetY: 2,
              blur: 8,
            ));
          },
        ),
        if (current != null) ...[
          StudioColorField(
            label: t.tr('studio_shadow_color', fallback: 'Cor da sombra'),
            value: current.color,
            onChanged: (hex) => onChanged(TextShadowSpec(
              color: hex,
              opacity: current.opacity,
              offsetX: current.offsetX,
              offsetY: current.offsetY,
              blur: current.blur,
            )),
          ),
          StudioSlider(
            label: t.tr('studio_shadow_blur', fallback: 'Desfoque da sombra'),
            value: current.blur,
            max: 60,
            group: '$group:shadowBlur',
            onChanged: (value) => onChanged(TextShadowSpec(
              color: current.color,
              opacity: current.opacity,
              offsetX: current.offsetX,
              offsetY: current.offsetY,
              blur: value,
            )),
          ),
          StudioSlider(
            label: t.tr(
              'studio_shadow_opacity',
              fallback: 'Opacidade da sombra',
            ),
            value: current.opacity,
            max: 1,
            group: '$group:shadowOpacity',
            onChanged: (value) => onChanged(TextShadowSpec(
              color: current.color,
              opacity: value,
              offsetX: current.offsetX,
              offsetY: current.offsetY,
              blur: current.blur,
            )),
          ),
        ],
      ],
    );
  }
}

/// Glow toggle plus its color, radius and opacity sliders.
class _GlowControls extends ConsumerWidget {
  const _GlowControls({
    required this.glow,
    required this.onChanged,
    required this.clear,
    required this.group,
  });

  final TextGlowSpec? glow;
  final ValueChanged<TextGlowSpec> onChanged;
  final VoidCallback clear;
  final String group;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = glow;
    final t = ref.watch(appTranslationProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SwitchListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          title: Text(t.tr('studio_text_glow', fallback: 'Brilho do texto')),
          value: current != null,
          onChanged: (enabled) {
            if (!enabled) {
              clear();
              return;
            }
            onChanged(const TextGlowSpec(
              color: '#FFFFFF',
              radius: 12,
              opacity: 0.8,
            ));
          },
        ),
        if (current != null) ...[
          StudioColorField(
            label: t.tr('studio_glow_color', fallback: 'Cor do brilho'),
            value: current.color,
            onChanged: (hex) => onChanged(TextGlowSpec(
              color: hex,
              radius: current.radius,
              opacity: current.opacity,
            )),
          ),
          StudioSlider(
            label: t.tr('studio_glow_radius', fallback: 'Raio do brilho'),
            value: current.radius,
            max: 60,
            group: '$group:glowRadius',
            onChanged: (value) => onChanged(TextGlowSpec(
              color: current.color,
              radius: value,
              opacity: current.opacity,
            )),
          ),
        ],
      ],
    );
  }
}
