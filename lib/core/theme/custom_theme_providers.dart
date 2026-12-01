import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'custom_theme.dart';
import '../../features/settings/theme_notifier.dart';

final customThemeCatalogProvider =
    FutureProvider<List<CustomTheme>>((ref) async {
  final store = ref.watch(customThemeStoreProvider);
  return store.listThemes();
});

final activeCustomThemeProvider = FutureProvider<CustomTheme?>((ref) async {
  final id = ref.watch(themeNotifierProvider).id;
  if (!isCustomThemeUuid(id)) return null;
  final store = ref.watch(customThemeStoreProvider);
  return store.load(id);
});
