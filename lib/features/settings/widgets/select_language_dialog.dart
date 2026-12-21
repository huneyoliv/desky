import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/localization/app_translation.dart';
import '../settings_notifier.dart';

class LanguageOption {
  final String code;
  final String nameKey;
  final String name;
  final String nativeName;
  final String flag;

  const LanguageOption({
    required this.code,
    required this.nameKey,
    required this.name,
    required this.nativeName,
    required this.flag,
  });
}

class SelectLanguageDialog extends ConsumerStatefulWidget {
  const SelectLanguageDialog({super.key});

  static const List<LanguageOption> supportedLanguages = [
    LanguageOption(code: 'pt', nameKey: 'lang_pt_name', name: 'Português', nativeName: 'Português (Brasil)', flag: '🇧🇷'),
    LanguageOption(code: 'en', nameKey: 'lang_en_name', name: 'English', nativeName: 'English (US)', flag: '🇺🇸'),
    LanguageOption(code: 'es', nameKey: 'lang_es_name', name: 'Espanhol', nativeName: 'Español', flag: '🇪🇸'),
    LanguageOption(code: 'ko', nameKey: 'lang_ko_name', name: 'Coreano', nativeName: '한국어', flag: '🇰🇷'),
    LanguageOption(code: 'ja', nameKey: 'lang_ja_name', name: 'Japonês', nativeName: '日本語', flag: '🇯🇵'),
    LanguageOption(code: 'zh_hans', nameKey: 'lang_zh_hans_name', name: 'Chinês Simplificado', nativeName: '简体中文', flag: '🇨🇳'),
    LanguageOption(code: 'zh_hant', nameKey: 'lang_zh_hant_name', name: 'Chinês Tradicional', nativeName: '繁體中文', flag: '🇹🇼'),
    // Turkish was the most requested interface language (Store review,
    // issue #5 follow-up): the tr.json locale ships complete translations.
    LanguageOption(code: 'tr', nameKey: 'lang_tr_name', name: 'Türkçe', nativeName: 'Türkçe', flag: '🇹🇷'),
  ];

  static Future<void> show(BuildContext context) {
    return showDialog(
      context: context,
      builder: (context) => const SelectLanguageDialog(),
    );
  }

  @override
  ConsumerState<SelectLanguageDialog> createState() =>
      _SelectLanguageDialogState();
}

class _SelectLanguageDialogState extends ConsumerState<SelectLanguageDialog> {
  /// Guards the async tap: a fast double-tap used to run the handler twice,
  /// and the second [Navigator.pop] closed the screen BEHIND the dialog,
  /// leaving the window black (issue report, 1.3.0 follow-up).
  bool _applyingLanguage = false;

  @override
  Widget build(BuildContext context) {
    final settingsState = ref.watch(settingsNotifierProvider);
    final t = ref.watch(appTranslationProvider);
    final currentLang = settingsState.selectedLanguage;

    return AlertDialog(
      backgroundColor: context.appCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.appBorder),
      ),
      title: Text(
        t.tr('select_language', fallback: 'Selecionar Idioma'),
        style: TextStyle(color: context.appTextPrimary, fontSize: 18, fontWeight: FontWeight.bold),
      ),
      content: SizedBox(
        width: 380,
        child: ListView.separated(
          shrinkWrap: true,
          itemCount: SelectLanguageDialog.supportedLanguages.length,
          separatorBuilder: (_, __) => Divider(color: context.appBorder, height: 1),
          itemBuilder: (context, index) {
            final lang = SelectLanguageDialog.supportedLanguages[index];
            final isSelected = lang.code == currentLang;

            return ListTile(
              leading: Text(lang.flag, style: const TextStyle(fontSize: 24)),
              title: Text(
                t.tr(lang.nameKey, fallback: lang.name),
                style: TextStyle(
                  color: isSelected ? context.appPrimary : context.appTextPrimary,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                ),
              ),
              subtitle: Text(
                lang.nativeName,
                style: TextStyle(color: context.appTextMuted, fontSize: 12),
              ),
              trailing: isSelected
                  ? Icon(Icons.check_circle, color: context.appPrimary, size: 20)
                  : null,
              onTap: () => _applyLanguage(context, lang),
            );
          },
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(t.tr('close', fallback: 'Fechar'), style: TextStyle(color: context.appTextMuted)),
        ),
      ],
    );
  }

  Future<void> _applyLanguage(BuildContext context, LanguageOption lang) async {
    if (_applyingLanguage) return;
    _applyingLanguage = true;
    final nav = Navigator.of(context);
    try {
      await ref.read(settingsNotifierProvider.notifier).selectLanguage(lang.code);
      await ref.read(appTranslationProvider.notifier).loadLanguage(lang.code);
    } catch (_) {
      // Let the user retry from the still-open dialog instead of popping
      // into a half-applied state.
      if (mounted) setState(() => _applyingLanguage = false);
      return;
    }
    if (!mounted) return;
    if (nav.canPop()) nav.pop();
  }
}
