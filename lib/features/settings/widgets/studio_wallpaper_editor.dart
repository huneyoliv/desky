import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_spec.dart';
import '../theme_studio_controller.dart';
import 'theme_studio_preview.dart';

/// Edits the draft wallpaper: kind (color/image/video), import, fit,
/// effects (opacity, brightness, contrast, saturation, blur, dim) and
/// overlay. [screenId] optionally scopes every change to one screen.
class WallpaperEditor extends ConsumerWidget {
  const WallpaperEditor({super.key, required this.screenId});
  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final draft = ref.watch(themeStudioDraftProvider).draft;
    final wallpaper = draft.wallpaper;
    final perScreen = wallpaper.perScreen[screenId];
    final effective = perScreen ?? wallpaper;
    return ListView(
      shrinkWrap: true,
      children: [
        _kindDropdown(ref, draft, wallpaper),
        if (effective.kind == 'color')
          _hexField(ref, 'Cor do fundo', effective.color, (hex) {
            _commitWallpaper(ref, wallpaper, color: hex);
          }),
        if (effective.kind != 'color') ...[
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.image),
                label: const Text('Importar imagem'),
                onPressed: () => _import(
                  ref,
                  kind: 'image',
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                icon: const Icon(Icons.movie),
                label: const Text('Importar video'),
                onPressed: () => _import(
                  ref,
                  kind: 'video',
                ),
              ),
            ),
          ]),
          const SizedBox(height: 4),
          Text(
            'Nota: videos rodam em loop e sem audio no app real; na previa '
            'do Studio o video aparece como espaco reservado.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
        _fitDropdown(ref, wallpaper),
        _slider(ref, 'Escala', effective.scale, 4,
            (v) => _commitWallpaper(ref, wallpaper, scale: v),
            group: 'wp-scale'),
        _slider(ref, 'Posicao horizontal', effective.offsetX, 1,
            (v) => _commitWallpaper(ref, wallpaper, offsetX: v),
            group: 'wp-offsetX'),
        _slider(ref, 'Posicao vertical', effective.offsetY, 1,
            (v) => _commitWallpaper(ref, wallpaper, offsetY: v),
            group: 'wp-offsetY'),
        _slider(ref, 'Opacidade', effective.opacity, 1,
            (v) => _commitWallpaper(ref, wallpaper, opacity: v),
            group: 'wp-opacity'),
        _slider(ref, 'Brilho', effective.brightness, 3,
            (v) => _commitWallpaper(ref, wallpaper, brightness: v),
            group: 'wp-brightness'),
        _slider(ref, 'Contraste', effective.contrast, 3,
            (v) => _commitWallpaper(ref, wallpaper, contrast: v),
            group: 'wp-contrast'),
        _slider(ref, 'Saturacao', effective.saturation, 3,
            (v) => _commitWallpaper(ref, wallpaper, saturation: v),
            group: 'wp-saturation'),
        _slider(ref, 'Desfoque do fundo', effective.blur, 30,
            (v) => _commitWallpaper(ref, wallpaper, blur: v),
            group: 'wp-blur'),
        _slider(ref, 'Escurecimento', effective.dim, 1,
            (v) => _commitWallpaper(ref, wallpaper, dim: v),
            group: 'wp-dim'),
        _hexField(ref, 'Sobreposicao de cor', effective.overlayColor,
            (hex) => _commitWallpaper(ref, wallpaper, overlayColor: hex)),
        SwitchListTile(
          title: const Text('Aplicar apenas nesta tela'),
          subtitle: const Text('Sobrescreve o fundo global para esta tela'),
          value: perScreen != null,
          onChanged: (scoped) {
            _setScope(ref, wallpaper, scoped);
          },
        ),
      ],
    );
  }

  void _commitWallpaper(
    WidgetRef ref,
    ThemeWallpaper current, {
    String? kind,
    String? color,
    String? assetId,
    WallpaperFit? fit,
    double? opacity,
    double? brightness,
    double? contrast,
    double? saturation,
    double? blur,
    double? dim,
    String? overlayColor,
    double? scale,
    double? offsetX,
    double? offsetY,
  }) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final merged = ThemeWallpaper(
          kind: kind ?? current.kind,
          color: color ?? current.color,
          assetId: assetId ?? current.assetId,
          fit: fit ?? current.fit,
          scale: scale ?? current.scale,
          offsetX: offsetX ?? current.offsetX,
          offsetY: offsetY ?? current.offsetY,
          opacity: opacity ?? current.opacity,
          brightness: brightness ?? current.brightness,
          contrast: contrast ?? current.contrast,
          saturation: saturation ?? current.saturation,
          blur: blur ?? current.blur,
          dim: dim ?? current.dim,
          overlayColor: overlayColor ?? current.overlayColor,
          gradient: current.gradient,
          perScreen: current.perScreen,
        );
        return _withWallpaper(spec, merged);
      },
    );
  }

  void _setScope(WidgetRef ref, ThemeWallpaper current, bool scoped) {
    ref.read(themeStudioDraftProvider.notifier).mutate((spec) {
      if (scoped) {
        return _withWallpaper(
          spec,
          current,
          onlyScreen: screenId,
        );
      }
      return _withWallpaper(spec, current);
    });
  }

  Future<void> _import(WidgetRef ref, {required String kind}) async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions:
          kind == 'image' ? ['png', 'jpg', 'jpeg', 'webp'] : ['mp4', 'webm'],
      withData: true,
    );
    if (picked == null || picked.files.isEmpty) return;
    final file = picked.files.single;
    final bytes = file.bytes;
    if (bytes == null || bytes.isEmpty) return;
    final folder = kind == 'image' ? 'images' : 'videos';
    final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
    final assetId = 'assets/$folder/$safeName';
    ref.read(studioResourcesProvider.notifier).state = {
      ...ref.read(studioResourcesProvider),
      assetId: Uint8List.fromList(bytes),
    };
    ref.read(themeStudioDraftProvider.notifier).mutate(
          (spec) => _withWallpaper(
            spec,
            ThemeWallpaper(
              kind: kind,
              assetId: assetId,
              fit: WallpaperFit.cover,
              opacity: 1,
              brightness: 1,
              contrast: 1,
              saturation: 1,
            ),
          ),
        );
  }

  Widget _kindDropdown(WidgetRef ref, ThemeSpec draft, ThemeWallpaper w) {
    return DropdownButtonFormField<String>(
      initialValue: w.kind,
      decoration: const InputDecoration(labelText: 'Tipo de fundo'),
      items: const [
        DropdownMenuItem(value: 'color', child: Text('Cor solida')),
        DropdownMenuItem(value: 'image', child: Text('Imagem')),
        DropdownMenuItem(value: 'video', child: Text('Video animado')),
      ],
      onChanged: (kind) {
        if (kind == null) return;
        ref.read(themeStudioDraftProvider.notifier).mutate(
              (spec) => _withWallpaper(
                spec,
                ThemeWallpaper(
                  kind: kind,
                  color: kind == 'color'
                      ? (w.color ?? draft.palette['background'] ?? '#000000')
                      : null,
                  assetId: kind == 'color' ? null : w.assetId,
                  fit: w.fit,
                  opacity: w.opacity,
                  brightness: w.brightness,
                  contrast: w.contrast,
                  saturation: w.saturation,
                  blur: w.blur,
                  dim: w.dim,
                  overlayColor: w.overlayColor,
                  gradient: w.gradient,
                  perScreen: w.perScreen,
                ),
              ),
            );
      },
    );
  }

  Widget _fitDropdown(WidgetRef ref, ThemeWallpaper w) {
    return DropdownButtonFormField<WallpaperFit>(
      initialValue: w.fit,
      decoration: const InputDecoration(labelText: 'Enquadramento'),
      items: const [
        DropdownMenuItem(value: WallpaperFit.cover, child: Text('Preencher')),
        DropdownMenuItem(value: WallpaperFit.contain, child: Text('Conter')),
        DropdownMenuItem(value: WallpaperFit.fill, child: Text('Esticar')),
        DropdownMenuItem(value: WallpaperFit.none, child: Text('Original')),
      ],
      onChanged: (fit) =>
          fit == null ? null : _commitWallpaper(ref, w, fit: fit),
    );
  }
}

ThemeSpec _withWallpaper(
  ThemeSpec spec,
  ThemeWallpaper wallpaper, {
  String? onlyScreen,
}) {
  final ThemeWallpaper next;
  if (onlyScreen != null) {
    final perScreen = Map.of(spec.wallpaper.perScreen);
    perScreen[onlyScreen] = wallpaper;
    next = ThemeWallpaper(
      kind: spec.wallpaper.kind,
      color: spec.wallpaper.color,
      assetId: spec.wallpaper.assetId,
      fit: spec.wallpaper.fit,
      scale: spec.wallpaper.scale,
      offsetX: spec.wallpaper.offsetX,
      offsetY: spec.wallpaper.offsetY,
      opacity: spec.wallpaper.opacity,
      brightness: spec.wallpaper.brightness,
      contrast: spec.wallpaper.contrast,
      saturation: spec.wallpaper.saturation,
      blur: spec.wallpaper.blur,
      dim: spec.wallpaper.dim,
      overlayColor: spec.wallpaper.overlayColor,
      gradient: spec.wallpaper.gradient,
      perScreen: perScreen,
    );
  } else {
    next = wallpaper;
  }
  return ThemeSpec(
    id: spec.id,
    name: spec.name,
    author: spec.author,
    description: spec.description,
    version: spec.version,
    basePresetId: spec.basePresetId,
    palette: spec.palette,
    typography: spec.typography,
    wallpaper: next,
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
  final ValueChanged<double> onCommit;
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
            widget.onCommit(v);
            setState(() => _dragValue = null);
          },
        ),
      ],
    );
  }
}

Widget _slider(WidgetRef ref, String label, double value, double max,
    ValueChanged<double> onChanged,
    {String? group}) {
  return _SliderRow(
    label: label,
    value: value,
    max: max,
    group: group ?? label,
    onCommit: onChanged,
  );
}