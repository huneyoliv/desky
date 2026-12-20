import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/localization/app_translation.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/theme/custom_theme.dart';
import '../../../core/theme/custom_theme_providers.dart';
import '../../../core/theme/custom_theme_store.dart';
import '../../../core/theme/theme_palette.dart';
import '../../../core/theme/theme_signing.dart';
import '../../../core/theme/theme_signing_providers.dart';
import '../theme_notifier.dart';
import '../../../core/theme/dky_codec.dart';
import 'theme_studio_screen.dart';

class ThemeSelectionDialog extends ConsumerWidget {
  const ThemeSelectionDialog({super.key});

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (_) => const ThemeSelectionDialog(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(appTranslationProvider);
    final activeTheme = ref.watch(themeNotifierProvider);
    final themeNotifier = ref.read(themeNotifierProvider.notifier);
    final customCatalog = ref.watch(customThemeCatalogProvider);
    final customThemes = customCatalog.asData?.value ?? const <CustomTheme>[];
    // Custom themes (Theme Studio, import, editing) are offered right after
    // the built-in presets: one header row plus one tile per installed theme.
    final customHeaderIndex = DeskyThemePalette.presets.length;
    final itemCount = customHeaderIndex + 1 + customThemes.length;

    return Dialog(
      backgroundColor: activeTheme.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: activeTheme.border),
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
                Icon(Icons.palette_outlined,
                    color: activeTheme.primary, size: 24),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        t.tr('theme_appearance', fallback: 'Aparência & Tema'),
                        style: AppTextStyles.titleMedium.copyWith(
                          color: activeTheme.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        t.tr('theme_appearance_desc',
                            fallback:
                                'Personalize a paleta visual e cores do aplicativo'),
                        style: TextStyle(
                            color: activeTheme.textSecondary, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: Icon(Icons.close, color: activeTheme.textMuted),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            Divider(color: activeTheme.border, height: 24),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: itemCount,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) {
                  if (index >= customHeaderIndex) {
                    if (index == customHeaderIndex) {
                      return _buildCustomHeader(context, ref, activeTheme);
                    }
                    final custom = customThemes[index - customHeaderIndex - 1];
                    return _buildCustomTile(context, ref, activeTheme, custom);
                  }
                  final preset = DeskyThemePalette.presets[index];
                  final isSelected = preset.id == activeTheme.id;

                  return InkWell(
                    onTap: () {
                      themeNotifier.setTheme(preset);
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      // Tile chrome follows the ACTIVE palette so light
                      // presets do not look like light-mode buttons inside a
                      // dark app; the swatches preview the preset colors.
                      decoration: BoxDecoration(
                        color: activeTheme.surface,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isSelected
                              ? activeTheme.primary
                              : activeTheme.border,
                          width: isSelected ? 2 : 1,
                        ),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 20,
                            height: 20,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isSelected
                                    ? activeTheme.primary
                                    : activeTheme.textMuted,
                                width: 2,
                              ),
                              color: isSelected
                                  ? activeTheme.primary
                                  : Colors.transparent,
                            ),
                            child: isSelected
                                ? Icon(Icons.check,
                                    size: 14,
                                    color:
                                        Theme.of(context).colorScheme.onPrimary)
                                : null,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.tr(preset.nameKey, fallback: preset.id),
                                  style: TextStyle(
                                    color: activeTheme.textPrimary,
                                    fontSize: 14,
                                    fontWeight: isSelected
                                        ? FontWeight.bold
                                        : FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          // Color preview pills
                          Row(
                            children: [
                              _buildColorSwatch(
                                  context, preset.background, 'BG'),
                              const SizedBox(width: 4),
                              _buildColorSwatch(
                                  context, preset.surfaceLight, 'Surface'),
                              const SizedBox(width: 4),
                              _buildColorSwatch(
                                  context, preset.primary, 'Primary',
                                  isPrimary: true),
                              const SizedBox(width: 4),
                              _buildColorSwatch(
                                  context, preset.accent, 'Accent'),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton(
                onPressed: () => Navigator.of(context).pop(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: activeTheme.primary,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8)),
                ),
                child: Text(
                  t.tr('close_btn', fallback: 'Done'),
                  style: TextStyle(
                      color: Theme.of(context).colorScheme.onPrimary,
                      fontWeight: FontWeight.bold),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCustomHeader(
      BuildContext context, WidgetRef ref, DeskyThemePalette palette) {
    final t = ref.watch(appTranslationProvider);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: palette.border),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              t.tr('theme_custom_section', fallback: 'Temas customizados'),
              style: TextStyle(
                color: palette.textPrimary,
                fontSize: 14,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          TextButton.icon(
            onPressed: () => _importTheme(context, ref),
            icon: const Icon(Icons.file_open_outlined, size: 18),
            label: Text(t.tr('theme_custom_import', fallback: 'Importar')),
          ),
          IconButton(
            tooltip: t.tr('theme_signature_tooltip',
                fallback: 'Minha assinatura de temas'),
            onPressed: () => _showSigningIdentity(context, ref),
            icon: const Icon(Icons.key_outlined),
          ),
          ElevatedButton.icon(
            onPressed: () => _openEditor(context, ref),
            style: ElevatedButton.styleFrom(
              backgroundColor: palette.primary,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            ),
            icon: const Icon(Icons.add, size: 18),
            label: Text(t.tr('theme_custom_create', fallback: 'Criar')),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomTile(BuildContext context, WidgetRef ref,
      DeskyThemePalette active, CustomTheme theme) {
    final t = ref.watch(appTranslationProvider);
    final isSelected = active.id == theme.palette.id;
    return InkWell(
      onTap: () =>
          ref.read(themeNotifierProvider.notifier).setCustomTheme(theme),
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        // Chrome follows the ACTIVE palette, consistent with preset tiles.
        decoration: BoxDecoration(
          color: active.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? active.primary : active.border,
            width: isSelected ? 2 : 1,
          ),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    theme.name,
                    style: TextStyle(
                      color: active.textPrimary,
                      fontSize: 14,
                      fontWeight:
                          isSelected ? FontWeight.bold : FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    t.tr('theme_by_author',
                        args: [theme.author], fallback: 'por ${theme.author}'),
                    style: TextStyle(color: active.textSecondary, fontSize: 11),
                  ),
                ],
              ),
            ),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  tooltip: t.tr('theme_tile_edit_tooltip', fallback: 'Editar'),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  color: active.textSecondary,
                  onPressed: () => _openExistingEditor(context, ref, theme),
                ),
                IconButton(
                  tooltip:
                      t.tr('theme_tile_export_tooltip', fallback: 'Exportar'),
                  icon: const Icon(Icons.ios_share, size: 18),
                  color: active.textSecondary,
                  onPressed: () => _exportTheme(context, ref, theme),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _importTheme(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final t = ref.read(appTranslationProvider);
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['dky'],
      );
      final path = picked?.files.single.path;
      if (path == null || path.isEmpty) return;
      final store = ref.read(customThemeStoreProvider);
      CustomThemeImportResult result;
      try {
        result = await store.importDky(path);
      } on UntrustedThemeSignerException catch (pending) {
        if (!context.mounted) return;
        final trusted = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: Text(t.tr('theme_trust_title',
                fallback: 'Confiar no signatário?')),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.tr(
                      'theme_trust_body',
                      fallback: 'O pacote tem uma assinatura válida, mas esta '
                          'identidade ainda não é confiável. Confira o '
                          'fingerprint com quem compartilhou o tema. A '
                          'assinatura garante integridade e autoria da chave; '
                          'os arquivos também passarão pela validação de '
                          'segurança do Desky.',
                    ),
                  ),
                  const SizedBox(height: 16),
                  SelectableText(
                    formatThemeFingerprint(pending.signature.keyId),
                    style: const TextStyle(fontFamily: 'monospace'),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: Text(t.tr('cancel', fallback: 'Cancelar')),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                child: Text(t.tr('theme_trust_confirm',
                    fallback: 'Confiar e importar')),
              ),
            ],
          ),
        );
        if (trusted != true) return;
        await ref.read(themeSigningServiceProvider).trust(pending.signature);
        result = await store.importDky(path);
      }
      ref.invalidate(customThemeCatalogProvider);
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            result.deduplicated
                ? t.tr('theme_import_already',
                    fallback: 'Tema já estava instalado.')
                : t.tr(
                    'theme_import_verified',
                    args: [result.theme.name],
                    fallback:
                        'Tema "${result.theme.name}" importado com assinatura verificada.',
                  ),
          ),
        ),
      );
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              t.tr('theme_import_failed',
                  args: ['$error'], fallback: 'Falha ao importar tema: $error'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _showSigningIdentity(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final identity = await ref.read(themeSigningServiceProvider).getIdentity();
    final t = ref.read(appTranslationProvider);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(t.tr('theme_signature_tooltip',
            fallback: 'Minha assinatura de temas')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              t.tr(
                'theme_signature_body',
                fallback: 'Compartilhe este fingerprint público para que '
                    'outra instalação confira a origem dos seus pacotes. A '
                    'chave privada não sai deste dispositivo.',
              ),
            ),
            const SizedBox(height: 16),
            SelectableText(
              formatThemeFingerprint(identity.keyId),
              style: const TextStyle(fontFamily: 'monospace'),
            ),
          ],
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(t.tr('close', fallback: 'Fechar')),
          ),
        ],
      ),
    );
  }

  /// Warns that the Theme Studio is under development before opening it.
  /// Returns true when the user chose to proceed anyway.
  Future<bool> _confirmStudioBeta(
    BuildContext context,
    WidgetRef ref,
    AppTranslation t,
  ) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.science_outlined, size: 32),
        title: Text(
          t.tr('studio_beta_warning_title',
              fallback: 'Recurso em desenvolvimento'),
        ),
        content: Text(
          t.tr(
            'studio_beta_warning_body',
            fallback: 'O Theme Studio ainda está em desenvolvimento e pode '
                'não funcionar corretamente. Encontrou algum problema ou tem '
                'uma sugestão? Reporte em '
                'https://github.com/huneyoliv/desky/issues — bugs e '
                'sugestões são bem-vindos!',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(t.tr('cancel', fallback: 'Cancelar')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(t.tr('studio_beta_warning_open',
                fallback: 'Abrir mesmo assim')),
          ),
        ],
      ),
    );
    return result ?? false;
  }

  Future<void> _openEditor(BuildContext context, WidgetRef ref) async {
    if (!await _confirmStudioBeta(
        context, ref, ref.read(appTranslationProvider))) {
      return;
    }
    if (!context.mounted) return;
    final palette = ref.read(themeNotifierProvider);
    await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute<void>(
        builder: (_) => ThemeStudioScreen(
          initialSpec: DkyCodec.initialSpecFromPalette(palette),
        ),
      ),
    );
    ref.invalidate(customThemeCatalogProvider);
  }

  Future<void> _openExistingEditor(
    BuildContext context,
    WidgetRef ref,
    CustomTheme theme,
  ) async {
    if (!await _confirmStudioBeta(
        context, ref, ref.read(appTranslationProvider))) {
      return;
    }
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final store = ref.read(customThemeStoreProvider);
      final spec = await store.loadSpec(theme.id);
      if (spec == null) {
        throw StateError(ref
            .read(appTranslationProvider)
            .tr('theme_not_found', fallback: 'Tema instalado não encontrado.'));
      }
      final resources = await store.loadSpecResources(theme.id);
      if (!context.mounted) return;
      await Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(
          builder: (_) => ThemeStudioScreen(
            initialSpec: spec,
            initialResources: resources,
          ),
        ),
      );
      ref.invalidate(customThemeCatalogProvider);
    } catch (error) {
      if (context.mounted) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              ref
                  .read(appTranslationProvider)
                  .tr('theme_open_failed',
                      args: ['$error'],
                      fallback: 'Falha ao abrir o tema: $error'),
            ),
          ),
        );
      }
    }
  }

  Future<void> _exportTheme(
      BuildContext context, WidgetRef ref, CustomTheme theme) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final safeName = theme.name.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
      final path = await FilePicker.saveFile(
        fileName: '$safeName.dky',
      );
      if (path == null || path.isEmpty) return;
      await ref.read(customThemeStoreProvider).exportTheme(theme.id, path);
      final t = ref.read(appTranslationProvider);
      messenger.showSnackBar(
          SnackBar(
              content: Text(
                  t.tr('theme_export_ok', fallback: 'Tema exportado com sucesso.'))));
    } catch (error) {
      messenger.showSnackBar(
          SnackBar(
              content: Text(ref
                  .read(appTranslationProvider)
                  .tr('theme_export_failed',
                      args: ['$error'],
                      fallback: 'Falha ao exportar tema: $error'))));
    }
  }

  Widget _buildColorSwatch(BuildContext context, Color color, String tooltip,
      {bool isPrimary = false}) {
    return Container(
      width: isPrimary ? 24 : 18,
      height: isPrimary ? 24 : 18,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: Border.all(color: context.appBorder, width: 1),
        boxShadow: isPrimary
            ? [
                BoxShadow(
                  color: color.withValues(alpha: 0.4),
                  blurRadius: 6,
                  spreadRadius: 1,
                )
              ]
            : null,
      ),
    );
  }
}
