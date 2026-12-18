import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Mechanical invariants for every translation file in assets/translations.
///
/// The 2026-12 i18n audit found 128 keys missing from every locale except
/// pt/en, three ghost keys used by the theme picker and a dead ru value.
/// These tests pin the invariants that prevent that class of drift:
/// every locale parses, no empty values (beyond the explicit allowlist),
/// pt and en stay in key parity, the non-pt locales share one key set, and
/// every locale provides the required floor keys listed below.
void main() {
  final translationDir = Directory('assets/translations');
  final files = translationDir
      .listSync()
      .whereType<File>()
      .where((file) => file.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  String localeName(File file) =>
      file.uri.pathSegments.last.replaceAll('.json', '');

  Map<String, dynamic> load(File file) =>
      jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;

  /// Values that are legitimately empty until a translator fills them.
  const allowListedEmpty = <String, Set<String>>{
    'ru': {'phonelock_to_label'},
  };

  /// Keys that must exist in every locale file. The stats/error family used
  /// to live only in the in-code fallback dictionary, which left every
  /// non-pt locale rendering English; the theme keys used to exist only as
  /// Portuguese literal fallbacks in the theme picker.
  const requiredKeys = <String>[
    'stats_maxima',
    'stats_comparisons',
    'stats_avg_subject',
    'stats_avg_day',
    'stats_best_subject',
    'stats_best_day',
    'stats_no_data',
    'stats_no_comparison',
    'stats_quarter',
    'stats_regularity',
    'stats_start_end',
    'stats_same',
    'stats_sessions_counted',
    'stats_cumulative_subject',
    'stats_days_with_data',
    'stats_new_period',
    'stats_avg_times',
    'others',
    'members_lower',
    'error_nickname',
    'error_password',
    'error_status',
    'refresh_sync',
    'pdf_open_failed',
    'view_other_region_groups',
    'done_count',
    'pending_sentence',
    'next_quarter',
    'previous_quarter',
    'change_region_no_password',
    'theme_custom_section',
    'theme_custom_import',
    'theme_custom_create',
  ];

  test('translation files exist and parse', () {
    expect(files, isNotEmpty);
    final locales = files.map(localeName).toSet();
    expect(locales, containsAll(<String>['pt', 'en']));
    for (final file in files) {
      final translations = load(file);
      expect(translations, isA<Map<String, dynamic>>(), reason: file.path);
    }
  });

  test('no locale ships an empty value outside the allowlist', () {
    for (final file in files) {
      final locale = localeName(file);
      final translations = load(file);
      final allowed = allowListedEmpty[locale] ?? const <String>{};
      final emptyKeys = translations.entries
          .where((entry) => entry.value is String && (entry.value as String).trim().isEmpty)
          .map((entry) => entry.key)
          .where((key) => !allowed.contains(key))
          .toList();
      expect(emptyKeys, isEmpty, reason: '${file.path} has empty values');
    }
  });

  test('pt and en stay in key parity', () {
    final pt = load(File('assets/translations/pt.json'));
    final en = load(File('assets/translations/en.json'));
    expect(pt.keys.toSet(), en.keys.toSet());
  });

  test('the shared locale key set stays uniform and en stays a superset', () {
    final shared = <String, Set<String>>{
      for (final file in files)
        if (localeName(file) != 'pt' && localeName(file) != 'en')
          localeName(file): load(file).keys.toSet(),
    };
    final reference = shared.values.first;
    final referenceName = shared.keys.first;
    for (final entry in shared.entries) {
      expect(
        entry.value,
        reference,
        reason: '${entry.key} drifted from $referenceName',
      );
    }
    // English is maintained directly and may be ahead of the shared set,
    // but it must never be missing keys the other locales already have.
    final en = load(File('assets/translations/en.json')).keys.toSet();
    final missing = reference.where((key) => !en.contains(key)).toList();
    expect(missing, isEmpty, reason: 'en.json is missing shared keys');
  });

  test('every locale provides the required floor keys', () {
    for (final file in files) {
      final translations = load(file);
      final missing =
          requiredKeys.where((key) => !translations.containsKey(key)).toList();
      expect(missing, isEmpty, reason: '${file.path} is missing keys');
    }
  });
}
