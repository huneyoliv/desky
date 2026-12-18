import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/localization/app_translation.dart';
import '../../../core/theme/theme_spec.dart';
import '../theme_studio_controller.dart';

/// Panel that edits one [ThemeSurface]: style, fill, blur, tint, border,
/// radius and shadow. All changes go through the controller so undo/redo
/// and the live preview stay in sync.
///
/// With [screenId] set, a scope switch decides whether the edits land on the
/// global surface or on `screenOverrides[screenId][surfaceId]`, so a screen
/// can diverge from the rest of the theme (matching the wallpaper editor).
class SurfaceEditor extends ConsumerWidget {
  const SurfaceEditor({super.key, required this.surfaceId, this.screenId});
  final String surfaceId;
  final String? screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final t = ref.watch(appTranslationProvider);
    final scoped = screenId != null &&
        draft.screenOverrides[screenId]?[surfaceId]?['surface'] != null;
    final surface = draft.surfaceFor(surfaceId, screenId: screenId) ??
        const ThemeSurface(style: SurfaceStyle.solid);
    return ListView(
      shrinkWrap: true,
      children: [
        if (screenId != null) ...[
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
                      'studio_scope_surface_override',
                      fallback:
                          'Esta tela tem estilo próprio; o estilo global fica intacto',
                    )
                  : t.tr(
                      'studio_scope_surface_global',
                      fallback: 'Editando o estilo global de todas as telas',
                    ),
            ),
            value: scoped,
            onChanged: (value) => _setScope(ref, value),
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
        ],
        _styleDropdown(ref, surface),
        StudioColorField(
          label: 'Cor de fundo',
          value: surface.fillColor,
          onChanged: (hex) => _patch(ref, fillColor: hex),
        ),
        _slider(ref, 'Opacidade do fundo', surface.fillOpacity ?? 1,
            (v) => _patch(ref, fillOpacity: v, group: 'fillOpacity'),
            group: 'fillOpacity'),
        _slider(ref, 'Desfoque do fundo atrás', surface.blurSigma ?? 0,
            (v) => _patch(ref, blurSigma: v, group: 'blur'),
            max: 30, group: 'blur'),
        StudioColorField(
          label: 'Tonalidade',
          value: surface.tintColor,
          onChanged: (hex) => _patch(ref, tintColor: hex),
        ),
        _slider(ref, 'Intensidade da tonalidade', surface.tintOpacity ?? 0,
            (v) => _patch(ref, tintOpacity: v, group: 'tint'),
            group: 'tint'),
        StudioColorField(
          label: 'Cor da borda',
          value: surface.borderColor,
          onChanged: (hex) => _patch(ref, borderColor: hex),
        ),
        _slider(ref, 'Opacidade da borda', surface.borderOpacity ?? 0,
            (v) => _patch(ref, borderOpacity: v, group: 'borderOpacity'),
            group: 'borderOpacity'),
        _slider(ref, 'Espessura da borda', surface.borderWidth ?? 0,
            (v) => _patch(ref, borderWidth: v, group: 'borderWidth'),
            max: 8, group: 'borderWidth'),
        _slider(ref, 'Arredondamento', surface.radius ?? 0,
            (v) => _patch(ref, radius: v, group: 'radius'),
            max: 40, group: 'radius'),
      ],
    );
  }

  Widget _styleDropdown(WidgetRef ref, ThemeSurface surface) {
    return DropdownButtonFormField<SurfaceStyle>(
      initialValue: surface.style,
      decoration: const InputDecoration(labelText: 'Estilo da superfície'),
      items: [
        for (final style in SurfaceStyle.values)
          DropdownMenuItem(value: style, child: Text(_styleLabel(style))),
      ],
      onChanged: (style) => style == null ? null : _patch(ref, style: style),
    );
  }

  void _patch(
    WidgetRef ref, {
    SurfaceStyle? style,
    String? fillColor,
    double? fillOpacity,
    double? blurSigma,
    String? tintColor,
    double? tintOpacity,
    String? borderColor,
    double? borderOpacity,
    double? borderWidth,
    double? radius,
    String? group,
  }) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        // Re-read from the current spec: the scope may have been toggled
        // after build computed its own `scoped`.
        final scoped = screenId != null &&
            spec.screenOverrides[screenId]?[surfaceId]?['surface'] != null;
        final current = spec.surfaceFor(surfaceId, screenId: screenId) ??
            const ThemeSurface(style: SurfaceStyle.solid);
        final next = ThemeSurface(
          style: style ?? current.style,
          fillColor: fillColor ?? current.fillColor,
          fillOpacity: fillOpacity ?? current.fillOpacity,
          blurSigma: blurSigma ?? current.blurSigma,
          tintColor: tintColor ?? current.tintColor,
          tintOpacity: tintOpacity ?? current.tintOpacity,
          borderColor: borderColor ?? current.borderColor,
          borderOpacity: borderOpacity ?? current.borderOpacity,
          borderWidth: borderWidth ?? current.borderWidth,
          radius: radius ?? current.radius,
          shadowColor: current.shadowColor,
          shadowOpacity: current.shadowOpacity,
          shadowBlur: current.shadowBlur,
          gradient: current.gradient,
        );
        return spec.withSurfaceOverride(surfaceId, next,
            screenId: scoped ? screenId : null);
      },
      group: group == null ? null : 'surface:$surfaceId:$group',
    );
  }

  /// Enabling the scope copies the global surface into the override;
  /// disabling removes only this screen's override, never the global value.
  void _setScope(WidgetRef ref, bool scoped) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final base = spec.surfaceFor(surfaceId) ??
            const ThemeSurface(style: SurfaceStyle.solid);
        return spec.withSurfaceOverride(
          surfaceId,
          scoped ? base : null,
          screenId: screenId,
        );
      },
      group: 'surface-scope:${screenId ?? 'global'}:$surfaceId',
    );
  }
}

Widget _slider(
  WidgetRef ref,
  String label,
  double value,
  ValueChanged<double> onChanged, {
  double max = 1,
  String? group,
}) {
  return StudioSlider(
    label: label,
    value: value,
    max: max,
    group: group ?? label,
    onChanged: onChanged,
  );
}

String _styleLabel(SurfaceStyle style) {
  switch (style) {
    case SurfaceStyle.solid:
      return 'Sólida';
    case SurfaceStyle.transparent:
      return 'Transparente';
    case SurfaceStyle.translucent:
      return 'Translúcida';
    case SurfaceStyle.frosted:
      return 'Vidro fosco';
    case SurfaceStyle.gradient:
      return 'Gradiente';
    case SurfaceStyle.custom:
      return 'Personalizada';
  }
}

Color? studioColorFromHex(String? value) {
  if (value == null) return null;
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(value.trim());
  if (match == null) return null;
  return Color(0xFF000000 | int.parse(match.group(1)!, radix: 16));
}

/// A dependency-free color field with validated hex input and a basic swatch
/// picker. It is shared by surface, wallpaper and typography editors.
class StudioColorField extends StatefulWidget {
  const StudioColorField({
    super.key,
    required this.label,
    required this.value,
    required this.onChanged,
    this.enabled = true,
  });

  final String label;
  final String? value;
  final ValueChanged<String> onChanged;
  final bool enabled;

  @override
  State<StudioColorField> createState() => _StudioColorFieldState();
}

class _StudioColorFieldState extends State<StudioColorField> {
  late final TextEditingController _controller =
      TextEditingController(text: widget.value ?? '');

  @override
  void didUpdateWidget(covariant StudioColorField oldWidget) {
    super.didUpdateWidget(oldWidget);
    final next = widget.value ?? '';
    if (widget.value != oldWidget.value && _controller.text != next) {
      _controller.value = TextEditingValue(
        text: next,
        selection: TextSelection.collapsed(offset: next.length),
      );
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onTextChanged(String text) {
    final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(text.trim());
    if (match == null) return;
    widget.onChanged('#${match.group(1)!.toUpperCase()}');
  }

  Future<void> _pickColor() async {
    const palette = <String>[
      '#000000',
      '#FFFFFF',
      '#9E9E9E',
      '#607D8B',
      '#F44336',
      '#E91E63',
      '#9C27B0',
      '#673AB7',
      '#3F51B5',
      '#2196F3',
      '#03A9F4',
      '#00BCD4',
      '#009688',
      '#4CAF50',
      '#8BC34A',
      '#CDDC39',
      '#FFEB3B',
      '#FFC107',
      '#FF9800',
      '#FF5722',
      '#795548',
      '#1A1A2E',
      '#16213E',
      '#0F3460',
    ];
    final colors = <String>[
      if (widget.value != null &&
          studioColorFromHex(widget.value) != null &&
          !palette.contains(widget.value!.toUpperCase()))
        widget.value!.toUpperCase(),
      ...palette,
    ];
    final selected = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(widget.label),
        content: SizedBox(
          width: 280,
          child: Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final hex in colors)
                Tooltip(
                  message: hex,
                  child: InkWell(
                    key: ValueKey('studio-color-$hex'),
                    onTap: () => Navigator.of(dialogContext).pop(hex),
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: studioColorFromHex(hex),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: widget.value?.toUpperCase() == hex
                              ? Theme.of(dialogContext).colorScheme.primary
                              : Theme.of(dialogContext).colorScheme.outline,
                          width: widget.value?.toUpperCase() == hex ? 3 : 1,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (selected != null && mounted) widget.onChanged(selected);
  }

  @override
  Widget build(BuildContext context) {
    final color = studioColorFromHex(widget.value) ??
        studioColorFromHex(_controller.text) ??
        const Color(0xFF000000);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: TextField(
        controller: _controller,
        enabled: widget.enabled,
        decoration: InputDecoration(
          labelText: widget.label,
          hintText: '#RRGGBB',
          suffixIcon: IconButton(
            tooltip: 'Escolher cor',
            onPressed: widget.enabled ? _pickColor : null,
            icon: Container(
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                border: Border.all(
                  color: Theme.of(context).colorScheme.outline,
                ),
              ),
            ),
          ),
        ),
        onChanged: _onTextChanged,
      ),
    );
  }
}

/// Live slider whose complete drag is represented by one undo entry.
class StudioSlider extends ConsumerStatefulWidget {
  const StudioSlider({
    super.key,
    required this.label,
    required this.value,
    required this.max,
    required this.group,
    required this.onChanged,
    this.min = 0,
    this.enabled = true,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final String group;
  final ValueChanged<double> onChanged;
  final bool enabled;

  @override
  ConsumerState<StudioSlider> createState() => _StudioSliderState();
}

class _StudioSliderState extends ConsumerState<StudioSlider> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final busy = ref.watch(
      themeStudioDraftProvider.select((state) => state.busy),
    );
    final enabled = widget.enabled && !busy;
    final value = (_dragValue ?? widget.value).clamp(widget.min, widget.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 12)),
        Slider(
          value: value,
          min: widget.min,
          max: widget.max,
          onChangeStart: enabled
              ? (_) {
                  ref
                      .read(themeStudioDraftProvider.notifier)
                      .beginGroup(widget.group);
                  setState(() => _dragValue = widget.value);
                }
              : null,
          onChanged: enabled
              ? (next) {
                  setState(() => _dragValue = next);
                  // Commit on every movement: the preview is live, while the
                  // controller coalesces this gesture into one history item.
                  widget.onChanged(next);
                }
              : null,
          onChangeEnd: enabled
              ? (_) {
                  ref.read(themeStudioDraftProvider.notifier).endGroup();
                  setState(() => _dragValue = null);
                }
              : null,
        ),
      ],
    );
  }
}
