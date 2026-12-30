import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:desky/core/localization/app_translation.dart';

/// Every `t.tr('<key>')` call in the ranks/statistics feature must resolve to
/// a real translation — not the caller's literal fallback — in English and
/// Turkish, the two locales from the Store review ("my statistics page still
/// shows Spanish or Portuguese").
///
/// The 2026-12 audit found 70 in-code dictionary entries carrying only the
/// Portuguese text (and 56 keys absent from the shared locale key set), so
/// non-pt users saw Portuguese leak through. This scan walks every
/// ranks/.../...dart call site and resolves each key through the full
/// runtime chain (locale JSON -> in-code dictionary) exactly as
/// [AppTranslation.load] does; the test fails when a key resolves to the
/// placeholder sentinel, i.e. the caller's literal would leak.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final ranksDir = Directory('lib/features/ranks');
  final callPattern = RegExp(
    r'''tr\(\s*'([a-z0-9_]+)'\s*(?:,\s*fallback:)?''',
    multiLine: true,
  );

  final callSites = <String, Set<String>>{}; // key -> files
  for (final file in ranksDir
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))) {
    final text = file.readAsStringSync();
    for (final match in callPattern.allMatches(text)) {
      callSites
          .putIfAbsent(match.group(1)!, () => {})
          .add(file.uri.pathSegments.last);
    }
  }
  // The interpolated key is asserted by stats_i18n_test.dart through the
  // three concrete stats_compare_* keys.
  callSites.remove('stats_compare_\${comparison.key}');
  // Follower of a previous t.tr argument (regex artifact), not a key.
  callSites.remove('ok');

  test('the audit found the expected stats call sites', () {
    expect(callSites.length, greaterThan(40));
  });

  for (final entry in callSites.entries) {
    test('stats key "${entry.key}" resolves (${entry.value.join(', ')})',
        () async {
      for (final locale in ['en', 'tr', 'pt']) {
        final t = await AppTranslation.load(locale);
        final resolved = t.tr(entry.key, fallback: '__missing__');
        expect(resolved, isNot('__missing__'),
            reason: '$locale does not resolve "${entry.key}"');
        expect(resolved.trim(), isNotEmpty,
            reason: '$locale resolves "${entry.key}" to an empty string');
      }
    });
  }
}
