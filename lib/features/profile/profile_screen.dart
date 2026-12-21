import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/localization/app_translation.dart';
import '../../core/constants/app_constants.dart';
import '../../core/theme/theme_component_ids.dart';
import '../../core/theme/theme_spec.dart';
import '../../shared/widgets/studicon_avatar.dart';
import '../../shared/widgets/screen_surface_box.dart';
import '../auth/auth_notifier.dart';
import '../settings/settings_notifier.dart';
import '../settings/widgets/select_country_dialog.dart';
import '../settings/widgets/select_language_dialog.dart';
import '../timer/timer_notifier.dart';
import '../settings/widgets/privacy_policy_dialog.dart';
import '../settings/widgets/terms_of_service_dialog.dart';
import '../settings/widgets/faq_help_dialog.dart';
import '../settings/widgets/change_password_dialog.dart';
import '../settings/widgets/study_preferences_dialog.dart';
import '../settings/widgets/theme_selection_dialog.dart';
import '../settings/widgets/blocked_users_dialog.dart';
import '../settings/theme_notifier.dart';
import 'widgets/delete_account_dialog.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  String _getPlatformDisplay() {
    if (Platform.isWindows) {
      return 'Desky Desktop (Windows x64)';
    } else if (Platform.isMacOS) {
      return 'Desky Desktop (macOS)';
    } else if (Platform.isLinux) {
      return 'Desky Desktop (Linux x64)';
    }
    return 'Desky Desktop (${Platform.operatingSystem})';
  }

  IconData _getPlatformIcon() {
    if (Platform.isMacOS) {
      return Icons.desktop_mac;
    } else if (Platform.isWindows) {
      return Icons.desktop_windows;
    }
    return Icons.computer;
  }

  static const String _repositoryUrl =
      'https://github.com/${AppConstants.githubRepo}';

  Future<void> _openRepository() async {
    try {
      final uri = Uri.parse(_repositoryUrl);
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      }
    } catch (_) {
      // A missing system URL handler must not break the settings screen.
    }
  }

  String _formatHours(int ms) {
    final mins = ms ~/ 60000;
    final h = mins ~/ 60;
    final m = mins % 60;
    return '${h}h ${m}m';
  }

  void _showEditNicknameDialog(
      BuildContext context, WidgetRef ref, String currentName) {
    final t = ref.read(appTranslationProvider);
    final controller = TextEditingController(text: currentName);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.appCard,
        title: Text(t.tr('edit_nickname', fallback: 'Alterar Apelido'),
            style: TextStyle(color: context.appTextPrimary)),
        content: TextField(
          controller: controller,
          style: TextStyle(color: context.appTextPrimary),
          decoration: InputDecoration(
            hintText: t.tr('nickname', fallback: 'Digite seu novo apelido'),
            hintStyle: TextStyle(color: context.appTextMuted),
            filled: true,
            fillColor: context.appSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: context.appBorder),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.tr('cancel', fallback: 'Cancelar'),
                style: TextStyle(color: context.appTextMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final newName = controller.text.trim();
              if (newName.isNotEmpty) {
                final success = await ref
                    .read(authStateProvider.notifier)
                    .updateNickname(newName);
                if (context.mounted) {
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        success
                            ? t.tr('success',
                                fallback: 'Apelido alterado com sucesso!')
                            : t.tr('error_nickname',
                                fallback:
                                    'Could not change your nickname on the server'),
                      ),
                      backgroundColor:
                          success ? AppColors.success : AppColors.error,
                    ),
                  );
                }
              }
            },
            style:
                ElevatedButton.styleFrom(backgroundColor: context.appPrimary),
            child: Text(t.tr('save', fallback: 'Salvar'),
                style:
                    TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
          ),
        ],
      ),
    );
  }

  void _showEditStatusMsgDialog(
      BuildContext context, WidgetRef ref, String currentStatus) {
    final t = ref.read(appTranslationProvider);
    final controller = TextEditingController(text: currentStatus);
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: context.appCard,
        title: Text(
            t.tr('edit_status_msg', fallback: 'Alterar Mensagem de Status'),
            style: TextStyle(color: context.appTextPrimary)),
        content: TextField(
          controller: controller,
          style: TextStyle(color: context.appTextPrimary),
          decoration: InputDecoration(
            hintText: t.tr('status_msg_hint',
                fallback: 'Digite sua mensagem de status...'),
            hintStyle: TextStyle(color: context.appTextMuted),
            filled: true,
            fillColor: context.appSurface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: context.appBorder),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(t.tr('cancel', fallback: 'Cancelar'),
                style: TextStyle(color: context.appTextMuted)),
          ),
          ElevatedButton(
            onPressed: () async {
              final newStatus = controller.text.trim();
              final success = await ref
                  .read(authStateProvider.notifier)
                  .updateStatusMessage(newStatus);
              if (context.mounted) {
                Navigator.of(context).pop();
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? t.tr('success',
                              fallback: 'Mensagem de status alterada!')
                          : t.tr('error_status',
                              fallback:
                                  'Could not update your status on the server'),
                    ),
                    backgroundColor:
                        success ? AppColors.success : AppColors.error,
                  ),
                );
              }
            },
            style:
                ElevatedButton.styleFrom(backgroundColor: context.appPrimary),
            child: Text(t.tr('save', fallback: 'Salvar'),
                style:
                    TextStyle(color: Theme.of(context).colorScheme.onPrimary)),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final timerState = ref.watch(timerNotifierProvider);
    final t = ref.watch(appTranslationProvider);
    final user = authState.user;
    final activeTheme = ref.watch(themeNotifierProvider);
    final errorTextColor =
        ThemeData.estimateBrightnessForColor(context.appCard) == Brightness.dark
            ? AppColors.error
            : const Color(0xFFB3261E);

    return Scaffold(
      backgroundColor: activeTheme.background,
      appBar: AppBar(
        title: Text(
            '${t.tr('profile', fallback: 'Perfil')} & ${t.tr('settings', fallback: 'Configurações')}',
            style: AppTextStyles.titleLarge
                .copyWith(color: context.appTextPrimary)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          children: [
            // User Header Card — themed by the profile screen's `cards`
            // surface when the active theme defines one, falling back to the
            // palette's card color.
            ScreenSurfaceBox(
              screenId: ThemeComponentIds.screenProfile,
              surfaceId: ThemeSurfaceIds.cards,
              fallbackColor: activeTheme.card,
              fallbackBorderColor: activeTheme.border,
              borderRadius: 16,
              padding: const EdgeInsets.all(24),
              child: Row(
                children: [
                  StudiconAvatar(
                    studiconId: user?.studiconId ?? -1,
                    size: 80,
                  ),
                  const SizedBox(width: 24),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Text(
                              user?.name ?? 'Estudante YPT',
                              style: TextStyle(
                                color: context.appTextPrimary,
                                fontSize: 22,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.edit,
                                  size: 18, color: context.appPrimary),
                              tooltip: t.tr('edit', fallback: 'Editar Apelido'),
                              onPressed: () => _showEditNicknameDialog(
                                context,
                                ref,
                                user?.name ?? '',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                user?.statusMessage.isNotEmpty == true
                                    ? '"${user!.statusMessage}"'
                                    : t.tr('no_status_msg',
                                        fallback: 'Sem mensagem de status'),
                                style: TextStyle(
                                  color: context.appTextSecondary,
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(Icons.mode_comment_outlined,
                                  size: 16, color: context.appTextMuted),
                              tooltip: t.tr('edit',
                                  fallback: 'Editar Mensagem de Status'),
                              onPressed: () => _showEditStatusMsgDialog(
                                context,
                                ref,
                                user?.statusMessage ?? '',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user?.email ?? 'contato@tgclab.com',
                          style: TextStyle(
                            color: context.appTextMuted,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color:
                                    context.appPrimary.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                'ID: ${user?.id ?? 0}',
                                style: TextStyle(
                                  color: context.appTextPrimary,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ActionChip(
                              backgroundColor: context.appSurface,
                              side: BorderSide(color: context.appBorder),
                              avatar: const Icon(Icons.school,
                                  size: 14, color: AppColors.warning),
                              label: Text(
                                user?.categoryName.isNotEmpty == true
                                    ? user!.categoryName
                                    : t.tr('graduation', fallback: 'Graduação'),
                                style: TextStyle(
                                    color: context.appTextPrimary,
                                    fontSize: 12),
                              ),
                              onPressed: () async {
                                final settingsNotifier =
                                    ref.read(settingsNotifierProvider.notifier);
                                if (ref
                                    .read(settingsNotifierProvider)
                                    .countryCategories
                                    .isEmpty) {
                                  await settingsNotifier.loadCategories();
                                }
                                if (!context.mounted) return;
                                showDialog(
                                  context: context,
                                  builder: (context) => Consumer(
                                    builder: (context, ref, _) {
                                      final cats = ref
                                          .watch(settingsNotifierProvider)
                                          .countryCategories;
                                      return AlertDialog(
                                        backgroundColor: context.appCard,
                                        title: Text(
                                          t.tr('category',
                                              fallback:
                                                  'Selecionar Categoria / Objetivo'),
                                          style: TextStyle(
                                              color: context.appTextPrimary,
                                              fontSize: 18,
                                              fontWeight: FontWeight.bold),
                                        ),
                                        content: SizedBox(
                                          width: 420,
                                          height: 480,
                                          child: cats.isEmpty
                                              ? Center(
                                                  child: Text(
                                                    t.tr('loading_categories',
                                                        fallback:
                                                            'Carregando categorias da região...'),
                                                    style: TextStyle(
                                                        color: context
                                                            .appTextMuted),
                                                  ),
                                                )
                                              : ListView.builder(
                                                  itemCount: cats.length,
                                                  itemBuilder: (context, idx) {
                                                    final cat = cats[idx];
                                                    final isSelected =
                                                        user?.categoryId ==
                                                            cat.id;
                                                    final prevSection = idx > 0
                                                        ? cats[idx - 1].section
                                                        : '';
                                                    final showSectionHeader =
                                                        cat.section
                                                                .isNotEmpty &&
                                                            cat.section !=
                                                                prevSection;
                                                    return Column(
                                                      crossAxisAlignment:
                                                          CrossAxisAlignment
                                                              .start,
                                                      children: [
                                                        if (showSectionHeader)
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    top: 12,
                                                                    bottom: 4,
                                                                    left: 8),
                                                            child: Text(
                                                              cat.section,
                                                              style: TextStyle(
                                                                color: context
                                                                    .appPrimary,
                                                                fontSize: 12,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .bold,
                                                              ),
                                                            ),
                                                          ),
                                                        ListTile(
                                                          dense: true,
                                                          shape: RoundedRectangleBorder(
                                                              borderRadius:
                                                                  BorderRadius
                                                                      .circular(
                                                                          8)),
                                                          tileColor: isSelected
                                                              ? context
                                                                  .appPrimary
                                                                  .withValues(
                                                                      alpha:
                                                                          0.15)
                                                              : null,
                                                          title: Text(
                                                            cat.title,
                                                            style: TextStyle(
                                                              color: isSelected
                                                                  ? context
                                                                      .appPrimary
                                                                  : Colors
                                                                      .white,
                                                              fontSize: 14,
                                                              fontWeight: isSelected
                                                                  ? FontWeight
                                                                      .w600
                                                                  : FontWeight
                                                                      .normal,
                                                            ),
                                                          ),
                                                          trailing: isSelected
                                                              ? Icon(
                                                                  Icons.check,
                                                                  color: context
                                                                      .appPrimary,
                                                                  size: 18)
                                                              : null,
                                                          onTap: () async {
                                                            Navigator.of(
                                                                    context)
                                                                .pop();
                                                            final ok = await ref
                                                                .read(authStateProvider
                                                                    .notifier)
                                                                .updateCategory(
                                                                    cat.id,
                                                                    cat.title);
                                                            if (context
                                                                .mounted) {
                                                              ScaffoldMessenger
                                                                      .of(context)
                                                                  .showSnackBar(
                                                                SnackBar(
                                                                  content: Text(
                                                                    ok
                                                                        ? '${t.tr("category_changed_to", fallback: "Categoria alterada para")} ${cat.title}'
                                                                        : t.tr(
                                                                            'category_change_fail',
                                                                            fallback:
                                                                                'Falha ao atualizar categoria'),
                                                                  ),
                                                                  backgroundColor: ok
                                                                      ? AppColors
                                                                          .success
                                                                      : AppColors
                                                                          .error,
                                                                ),
                                                              );
                                                            }
                                                          },
                                                        ),
                                                      ],
                                                    );
                                                  },
                                                ),
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.of(context).pop(),
                                            child: Text(
                                                t.tr('cancel',
                                                    fallback: 'Cancelar'),
                                                style: TextStyle(
                                                    color:
                                                        context.appTextMuted)),
                                          ),
                                        ],
                                      );
                                    },
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // Quick Stats Row
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.appCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.appBorder),
                    ),
                    child: Column(
                      children: [
                        Icon(Icons.timer, color: activeTheme.primary, size: 28),
                        const SizedBox(height: 8),
                        Text(
                          _formatHours(timerState.todayTotalMs),
                          style: TextStyle(
                              color: context.appTextPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(
                            t.tr('today_total_study_time',
                                fallback: 'Estudados Hoje'),
                            style: TextStyle(
                                color: context.appTextMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.appCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.appBorder),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.book_rounded,
                            color: AppColors.success, size: 28),
                        const SizedBox(height: 8),
                        Text(
                          '${timerState.subjects.length}',
                          style: TextStyle(
                              color: context.appTextPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(t.tr('subjects', fallback: 'Matérias'),
                            style: TextStyle(
                                color: context.appTextMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: context.appCard,
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: context.appBorder),
                    ),
                    child: Column(
                      children: [
                        const Icon(Icons.groups_rounded,
                            color: AppColors.accent, size: 28),
                        const SizedBox(height: 8),
                        Text(
                          '${user?.userGroups.length ?? 0}',
                          style: TextStyle(
                              color: context.appTextPrimary,
                              fontSize: 20,
                              fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 4),
                        Text(t.tr('my_groups', fallback: 'Meus Grupos'),
                            style: TextStyle(
                                color: context.appTextMuted, fontSize: 12)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 32),

            // Settings Section
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                  '${t.tr('settings', fallback: 'Configurações')} & ${t.tr('device', fallback: 'Dispositivo')}',
                  style: AppTextStyles.titleMedium
                      .copyWith(color: context.appTextPrimary)),
            ),
            const SizedBox(height: 16),

            Builder(builder: (context) {
              final settingsState = ref.watch(settingsNotifierProvider);
              final country = settingsState.selectedCountry;
              final langCode = settingsState.selectedLanguage;
              final langLabel = switch (langCode) {
                'pt' => 'Português (Brasil)',
                'en' => 'English (US)',
                'es' => 'Español',
                'ko' => '한국어 (Korean)',
                'ja' => '日本語 (Japanese)',
                'zh_hans' => '简体中文',
                'zh_hant' => '繁體中文',
                'tr' => 'Türkçe',
                _ => langCode,
              };

              return Material(
                color: context.appCard,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                  side: BorderSide(color: context.appBorder),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: [
                    ListTile(
                      leading: Icon(Icons.public, color: context.appPrimary),
                      title: Text(t.tr('region', fallback: 'Região / País'),
                          style: TextStyle(color: context.appTextPrimary)),
                      subtitle: Text(
                        '${country.formattedName} (${country.code})',
                        style: TextStyle(color: context.appTextSecondary),
                      ),
                      trailing: Icon(Icons.chevron_right,
                          color: context.appTextMuted),
                      onTap: () => SelectCountryDialog.show(context),
                    ),
                    Divider(color: context.appBorder, height: 1),
                    ListTile(
                      leading: Icon(Icons.language, color: context.appPrimary),
                      title: Text(
                          t.tr('language', fallback: 'Idioma do Aplicativo'),
                          style: TextStyle(color: context.appTextPrimary)),
                      subtitle: Text(
                        langLabel,
                        style: TextStyle(color: context.appTextSecondary),
                      ),
                      trailing: Icon(Icons.chevron_right,
                          color: context.appTextMuted),
                      onTap: () => SelectLanguageDialog.show(context),
                    ),
                    Divider(color: context.appBorder, height: 1),
                    ListTile(
                      leading:
                          Icon(Icons.access_time, color: context.appPrimary),
                      title: Text(
                          t.tr('timezone', fallback: 'Fuso Horário da Região'),
                          style: TextStyle(color: context.appTextPrimary)),
                      subtitle: Text(
                        '${country.timezone} (${country.gmtDisplay})',
                        style: TextStyle(color: context.appTextSecondary),
                      ),
                    ),
                    Divider(color: context.appBorder, height: 1),
                    ListTile(
                      leading:
                          Icon(_getPlatformIcon(), color: context.appPrimary),
                      title: Text(t.tr('platform', fallback: 'Plataforma'),
                          style: TextStyle(color: context.appTextPrimary)),
                      subtitle: Text(_getPlatformDisplay(),
                          style: TextStyle(color: context.appTextSecondary)),
                    ),
                    Divider(color: context.appBorder, height: 1),
                    ListTile(
                      leading:
                          Icon(Icons.info_outline, color: context.appPrimary),
                      title: Text(
                          t.tr('version', fallback: 'Versão do Cliente API'),
                          style: TextStyle(color: context.appTextPrimary)),
                      subtitle: Text('v${AppConstants.appVersion} (API v8.1.0)',
                          style: TextStyle(color: context.appTextSecondary)),
                    ),
                  ],
                ),
              );
            }),
            const SizedBox(height: 32),

            // Study & Routine Preferences Section
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                t.tr('study_preferences',
                    fallback: 'Preferências de Estudo & Rotina'),
                style: AppTextStyles.titleMedium
                    .copyWith(color: context.appTextPrimary),
              ),
            ),
            const SizedBox(height: 16),

            Material(
              color: context.appCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: context.appBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading:
                        Icon(Icons.palette_outlined, color: context.appPrimary),
                    title: Text(
                        t.tr('theme_appearance', fallback: 'Aparência & Tema'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr(activeTheme.nameKey, fallback: activeTheme.id),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => ThemeSelectionDialog.show(context),
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading:
                        Icon(Icons.tune_rounded, color: context.appPrimary),
                    title: Text(
                        t.tr('study_preferences',
                            fallback: 'Ajustes de Estudo e Alertas'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('study_pref_subtitle',
                          fallback:
                              'Horário de reset do dia, exibição de descanso e notificações'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => StudyPreferencesDialog.show(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Account Security Section
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                t.tr('account_security', fallback: 'Segurança da Conta'),
                style: AppTextStyles.titleMedium
                    .copyWith(color: context.appTextPrimary),
              ),
            ),
            const SizedBox(height: 16),

            Material(
              color: context.appCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: context.appBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.lock_reset_rounded,
                        color: context.appPrimary),
                    title: Text(
                        t.tr('drawer_settings_reset_password_title',
                            fallback: 'Change password'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('change_password_subtitle',
                          fallback: 'Atualizar sua credencial de acesso'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => ChangePasswordDialog.show(context),
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading:
                        const Icon(Icons.block_rounded, color: AppColors.error),
                    title: Text(
                        t.tr('drawer_settings_block_user_title',
                            fallback: 'Blocked users'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('blocked_users_subtitle',
                          fallback: 'Gerenciar lista de usuários bloqueados'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => BlockedUsersDialog.show(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Legal & Support Section
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                '${t.tr('drawer_helps_title', fallback: 'Help')} & ${t.tr('legal', fallback: 'Legal')}',
                style: AppTextStyles.titleMedium
                    .copyWith(color: context.appTextPrimary),
              ),
            ),
            const SizedBox(height: 16),

            Material(
              color: context.appCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: context.appBorder),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  ListTile(
                    leading: Icon(Icons.privacy_tip_outlined,
                        color: context.appPrimary),
                    title: Text(
                        t.tr('drawer_settings_pallo_privacy_title',
                            fallback: 'Política de Privacidade'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('privacy_subtitle',
                          fallback:
                              'Como protegemos seus dados e logs de estudo'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => PrivacyPolicyDialog.show(context),
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading: Icon(Icons.description_outlined,
                        color: context.appPrimary),
                    title: Text(
                        t.tr('drawer_settings_pallo_terms_title',
                            fallback: 'Termos de Uso'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('terms_subtitle',
                          fallback:
                              'Condições de serviço e regras da comunidade'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => TermsOfServiceDialog.show(context),
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading: Icon(Icons.help_outline_rounded,
                        color: context.appPrimary),
                    title: Text(
                        '${t.tr('drawer_helps_title', fallback: 'Help')} & FAQ',
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      t.tr('faq_subtitle',
                          fallback:
                              'Dúvidas frequentes e canais de atendimento'),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: () => FaqHelpDialog.show(context),
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading: Icon(Icons.open_in_new_rounded,
                        color: context.appPrimary),
                    title: Text(
                        t.tr('view_on_github', fallback: 'Ver no GitHub'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      _repositoryUrl.replaceFirst('https://', ''),
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                    trailing:
                        Icon(Icons.chevron_right, color: context.appTextMuted),
                    onTap: _openRepository,
                  ),
                  Divider(color: context.appBorder, height: 1),
                  ListTile(
                    leading: Icon(Icons.info_outline_rounded,
                        color: context.appPrimary),
                    title: Text(
                        t.tr('drawer_settings_pallo_app_version',
                            fallback: 'App version'),
                        style: TextStyle(color: context.appTextPrimary)),
                    subtitle: Text(
                      'Desky ${AppConstants.appVersion} • Build ${AppConstants.buildNumber}',
                      style: TextStyle(
                          color: context.appTextSecondary, fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // About Desky & Legal Disclaimer
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.appSurface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: context.appBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.tr('legal_disclaimer',
                        fallback:
                            'O Desky é um cliente de terceiros independente e de código aberto, não sendo afiliado, endossado, patrocinado ou associado à Pallo Inc. ou ao Yeolpumta (YPT). Todas as marcas registradas pertencem aos seus respectivos proprietários.'),
                    style: TextStyle(
                      color: context.appTextMuted,
                      fontSize: 11,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // Danger Zone Section
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                t.tr('danger_zone', fallback: 'Zona de Perigo'),
                style: TextStyle(
                  color: errorTextColor,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 16),

            Material(
              color: context.appCard,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: AppColors.error.withValues(alpha: 0.3)),
              ),
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                leading:
                    const Icon(Icons.delete_forever, color: AppColors.error),
                title: Text(
                  t.tr('delete_account', fallback: 'Excluir Minha Conta'),
                  style: TextStyle(
                    color: errorTextColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  t.tr('delete_account_desc',
                      fallback:
                          'Apagar permanentemente seus dados, histórico e desvincular grupos'),
                  style:
                      TextStyle(color: context.appTextSecondary, fontSize: 12),
                ),
                trailing:
                    const Icon(Icons.chevron_right, color: AppColors.error),
                onTap: () => DeleteAccountDialog.show(context),
              ),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
