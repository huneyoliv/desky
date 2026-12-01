import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/custom_theme.dart';
import '../../../core/theme/theme_palette.dart';
import '../theme_notifier.dart';

const _fontAssetPath = 'assets/font.ttf';
const _wallpaperBase = 'assets/wallpaper';

class _ColorField {
  const _ColorField(this.key, this.label);
  final String key;
  final String label;
}

const _editableColors = <_ColorField>[
  _ColorField('background', 'Fundo'),
  _ColorField('surface', 'Superfície'),
  _ColorField('card', 'Cartão'),
  _ColorField('border', 'Borda'),
  _ColorField('primary', 'Primária'),
  _ColorField('accent', 'Acento'),
  _ColorField('textPrimary', 'Texto principal'),
  _ColorField('textSecondary', 'Texto secundário'),
  _ColorField('textMuted', 'Texto esmaecido'),
];

String _normalizeHex(String raw, String key) {
  final value = raw.trim();
  final match = RegExp(r'^#?([0-9A-Fa-f]{6})$').firstMatch(value);
  if (value.isEmpty || match == null) {
    throw CustomThemeValidationException(
        'Cor inválida para $key: use o formato #RRGGBB.');
  }
  return '#${match.group(1)!.toUpperCase()}';
}

String _fontFamilyFromFileName(String? fileName) {
  if (fileName == null || fileName.isEmpty) return 'CustomFont';
  final base = fileName
      .split(Platform.isWindows ? '\\' : '/')
      .last
      .split('.')
      .first
      .replaceAll(RegExp(r'[^A-Za-z0-9 _-]'), '');
  if (base.isEmpty) return 'CustomFont';
  return base.length > 40 ? base.substring(0, 40) : base;
}

String _imageExtension(String fileName, List<int> bytes) {
  final ext = fileName.split('.').last.toLowerCase();
  const allowed = {'png', 'jpg', 'jpeg', 'webp'};
  var looksPng = bytes.length >= 8 &&
      bytes[0] == 0x89 &&
      bytes[1] == 0x50 &&
      bytes[2] == 0x4e &&
      bytes[3] == 0x47;
  var looksJpeg = bytes.length >= 3 && bytes[0] == 0xff && bytes[1] == 0xd8;
  var looksWebp = bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x45 &&
      bytes[10] == 0x42 &&
      bytes[11] == 0x50;
  final magicOk = looksPng || looksJpeg || looksWebp;
  if (!allowed.contains(ext) || !magicOk) {
    throw const CustomThemeValidationException(
        'Imagem inválida: use PNG, JPG ou WebP válidos.');
  }
  return ext == 'jpeg' ? 'jpg' : ext;
}

/// Pure builder so the editor state can be tested without widgets.
CustomTheme buildCustomThemeFromState({
  required String name,
  required String author,
  required DeskyThemePalette base,
  required Map<String, String> colors,
  required CustomThemeNavigation navigation,
  required String backgroundKind,
  required String backgroundPreset,
  String? fontFileName,
  List<int>? fontBytes,
  String? imageFileName,
  List<int>? imageBytes,
}) {
  final manifest = customPaletteToManifest(base)..remove('brightness');
  final resolved =
      manifest.map((key, value) => MapEntry(key, value! as String));
  for (final entry in colors.entries) {
    resolved[entry.key] = _normalizeHex(entry.value, entry.key);
  }
  final palette = customPaletteFromManifest(
    resolved,
    brightness: base.brightness,
    id: 'provisional',
    nameKey: name.trim(),
  );
  final assets = <CustomThemeAsset>[];
  CustomThemeFont fontFor() {
    if (fontBytes == null || fontBytes.isEmpty) {
      return const CustomThemeFont(family: 'default');
    }
    return CustomThemeFont(
      family: _fontFamilyFromFileName(fontFileName),
      asset: _fontAssetPath,
    );
  }

  final font = fontFor();
  final fonts = CustomThemeFonts(
    body: font,
    display: font,
    timer: font,
  );
  if (fontBytes != null && fontBytes.isNotEmpty) {
    assets.add(CustomThemeAsset(path: _fontAssetPath, bytes: fontBytes));
  }
  final CustomThemeBackground background;
  if (backgroundKind == 'image') {
    if (imageBytes == null ||
        imageBytes.isEmpty ||
        imageFileName == null ||
        imageFileName.isEmpty) {
      throw const CustomThemeValidationException(
          'Selecione uma imagem de fundo.');
    }
    final ext = _imageExtension(imageFileName, imageBytes);
    final path = '$_wallpaperBase.$ext';
    background = CustomThemeBackground.image(path);
    assets.add(CustomThemeAsset(path: path, bytes: imageBytes));
  } else {
    background = CustomThemeBackground.preset(backgroundPreset);
  }
  return CustomTheme.create(
    name: name,
    author: author,
    palette: palette,
    fonts: fonts,
    background: background,
    navigation: navigation,
    assets: assets,
  );
}

class CustomThemeEditorDialog extends ConsumerStatefulWidget {
  const CustomThemeEditorDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const CustomThemeEditorDialog(),
    );
  }

  @override
  ConsumerState<CustomThemeEditorDialog> createState() =>
      _CustomThemeEditorDialogState();
}

class _CustomThemeEditorDialogState
    extends ConsumerState<CustomThemeEditorDialog> {
  final _name = TextEditingController(text: 'Meu tema');
  final _author = TextEditingController();
  final Map<String, TextEditingController> _colors = {
    for (final field in _editableColors)
      field.key: TextEditingController(
          text: _hex(DeskyThemePalette.amoledLilac, field.key)),
  };
  DeskyThemePalette _base = DeskyThemePalette.amoledLilac;
  CustomThemeNavigation _navigation = CustomThemeNavigation.solid;
  String _backgroundKind = 'preset';
  String _backgroundPreset = 'theme';
  String? _fontFileName;
  List<int>? _fontBytes;
  String? _imageFileName;
  List<int>? _imageBytes;
  String? _error;
  bool _saving = false;

  static String _hex(DeskyThemePalette palette, String key) {
    final manifest = customPaletteToManifest(palette);
    return manifest[key]! as String;
  }

  @override
  void dispose() {
    _name.dispose();
    _author.dispose();
    for (final controller in _colors.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _applyBase(DeskyThemePalette palette) {
    setState(() {
      _base = palette;
      for (final field in _editableColors) {
        _colors[field.key]!.text = _hex(palette, field.key);
      }
    });
  }

  Future<void> _pickFont() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['ttf', 'otf'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null) return;
    setState(() {
      _fontFileName = file.name;
      _fontBytes = file.bytes;
    });
  }

  Future<void> _pickImage() async {
    final picked = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['png', 'jpg', 'jpeg', 'webp'],
      withData: true,
    );
    final file = picked?.files.single;
    if (file == null) return;
    setState(() {
      _imageFileName = file.name;
      _imageBytes = file.bytes;
    });
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final theme = buildCustomThemeFromState(
        name: _name.text,
        author: _author.text,
        base: _base,
        colors: {
          for (final field in _editableColors)
            field.key: _colors[field.key]!.text,
        },
        navigation: _navigation,
        backgroundKind: _backgroundKind,
        backgroundPreset: _backgroundPreset,
        fontFileName: _fontFileName,
        fontBytes: _fontBytes,
        imageFileName: _imageFileName,
        imageBytes: _imageBytes,
      );
      final result =
          await ref.read(customThemeStoreProvider).installTheme(theme);
      await ref
          .read(themeNotifierProvider.notifier)
          .setCustomTheme(result.theme);
      if (!mounted) return;
      Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = error.toString());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = _base;
    return Dialog(
      backgroundColor: palette.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: palette.border),
      ),
      child: Container(
        width: 560,
        constraints: const BoxConstraints(maxHeight: 640),
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.design_services, color: palette.primary, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'Criar tema customizado',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const Divider(height: 24),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: _name,
                      decoration:
                          const InputDecoration(labelText: 'Nome do tema'),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _author,
                      decoration: const InputDecoration(labelText: 'Autor'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<DeskyThemePalette>(
                      initialValue: _base,
                      decoration:
                          const InputDecoration(labelText: 'Preset base'),
                      items: [
                        for (final preset in DeskyThemePalette.presets)
                          DropdownMenuItem(
                            value: preset,
                            child: Text(preset.id),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) _applyBase(value);
                      },
                    ),
                    const SizedBox(height: 12),
                    for (final field in _editableColors) ...[
                      TextField(
                        controller: _colors[field.key],
                        decoration: InputDecoration(
                          labelText: '${field.label} (#RRGGBB)',
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: _backgroundKind,
                            decoration:
                                const InputDecoration(labelText: 'Fundo'),
                            items: const [
                              DropdownMenuItem(
                                  value: 'preset', child: Text('Preset')),
                              DropdownMenuItem(
                                  value: 'image', child: Text('Imagem')),
                            ],
                            onChanged: (value) => setState(
                                () => _backgroundKind = value ?? 'preset'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        if (_backgroundKind == 'preset')
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              initialValue: _backgroundPreset,
                              decoration: const InputDecoration(
                                  labelText: 'Preset do fundo'),
                              items: const [
                                DropdownMenuItem(
                                    value: 'theme', child: Text('Tema')),
                                DropdownMenuItem(
                                    value: 'aurora', child: Text('Aurora')),
                                DropdownMenuItem(
                                    value: 'sunset', child: Text('Pôr do sol')),
                              ],
                              onChanged: (value) => setState(
                                  () => _backgroundPreset = value ?? 'theme'),
                            ),
                          ),
                        if (_backgroundKind == 'image')
                          Expanded(
                            child: TextButton.icon(
                              onPressed: _pickImage,
                              icon: const Icon(Icons.image_outlined),
                              label: Text(_imageFileName ?? 'Escolher imagem'),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<CustomThemeNavigation>(
                      initialValue: _navigation,
                      decoration:
                          const InputDecoration(labelText: 'Barras laterais'),
                      items: const [
                        DropdownMenuItem(
                            value: CustomThemeNavigation.solid,
                            child: Text('Sólida')),
                        DropdownMenuItem(
                            value: CustomThemeNavigation.transparent,
                            child: Text('Transparente')),
                      ],
                      onChanged: (value) =>
                          setState(() => _navigation = value ?? _navigation),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: _pickFont,
                      icon: const Icon(Icons.text_fields),
                      label: Text(_fontFileName ?? 'Fonte opcional (TTF/OTF)'),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: const TextStyle(color: Colors.red, fontSize: 12),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: _saving ? null : _save,
                child: Text(_saving ? 'Salvando...' : 'Salvar e aplicar'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
