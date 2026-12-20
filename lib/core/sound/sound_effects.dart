import 'dart:io';

import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../data/repositories/settings_repository.dart';

/// The short timer sounds promised by the "Efeitos Sonoros do Cronômetro"
/// setting.
///
/// Before this service existed the setting only saved a preference: nothing
/// in the app ever played audio, which is why the sounds "did not play"
/// (issue #5).
enum AppSound {
  /// A session actually started (or a paused/break session resumed).
  sessionStart('session_start'),

  /// The running session was paused.
  sessionPause('session_pause'),

  /// The session was stopped and the timer reset.
  sessionStop('session_stop'),

  /// A Pomodoro phase finished (focus -> break, or break -> focus).
  cycleComplete('cycle_complete');

  const AppSound(this.fileName);

  /// The bundled wav file name (snake_case), without folder or extension.
  final String fileName;
}

/// Plays the sounds through a single shared player and honours the
/// [SettingsRepository.keySoundEffects] preference on every call.
class SoundEffects {
  SoundEffects._();

  static AudioPlayer? _playerInstance;

  /// Created lazily: constructing the player touches the platform binding,
  /// which must never happen outside the guarded call below.
  static AudioPlayer _getPlayer() => _playerInstance ??= AudioPlayer();

  /// Test seam: when non-null it replaces the preference read.
  static bool? _forcedEnabled;

  /// Forces the enabled state in tests. Pass null to go back to reading the
  /// user preference.
  static void debugSetEnabled(bool? value) => _forcedEnabled = value;

  static Future<bool> _isEnabled() async {
    final forced = _forcedEnabled;
    if (forced != null) return forced;
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(SettingsRepository.keySoundEffects) ?? true;
  }

  /// True when a WidgetsBinding exists. The player constructor subscribes to
  /// a platform EventChannel, which throws outside a binding (pure FakeAsync
  /// unit tests, background isolates) — and that error fires asynchronously,
  /// OUTSIDE any try/catch around the awaited call. So the player is only
  /// ever created when a binding is provably ready.
  static bool _bindingReady() {
    try {
      // The instance getter itself throws when the binding was never
      // initialized, so merely touching it inside the try is the check.
      WidgetsBinding.instance;
      return true;
    } catch (_) {
      return false;
    }
  }

  /// True inside automated tests (the flutter_test runner sets FLUTTER_TEST).
  ///
  /// The audioplayers constructor kicks off an asynchronous platform `init`
  /// that nothing awaits; under a test binding that future rejects and the
  /// error surfaces at the ZONE level, outside any try/catch around the
  /// awaited call — failing unrelated unit tests. Automated tests must be
  /// silent anyway, so playback is skipped entirely there.
  static bool _inTestEnvironment() =>
      Platform.environment.containsKey('FLUTTER_TEST');

  /// Fire-and-forget playback. Everything here is guarded: a missing or
  /// blocked audio output (no plugin channel, no output device) must never
  /// crash the timer, so every error is swallowed.
  static Future<void> play(AppSound sound) async {
    try {
      if (!_bindingReady()) return;
      if (_inTestEnvironment()) return;
      if (!await _isEnabled()) return;
      await _getPlayer().play(
            AssetSource('sounds/${sound.fileName}.wav'),
            mode: PlayerMode.lowLatency,
          );
    } catch (_) {
      // Swallowed on purpose: audio is a nicety, the timer is the product.
    }
  }
}
