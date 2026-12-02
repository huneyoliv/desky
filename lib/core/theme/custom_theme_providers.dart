import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'custom_theme.dart';
import 'theme_spec.dart';
import '../../features/settings/theme_notifier.dart';

final customThemeCatalogProvider =
    FutureProvider<List<CustomTheme>>((ref) async {
  final store = ref.watch(customThemeStoreProvider);
  return store.listThemes();
});

/// Loads the active theme as a Theme Studio spec (schema v2), migrating
/// legacy v1 themes transparently. Returns null for presets and when the
/// installed theme directory is missing.
final activeSpecProvider = FutureProvider<ThemeSpec?>((ref) async {
  // Awaits the same future as the legacy provider; no real timers here so
  // FakeAsync tests with never-completing themes stay timer-clean.
  final active = await ref.watch(activeCustomThemeProvider.future);
  if (active == null) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.loadSpec(active.id);
});

final activeCustomThemeProvider = FutureProvider<CustomTheme?>((ref) async {
  final id = ref.watch(themeNotifierProvider).id;
  if (!isCustomThemeUuid(id)) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.load(id);
});
