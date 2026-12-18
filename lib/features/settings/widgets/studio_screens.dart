import '../../../core/localization/app_translation.dart';
import '../../../core/theme/theme_component_ids.dart';

/// Screens the Studio can preview and scope per-screen overrides to.
///
/// Mirrors [themeScreenIdForRoute]: every id here is a screen id the app
/// resolves at runtime, so an override saved here really is read back by the
/// shell. Order is the order shown in the selector.
const List<String> studioScreenIds = <String>[
  ThemeComponentIds.screenTimer,
  ThemeComponentIds.screenGroups,
  ThemeComponentIds.screenTodo,
  ThemeComponentIds.screenPlanner,
  ThemeComponentIds.screenRanks,
  ThemeComponentIds.screenStore,
  ThemeComponentIds.screenFlashcards,
  ThemeComponentIds.screenSmartbook,
  ThemeComponentIds.screenChallenges,
  ThemeComponentIds.screenNotifications,
  ThemeComponentIds.screenProfile,
  ThemeComponentIds.screenLogin,
];

/// Translation key per previewable screen id.
const Map<String, String> _studioScreenKeys = <String, String>{
  ThemeComponentIds.screenTimer: 'studio_screen_timer',
  ThemeComponentIds.screenGroups: 'studio_screen_groups',
  ThemeComponentIds.screenTodo: 'studio_screen_todo',
  ThemeComponentIds.screenPlanner: 'studio_screen_planner',
  ThemeComponentIds.screenRanks: 'studio_screen_ranks',
  ThemeComponentIds.screenStore: 'studio_screen_store',
  ThemeComponentIds.screenFlashcards: 'studio_screen_flashcards',
  ThemeComponentIds.screenSmartbook: 'studio_screen_smartbook',
  ThemeComponentIds.screenChallenges: 'studio_screen_challenges',
  ThemeComponentIds.screenNotifications: 'studio_screen_notifications',
  ThemeComponentIds.screenProfile: 'studio_screen_profile',
  ThemeComponentIds.screenLogin: 'studio_screen_login',
};

/// Portuguese fallbacks, used until the key is loaded from the locale files.
const Map<String, String> _studioScreenLabels = <String, String>{
  ThemeComponentIds.screenTimer: 'Cronômetro',
  ThemeComponentIds.screenGroups: 'Grupos',
  ThemeComponentIds.screenTodo: 'Tarefas',
  ThemeComponentIds.screenPlanner: 'Planejador',
  ThemeComponentIds.screenRanks: 'Ranking',
  ThemeComponentIds.screenStore: 'Loja',
  ThemeComponentIds.screenFlashcards: 'Flashcards',
  ThemeComponentIds.screenSmartbook: 'Smartbook',
  ThemeComponentIds.screenChallenges: 'Desafios',
  ThemeComponentIds.screenNotifications: 'Notificações',
  ThemeComponentIds.screenProfile: 'Perfil',
  ThemeComponentIds.screenLogin: 'Login',
};

/// Human label for a screen id. Unknown ids fall back to the raw id so a
/// future screen never renders an empty selector entry. Without [t] the
/// Portuguese literal is returned (pure-function mode for tests).
String studioScreenLabel(String screenId, [AppTranslation? t]) {
  final label = _studioScreenLabels[screenId];
  if (label == null) return screenId;
  final key = _studioScreenKeys[screenId];
  if (t == null || key == null) return label;
  return t.tr(key, fallback: label);
}
