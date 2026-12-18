import 'package:desky/core/theme/resolved_wallpaper.dart';
import 'package:desky/core/theme/theme_component_ids.dart';
import 'package:desky/features/settings/widgets/studio_screens.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every preview screen is one the shell resolves from a route', () {
    const routes = <String, String>{
      '/': ThemeComponentIds.screenTimer,
      '/groups': ThemeComponentIds.screenGroups,
      '/todo': ThemeComponentIds.screenTodo,
      '/planner': ThemeComponentIds.screenPlanner,
      '/ranks': ThemeComponentIds.screenRanks,
      '/store': ThemeComponentIds.screenStore,
      '/flashcards': ThemeComponentIds.screenFlashcards,
      '/smartbook': ThemeComponentIds.screenSmartbook,
      '/challenges': ThemeComponentIds.screenChallenges,
      '/notifications': ThemeComponentIds.screenNotifications,
      '/profile': ThemeComponentIds.screenProfile,
      '/login': ThemeComponentIds.screenLogin,
    };

    // Per-screen overrides are keyed by screen id. Offering a screen that the
    // shell maps to a different id would save an override that is never read.
    expect(routes.values.toSet(), studioScreenIds.toSet());
    routes.forEach((route, id) {
      expect(themeScreenIdForRoute(route), id, reason: route);
    });
  });

  test('every preview screen has a human label', () {
    for (final id in studioScreenIds) {
      expect(studioScreenLabel(id), isNotEmpty);
      expect(studioScreenLabel(id), isNot(id));
    }
    // Unknown ids degrade to the raw id rather than an empty entry.
    expect(studioScreenLabel('screen.unknown'), 'screen.unknown');
  });
}
