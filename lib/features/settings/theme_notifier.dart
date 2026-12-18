import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/custom_theme.dart';
import '../../core/theme/custom_theme_store.dart';
import '../../core/theme/theme_palette.dart';
import '../../core/theme/theme_signing_providers.dart';
import '../../data/repositories/settings_repository.dart';
import 'settings_notifier.dart';

final customThemeStoreProvider = Provider<CustomThemeStore>((ref) {
  return CustomThemeStore(
    signingService: ref.watch(themeSigningServiceProvider),
  );
});

final themeNotifierProvider =
    StateNotifierProvider<ThemeNotifier, DeskyThemePalette>((ref) {
  final repo = ref.watch(settingsRepositoryProvider);
  return ThemeNotifier(
    repo,
    customThemeStore: ref.watch(customThemeStoreProvider),
  );
});

class ThemeNotifier extends StateNotifier<DeskyThemePalette> {
  static const String systemThemeId = 'system';

  final SettingsRepository _repository;
  bool _userExplicitlySet = false;
  bool _systemMode = false;
  String _darkThemeId = 'amoled_lilac';
  String _lightThemeId = 'daylight_lilac';
  final Completer<void> _ready = Completer<void>();

  final CustomThemeStore _customThemeStore;

  ThemeNotifier(this._repository, {CustomThemeStore? customThemeStore})
      : _customThemeStore = customThemeStore ?? CustomThemeStore(),
        super(DeskyThemePalette.fromId(
          _repository.getInitialThemePresetId(),
        )) {
    final initialId = _repository.getInitialThemePresetId();
    _systemMode = initialId == null || initialId == systemThemeId;
    _init();
  }

  bool get isSystemMode => _systemMode;

  /// Completes when the async hydration from preferences/store settles.
  Future<void> get ready => _ready.future;

  String get darkThemeId => _darkThemeId;
  String get lightThemeId => _lightThemeId;

  Future<void> _init() async {
    try {
      final savedId = await _repository.getThemePresetId();
      final darkId = await _repository.getDarkThemePresetId();
      final lightId = await _repository.getLightThemePresetId();
      if (!mounted || _userExplicitlySet) return;
      if (savedId != null && isCustomThemeUuid(savedId)) {
        // Custom palettes resolve from the installed theme library. A missing
        // installation keeps the saved id and only falls back visually.
        final custom = await _customThemeStore.load(savedId);
        if (!mounted || _userExplicitlySet) return;
        if (custom != null) {
          _systemMode = false;
          state = custom.palette;
        }
        return;
      }
      _darkThemeId = DeskyThemePalette.fromId(darkId).id;
      _lightThemeId = DeskyThemePalette.fromId(lightId).id;
      _systemMode = savedId == null || savedId == systemThemeId;
      if (_systemMode) {
        updateSystemBrightness();
      } else {
        state = DeskyThemePalette.fromId(savedId);
      }
    } catch (_) {
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  /// Reapplies the persisted pair whenever the operating system brightness
  /// changes. Explicit palettes never react to this callback.
  void updateSystemBrightness() {
    if (!_systemMode || !mounted) return;
    final light =
        WidgetsBinding.instance.platformDispatcher.platformBrightness ==
            Brightness.light;
    state = DeskyThemePalette.fromId(light ? _lightThemeId : _darkThemeId);
  }

  Future<void> setTheme(DeskyThemePalette palette) async {
    final previousId = state.id;
    _userExplicitlySet = true;
    _systemMode = false;
    state = palette;
    if (palette.isLight) {
      _lightThemeId = palette.id;
    } else {
      _darkThemeId = palette.id;
    }
    // Leaving System can keep the same effective palette too. Repaint the
    // explicit selection even when the state object did not change.
    if (state.id == previousId) state = state.copy();
    try {
      await _repository.saveSystemThemePresetIds(
        darkId: _darkThemeId,
        lightId: _lightThemeId,
      );
      await _repository.saveThemePresetId(palette.id);
    } catch (_) {}
  }

  /// Applies an installed custom theme. Its UUID palette id is persisted as
  /// the theme preference so the selection survives restarts.
  Future<void> setCustomTheme(CustomTheme theme) async {
    await setTheme(theme.palette);
  }

  Future<void> setThemeById(String themeId) async {
    if (themeId == systemThemeId) {
      throw ArgumentError.value(
        themeId,
        'themeId',
        'System mode is not a selectable theme',
      );
    }
    await setTheme(DeskyThemePalette.fromId(themeId));
  }
}
