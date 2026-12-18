import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme_spec.dart';
import '../../../core/localization/app_translation.dart';
import '../theme_studio_controller.dart';
import 'studio_surface_editor.dart';

/// Edits either the global wallpaper or its effective per-screen override.
/// Enabling a scope copies the global value; disabling it removes only that
/// override and never rewrites the global wallpaper.
class WallpaperEditor extends ConsumerWidget {
  const WallpaperEditor({super.key, required this.screenId});
  final String screenId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(themeStudioDraftProvider);
    final t = ref.watch(appTranslationProvider);
    final root = state.spec.wallpaper;
    final effective = root.forScreen(screenId);
    final scoped = root.perScreen.containsKey(screenId);
    return AbsorbPointer(
      absorbing: state.busy,
      child: ListView(
        shrinkWrap: true,
        children: [
          // Scope first: it decides what every control below actually edits.
          // Burying it at the end of the panel made it look like the sliders
          // always changed the global wallpaper.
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
                      'studio_scope_override',
                      fallback:
                          'Esta tela tem fundo próprio; o fundo global fica intacto',
                    )
                  : t.tr(
                      'studio_scope_global',
                      fallback: 'Editando o fundo global de todas as telas',
                    ),
            ),
            value: scoped,
            onChanged: (value) => _setScope(ref, value),
          ),
          const Divider(height: 1),
          const SizedBox(height: 8),
          _kindDropdown(ref, effective),
          if (effective.kind == 'color')
            StudioColorField(
              label: t.tr('studio_wallpaper_color', fallback: 'Cor do fundo'),
              value: effective.color,
              onChanged: (hex) => _commitWallpaper(ref, color: hex),
            ),
          if (effective.kind != 'color') ...[
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.image),
                  label: Text(
                    t.tr('studio_import_image', fallback: 'Importar imagem'),
                  ),
                  onPressed: () => _import(ref, kind: 'image'),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Row(children: [
              Expanded(
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.movie),
                  label: Text(
                    t.tr('studio_import_video', fallback: 'Importar vídeo'),
                  ),
                  onPressed: () => _import(ref, kind: 'video'),
                ),
              ),
            ]),
            const SizedBox(height: 4),
            Text(
              t.tr(
                'studio_video_note',
                fallback: 'Nota: vídeos rodam em loop e sem áudio no app real; '
                    'na prévia do Studio o vídeo aparece como espaço reservado.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          _fitDropdown(ref, effective),
          _slider(
              ref,
              t.tr('studio_scale', fallback: 'Escala'),
              effective.scale,
              4,
              (v) => _commitWallpaper(ref, scale: v, group: 'scale'),
              group: 'scale'),
          _slider(
              ref,
              t.tr('studio_offset_x', fallback: 'Posição horizontal'),
              effective.offsetX,
              1,
              (v) => _commitWallpaper(ref, offsetX: v, group: 'offsetX'),
              min: -1,
              group: 'offsetX'),
          _slider(
              ref,
              t.tr('studio_offset_y', fallback: 'Posição vertical'),
              effective.offsetY,
              1,
              (v) => _commitWallpaper(ref, offsetY: v, group: 'offsetY'),
              min: -1,
              group: 'offsetY'),
          _slider(
              ref,
              t.tr('studio_opacity', fallback: 'Opacidade'),
              effective.opacity,
              1,
              (v) => _commitWallpaper(ref, opacity: v, group: 'opacity'),
              group: 'opacity'),
          _slider(
              ref,
              t.tr('studio_brightness', fallback: 'Brilho'),
              effective.brightness,
              3,
              (v) => _commitWallpaper(ref, brightness: v, group: 'brightness'),
              group: 'brightness'),
          _slider(
              ref,
              t.tr('studio_contrast', fallback: 'Contraste'),
              effective.contrast,
              3,
              (v) => _commitWallpaper(ref, contrast: v, group: 'contrast'),
              group: 'contrast'),
          _slider(
              ref,
              t.tr('studio_saturation', fallback: 'Saturação'),
              effective.saturation,
              3,
              (v) => _commitWallpaper(ref, saturation: v, group: 'saturation'),
              group: 'saturation'),
          _slider(
              ref,
              t.tr('studio_wallpaper_blur', fallback: 'Desfoque do fundo'),
              effective.blur,
              30,
              (v) => _commitWallpaper(ref, blur: v, group: 'blur'),
              group: 'blur'),
          _slider(
              ref,
              t.tr('studio_dim', fallback: 'Escurecimento'),
              effective.dim,
              1,
              (v) => _commitWallpaper(ref, dim: v, group: 'dim'),
              group: 'dim'),
          StudioColorField(
            label:
                t.tr('studio_overlay_color', fallback: 'Sobreposição de cor'),
            value: effective.overlayColor,
            onChanged: (hex) => _commitWallpaper(ref, overlayColor: hex),
          ),
        ],
      ),
    );
  }

  void _commitWallpaper(
    WidgetRef ref, {
    String? kind,
    String? color,
    String? assetId,
    bool clearAssetId = false,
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
    String? group,
  }) {
    ref.read(themeStudioDraftProvider.notifier).mutate(
      (spec) {
        final root = spec.wallpaper;
        final current = root.forScreen(screenId);
        final merged = _copyWallpaper(
          current,
          kind: kind,
          color: color,
          assetId: assetId,
          clearAssetId: clearAssetId,
          fit: fit,
          scale: scale,
          offsetX: offsetX,
          offsetY: offsetY,
          opacity: opacity,
          brightness: brightness,
          contrast: contrast,
          saturation: saturation,
          blur: blur,
          dim: dim,
          overlayColor: overlayColor,
          perScreen: const <String, ThemeWallpaper>{},
        );
        return _withEffectiveWallpaper(spec, screenId, merged);
      },
      group: group == null ? null : 'wallpaper:$screenId:$group',
    );
  }

  void _setScope(WidgetRef ref, bool scoped) {
    ref.read(themeStudioDraftProvider.notifier).mutate((spec) {
      final root = spec.wallpaper;
      final exists = root.perScreen.containsKey(screenId);
      if (scoped == exists) return spec;
      final perScreen = Map<String, ThemeWallpaper>.of(root.perScreen);
      if (scoped) {
        perScreen[screenId] = _copyWallpaper(
          root,
          perScreen: const <String, ThemeWallpaper>{},
        );
      } else {
        perScreen.remove(screenId);
      }
      return _withGlobalWallpaper(
        spec,
        _copyWallpaper(root, perScreen: perScreen),
      );
    });
  }

  Future<void> _import(WidgetRef ref, {required String kind}) async {
    final controller = ref.read(themeStudioDraftProvider.notifier);
    await controller.runExclusive((_) async {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: kind == 'image'
            ? const ['png', 'jpg', 'jpeg', 'webp']
            : const ['mp4', 'webm'],
        withData: true,
      );
      if (picked == null || picked.files.isEmpty || !controller.mounted) return;
      final file = picked.files.single;
      final bytes = file.bytes;
      if (bytes == null || bytes.isEmpty) return;
      final folder = kind == 'image' ? 'images' : 'videos';
      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9_.-]'), '_');
      final assetId = 'assets/$folder/$safeName';
      controller.putResource(
        assetId,
        Uint8List.fromList(bytes),
        updateSpec: (spec) {
          final current = spec.wallpaper.forScreen(screenId);
          return _withEffectiveWallpaper(
            spec,
            screenId,
            _copyWallpaper(
              current,
              kind: kind,
              assetId: assetId,
              fit: WallpaperFit.cover,
              perScreen: const <String, ThemeWallpaper>{},
            ),
          );
        },
      );
    });
  }

  Widget _kindDropdown(WidgetRef ref, ThemeWallpaper wallpaper) {
    final t = ref.watch(appTranslationProvider);
    return DropdownButtonFormField<String>(
      initialValue: wallpaper.kind,
      decoration: InputDecoration(
        labelText: t.tr('studio_wallpaper_type', fallback: 'Tipo de fundo'),
      ),
      items: [
        DropdownMenuItem(
          value: 'color',
          child:
              Text(t.tr('studio_wallpaper_kind_color', fallback: 'Cor sólida')),
        ),
        DropdownMenuItem(
          value: 'image',
          child: Text(t.tr('studio_wallpaper_kind_image', fallback: 'Imagem')),
        ),
        DropdownMenuItem(
          value: 'video',
          child: Text(
            t.tr('studio_wallpaper_kind_video', fallback: 'Vídeo animado'),
          ),
        ),
      ],
      onChanged: (kind) {
        if (kind == null || kind == wallpaper.kind) return;
        _commitWallpaper(
          ref,
          kind: kind,
          color: kind == 'color' && wallpaper.color == null
              ? '#000000'
              : wallpaper.color,
          assetId: kind == 'color' || kind != wallpaper.kind
              ? null
              : wallpaper.assetId,
          clearAssetId: kind == 'color' || kind != wallpaper.kind,
        );
      },
    );
  }

  Widget _fitDropdown(WidgetRef ref, ThemeWallpaper wallpaper) {
    final t = ref.watch(appTranslationProvider);
    return DropdownButtonFormField<WallpaperFit>(
      initialValue: wallpaper.fit,
      decoration: InputDecoration(
        labelText: t.tr('studio_wallpaper_fit', fallback: 'Enquadramento'),
      ),
      items: [
        DropdownMenuItem(
          value: WallpaperFit.cover,
          child: Text(t.tr('studio_fit_cover', fallback: 'Preencher')),
        ),
        DropdownMenuItem(
          value: WallpaperFit.contain,
          child: Text(t.tr('studio_fit_contain', fallback: 'Conter')),
        ),
        DropdownMenuItem(
          value: WallpaperFit.fill,
          child: Text(t.tr('studio_fit_fill', fallback: 'Esticar')),
        ),
        DropdownMenuItem(
          value: WallpaperFit.none,
          child: Text(t.tr('studio_fit_none', fallback: 'Original')),
        ),
      ],
      onChanged: (fit) => fit == null ? null : _commitWallpaper(ref, fit: fit),
    );
  }
}

ThemeSpec _withEffectiveWallpaper(
  ThemeSpec spec,
  String screenId,
  ThemeWallpaper wallpaper,
) {
  final root = spec.wallpaper;
  if (!root.perScreen.containsKey(screenId)) {
    return _withGlobalWallpaper(
      spec,
      _copyWallpaper(wallpaper, perScreen: root.perScreen),
    );
  }
  final perScreen = Map<String, ThemeWallpaper>.of(root.perScreen);
  perScreen[screenId] = _copyWallpaper(
    wallpaper,
    perScreen: const <String, ThemeWallpaper>{},
  );
  return _withGlobalWallpaper(
    spec,
    _copyWallpaper(root, perScreen: perScreen),
  );
}

ThemeSpec _withGlobalWallpaper(ThemeSpec spec, ThemeWallpaper wallpaper) =>
    spec.copyWith(wallpaper: wallpaper);

ThemeWallpaper _copyWallpaper(
  ThemeWallpaper wallpaper, {
  String? kind,
  String? color,
  String? assetId,
  bool clearAssetId = false,
  WallpaperFit? fit,
  double? scale,
  double? offsetX,
  double? offsetY,
  double? opacity,
  double? brightness,
  double? contrast,
  double? saturation,
  double? blur,
  double? dim,
  String? overlayColor,
  List<String>? gradient,
  Map<String, ThemeWallpaper>? perScreen,
}) {
  return ThemeWallpaper(
    kind: kind ?? wallpaper.kind,
    color: color ?? wallpaper.color,
    assetId: clearAssetId ? null : (assetId ?? wallpaper.assetId),
    fit: fit ?? wallpaper.fit,
    scale: scale ?? wallpaper.scale,
    offsetX: offsetX ?? wallpaper.offsetX,
    offsetY: offsetY ?? wallpaper.offsetY,
    opacity: opacity ?? wallpaper.opacity,
    brightness: brightness ?? wallpaper.brightness,
    contrast: contrast ?? wallpaper.contrast,
    saturation: saturation ?? wallpaper.saturation,
    blur: blur ?? wallpaper.blur,
    dim: dim ?? wallpaper.dim,
    overlayColor: overlayColor ?? wallpaper.overlayColor,
    gradient: gradient ?? wallpaper.gradient,
    perScreen: perScreen ?? wallpaper.perScreen,
  );
}

Widget _slider(
  WidgetRef ref,
  String label,
  double value,
  double max,
  ValueChanged<double> onChanged, {
  double min = 0,
  String? group,
}) {
  return StudioSlider(
    label: label,
    value: value,
    min: min,
    max: max,
    group: 'wallpaper:$group',
    onChanged: onChanged,
  );
}
