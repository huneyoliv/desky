import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'custom_theme.dart';
import 'custom_theme_store.dart';
import '../../features/settings/theme_notifier.dart';

final customThemeStoreProvider = Provider<CustomThemeStore>((ref) {
  return CustomThemeStore();
});

final customThemeCatalogProvider = FutureProvider<List<CustomTheme>>((ref) async {
  final store = ref.watch(customThemeStoreProvider);
  return store.listThemes();
});

final activeCustomThemeProvider = FutureProvider<CustomTheme?>((ref) async {
  final id = ref.watch(themeNotifierProvider).id;
  if (!isCustomThemeUuid(id)) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.load(id);
});