/// Stable ids for every themeable screen and component in Desky.
///
/// These ids never change meaning: the Theme Studio selection system and
/// stored overrides reference them. New components append new ids; existing
/// ids are never reused or renamed.
class ThemeComponentIds {
  ThemeComponentIds._();

  // Screens (router paths mapped to stable ids).
  static const String screenLogin = 'screen.login';
  static const String screenTimer = 'screen.timer';
  static const String screenGroups = 'screen.groups';
  static const String screenTodo = 'screen.todo';
  static const String screenPlanner = 'screen.planner';
  static const String screenRanks = 'screen.ranks';
  static const String screenStore = 'screen.store';
  static const String screenFlashcards = 'screen.flashcards';
  static const String screenSmartbook = 'screen.smartbook';
  static const String screenProfile = 'screen.profile';
  static const String screenChallenges = 'screen.challenges';
  static const String screenNotifications = 'screen.notifications';

  // Shared shell components.
  static const String sidebarContainer = 'sidebar.container';
  static const String sidebarItem = 'sidebar.item';
  static const String sidebarIcon = 'sidebar.icon';
  static const String sidebarLabel = 'sidebar.label';
  static const String sidebarProfile = 'sidebar.profile';
  static const String topTabsContainer = 'topTabs.container';
  static const String topTabsItem = 'topTabs.item';
  static const String titleBarContainer = 'titleBar.container';
  static const String notificationsBadge = 'notifications.badge';
  static const String subjectChip = 'subjectChip.container';

  // Timer screen.
  static const String timerDigits = 'timer.digits';
  static const String timerSeparator = 'timer.separator';
  static const String timerStartButton = 'timer.startButton';
  static const String timerPauseButton = 'timer.pauseButton';
  static const String timerResetButton = 'timer.resetButton';
  static const String timerSubjectSelector = 'timer.subjectSelector';
  static const String timerHeader = 'timer.header';

  // Editor-only selection ids (never referenced by stored themes).
  static const String backgroundWallpaper = 'background.wallpaper';
  static const String paletteColors = 'palette.colors';
  static const String typographyRoles = 'typography.roles';
  static const String studioResources = 'studio.resources';

  // Generic component families.
  static const String buttonsPrimary = 'buttons.primary';
  static const String buttonsSecondary = 'buttons.secondary';
  static const String cardsContainer = 'cards.container';
  static const String dialogsContainer = 'dialogs.container';
  static const String fieldsInput = 'fields.input';
  static const String appBarTitle = 'appBar.title';
}
