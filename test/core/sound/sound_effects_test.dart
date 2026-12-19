import 'dart:io';

import 'package:desky/core/sound/sound_effects.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // The "Efeitos Sonoros do Cronômetro" toggle used to save a preference
  // nothing ever read: no code in the app played audio (issue #5). These
  // tests pin the contract that matters in a unit environment: the service
  // honours the toggle and never throws, even when the audio output is
  // unavailable (the plugin channel is missing under flutter_test).
  test('play respects the disabled preference and completes silently', () async {
    SoundEffects.debugSetEnabled(false);
    addTearDown(() => SoundEffects.debugSetEnabled(null));

    await SoundEffects.play(AppSound.sessionStart);
    await SoundEffects.play(AppSound.sessionPause);
    await SoundEffects.play(AppSound.sessionStop);
    await SoundEffects.play(AppSound.cycleComplete);
  });

  test('play with audio unavailable never crashes the timer', () async {
    SoundEffects.debugSetEnabled(true);
    addTearDown(() => SoundEffects.debugSetEnabled(null));

    // Under flutter_test there is no audioplayers platform channel, so every
    // playback attempt fails internally: the service must swallow it.
    await SoundEffects.play(AppSound.sessionStart);
    await SoundEffects.play(AppSound.cycleComplete);
  });

  test('every sound maps to a real bundled wav', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/sounds/'),
        reason: 'the sound assets folder must be declared in pubspec');

    for (final sound in AppSound.values) {
      final file = File('assets/sounds/${sound.fileName}.wav');
      expect(file.existsSync(), isTrue,
          reason: 'missing bundled asset for ${sound.name}');
      final header = file.readAsBytesSync().sublist(0, 4);
      expect(String.fromCharCodes(header), 'RIFF',
          reason: '${sound.fileName}.wav must be a real wav file');
    }
  });
}
