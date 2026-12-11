import 'package:desky/data/models/country_model.dart';
import 'package:desky/data/repositories/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Regression tests for the country-id bug behind the empty ranking screen.
///
/// The offline country list used to carry telephone calling codes (Portugal
/// 351, Japan 81, Korea 82, Canada 2, …) instead of YPT's own ids (104, 2, 1,
/// 37). Country-scoped requests answered HTTP 500 with those ids, so the
/// rankings, group discovery and category screens came back empty for every
/// affected country while Brazil/Spain happened to work.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('canonicalCountryIdByCode', () {
    test('matches the API ids for the offline fallback countries', () {
      // Every offline entry must agree with the canonical map.
      for (final country in SettingsRepository.defaultFallbackCountries) {
        final canonical =
            SettingsRepository.canonicalCountryIdByCode[country.code];
        expect(
          canonical,
          isNotNull,
          reason: '${country.code} is missing from the canonical map',
        );
        expect(
          country.id,
          canonical,
          reason: '${country.code} still carries a non-API id',
        );
      }
    });

    test('keeps the calling codes out of the fallback list', () {
      final byCode = <String, int>{
        for (final country in SettingsRepository.defaultFallbackCountries)
          country.code: country.id,
      };
      // These were the calling codes and each one broke its country.
      expect(byCode['PT'], 104);
      expect(byCode['JP'], 2);
      expect(byCode['KR'], 1);
      expect(byCode['CA'], 37);
      expect(byCode['ES'], 16);
      expect(byCode['GB'], 15);
      expect(byCode['US'], 12);
      expect(byCode['BR'], 23);
    });

    test('withCanonicalCountryId repairs by code and keeps other fields', () {
      const saved = CountryModel(
        id: 351,
        name: 'PORTUGAL',
        code: 'PT',
        timezone: 'Europe/Lisbon',
        continent: 'Europe',
        gmtOffset: 0,
        startTime: '5 AM',
      );
      final repaired = SettingsRepository.withCanonicalCountryId(saved);
      expect(repaired.id, 104);
      expect(repaired.code, 'PT');
      expect(repaired.name, 'PORTUGAL');
      expect(repaired.timezone, 'Europe/Lisbon');
      expect(repaired.gmtOffset, 0);
      expect(repaired.startTime, '5 AM');
    });

    test('withCanonicalCountryId leaves unknown codes untouched', () {
      const custom = CountryModel(
        id: 999,
        name: 'ATLANTIS',
        code: 'XX',
        timezone: 'UTC',
        continent: '',
      );
      expect(SettingsRepository.withCanonicalCountryId(custom).id, 999);
    });
  });

  group('getSavedCountry migration', () {
    test('a saved calling-code id is repaired and persisted', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsRepository.keyCountryId: 351,
        SettingsRepository.keyCountryCode: 'PT',
        SettingsRepository.keyCountryName: 'PORTUGAL',
        SettingsRepository.keyTimezone: 'Europe/Lisbon',
      });
      final prefs = await SharedPreferences.getInstance();
      final repository = SettingsRepository(prefs: prefs);

      final country = await repository.getSavedCountry();
      expect(country.id, 104);
      expect(country.code, 'PT');
      // The repair is written back, so the next read is already correct.
      expect(prefs.getInt(SettingsRepository.keyCountryId), 104);
    });

    test('a correct id is preserved', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        SettingsRepository.keyCountryId: 23,
        SettingsRepository.keyCountryCode: 'BR',
        SettingsRepository.keyCountryName: 'BRAZIL',
        SettingsRepository.keyTimezone: 'America/Sao_Paulo',
      });
      final prefs = await SharedPreferences.getInstance();
      final repository = SettingsRepository(prefs: prefs);

      final country = await repository.getSavedCountry();
      expect(country.id, 23);
      expect(prefs.getInt(SettingsRepository.keyCountryId), 23);
    });

    test('no saved country falls back to the default (Brazil)', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final repository = SettingsRepository(prefs: prefs);

      final country = await repository.getSavedCountry();
      expect(country.id, SettingsRepository.defaultCountry.id);
      expect(country.code, 'BR');
    });
  });
}
