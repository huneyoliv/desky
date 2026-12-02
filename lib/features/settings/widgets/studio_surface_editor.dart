import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_spec.dart';
import '../theme_studio_controller.dart';

/// Panel that edits one [ThemeSurface]: style, fill, blur, tint, border,
/// radius and shadow. All changes go through the controller so undo/redo
/// and the live preview stay in sync.
class SurfaceEditor extends ConsumerWidget {
  const SurfaceEditor({super.key, required this.surfaceId});
  final String surfaceId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final surface = draft.surfaces[surfaceId] ??
        const ThemeSurface(style: SurfaceStyle.solid);
    return ListView(
      shrinkWrap: true,
      children: [
        _styleDropdown(ref, surface),
        _colorField(ref, 'Cor de fundo', surface.fillColor,
            (hex) => _patch(ref, surface, fillColor: hex)),
        _slider(ref, 'Opacidade do fundo', surface.fillOpacity ?? 1,
            (v) => _patch(ref, surface, fillOpacity: v),
            group: 'fillOpacity:$surfaceId'),
        _slider(ref, 'Desfoque do fundo atras', surface.blurSigma ?? 0,
            (v) => _patch(ref, surface, blurSigma: v),
            max: 30, group: 'blur:$surfaceId'),
        _colorField(ref, 'Tonalidade', surface.tintColor,
            (hex) => _patch(ref, surface, tintColor: hex)),
        _slider(ref, 'Intensidade da tonalidade', surface.tintOpacity ?? 0,
            (v) => _patch(ref, surface, tintOpacity: v),
            group: 'tint:$surfaceId'),
        _colorField(ref, 'Cor da borda', surface.borderColor,
            (hex) => _patch(ref, surface, borderColor: hex)),
        _slider(ref, 'Opacidade da borda', surface.borderOpacity ?? 0,
            (v) => _patch(ref, surface, borderOpacity: v),
            group: 'borderOpacity:$surfaceId'),
        _slider(ref, 'Espessura da borda', surface.borderWidth ?? 0,
            (v) => _patch(ref, surface, borderWidth: v),
            max: 8, group: 'borderWidth:$surfaceId'),
        _slider(ref, 'Arredondamento', surface.radius ?? 0,
            (v) => _patch(ref, surface, radius: v),
            max: 40, group: 'radius:$surfaceId'),
      ],
    );
  }

  Widget _styleDropdown(WidgetRef ref, ThemeSurface surface) {
    return DropdownButtonFormField<SurfaceStyle>(
      initialValue: surface.style,
      decoration: const InputDecoration(labelText: 'Estilo da superficie'),
      items: [
        for (final style in SurfaceStyle.values)
          DropdownMenuItem(value: style, child: Text(_styleLabel(style))),
      ],
      onChanged: (style) =>
          style == null ? null : _patch(ref, surface, style: style),
    );
  }

  void _patch(
    WidgetRef ref,
    ThemeSurface surface, {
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
  }) {
    final next = ThemeSurface(
      style: style ?? surface.style,
      fillColor: fillColor ?? surface.fillColor,
      fillOpacity: fillOpacity ?? surface.fillOpacity,
      blurSigma: blurSigma ?? surface.blurSigma,
      tintColor: tintColor ?? surface.tintColor,
      tintOpacity: tintOpacity ?? surface.tintOpacity,
      borderColor: borderColor ?? surface.borderColor,
      borderOpacity: borderOpacity ?? surface.borderOpacity,
      borderWidth: borderWidth ?? surface.borderWidth,
      radius: radius ?? surface.radius,
      shadowColor: surface.shadowColor,
      shadowOpacity: surface.shadowOpacity,
      shadowBlur: surface.shadowBlur,
      gradient: surface.gradient,
    );
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final surfaces = Map.of(spec.surfaces);
        surfaces[surfaceId] = next;
        return spec.copyWith(surfaces: surfaces);
      },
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
  return _SliderRow(
    label: label,
    value: value,
    max: max,
    group: group ?? label,
    onCommit: (rowRef, v) {
      onChanged(v);
    },
  );
}

String _styleLabel(SurfaceStyle style) {
  switch (style) {
    case SurfaceStyle.solid:
      return 'Solida';
    case SurfaceStyle.transparent:
      return 'Transparente';
    case SurfaceStyle.translucent:
      return 'Translucida';
    case SurfaceStyle.frosted:
      return 'Vidro fosco';
    case SurfaceStyle.gradient:
      return 'Gradiente';
    case SurfaceStyle.custom:
      return 'Personalizada';
  }
}

Widget _colorField(
  WidgetRef ref,
  String label,
  String? value,
  ValueChanged<String> onChanged,
) {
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

class _SliderRow extends StatefulWidget {
  const _SliderRow({
    required this.label,
    required this.value,
    required this.max,
    required this.group,
    required this.onCommit,
  });
  final String label;
  final double value;
  final double max;
  final String group;
  final void Function(WidgetRef ref, double value) onCommit;
  @override
  State<_SliderRow> createState() => _SliderRowState();
}

class _SliderRowState extends State<_SliderRow> {
  double? _dragValue;

  @override
  Widget build(BuildContext context) {
    final value = _dragValue ?? widget.value.clamp(0.0, widget.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(widget.label, style: const TextStyle(fontSize: 12)),
        Slider(
          value: value,
          max: widget.max,
          onChanged: (v) => setState(() => _dragValue = v),
          onChangeEnd: (v) {
            widget.onCommit(context as WidgetRef, v);
            setState(() => _dragValue = null);
          },
        ),
      ],
    );
  }
}
