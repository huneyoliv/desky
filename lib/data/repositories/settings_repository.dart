import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import '../../core/api/api_client.dart';
import '../../core/constants/api_constants.dart';
import '../../core/constants/app_constants.dart';
import '../../features/updates/update_channel.dart';
import '../../core/theme/timer_appearance.dart';
import '../models/category_model.dart';
import '../models/country_model.dart';

class SettingsRepository {
  final ApiClient _apiClient;
  final SharedPreferences? _prefs;

  SettingsRepository({
    ApiClient? apiClient,
    SharedPreferences? prefs,
  })  : _apiClient = apiClient ?? ApiClient(),
        _prefs = prefs;

  static const String keyCountryId = 'selected_country_id';
  static const String keyCountryCode = 'selected_country_code';
  static const String keyCountryName = 'selected_country_name';
  static const String keyTimezone = 'selected_timezone';
  static const String keyGmtOffset = 'selected_gmt_offset';
  static const String keyStartTime = 'selected_start_time';
  static const String keyLanguage = 'selected_language';
  static const String keyDayResetHour = 'day_reset_hour';
  static const String keyShowRestTime = 'show_rest_time';
  static const String keyWakeNotifications = 'wake_notifications';
  static const String keySoundEffects = 'sound_effects';
  static const String keyBlockedUsers = 'blocked_users_list';
  static const String keyDiscordRpc = 'discord_rpc_enabled';
  static const String keyObsOverlayMode = 'obs_overlay_mode';
  static const String keyClassicYptLook = 'classic_ypt_look';
  static const String keyClassicTopTabs = 'classic_top_tabs';
  static const String keyClassicUiScale = 'classic_ui_scale';
  static const String keyThemePreset = 'selected_theme_preset';
  static const String keyDarkThemePreset = 'selected_dark_theme_preset';
  static const String keyLightThemePreset = 'selected_light_theme_preset';
  static const String keyBetaChannel = 'beta_update_channel';
  static const String keyTimerBackground = 'timer_background_style';
  static const String keyTimerBackgroundImagePath =
      'timer_background_image_path';
  static const String keyTimerBackgroundVideoPath =
      'timer_background_video_path';
  static const String keyTimerFont = 'timer_font_family';

  static const CountryModel defaultCountry = CountryModel(
    id: 23,
    name: 'BRAZIL',
    code: 'BR',
    timezone: 'America/Sao_Paulo',
    continent: 'South America',
    gmtOffset: -3,
    startTime: '5 AM',
  );

  /// YPT's own country id for each ISO code, taken from the live
  /// `/category/countries` payload.
  ///
  /// These are **not** telephone calling codes. The offline list below used to
  /// carry calling codes (Portugal 351, Japan 81, Korea 82, Spain 34, …), which
  /// the ranking, group-discovery and category endpoints reject with HTTP 500.
  /// A saved country with such an id left every country-scoped screen empty, so
  /// [getSavedCountry] repairs it by code.
  static const Map<String, int> canonicalCountryIdByCode = <String, int>{
    'AE': 57,
    'AF': 124,
    'AFR1': 137,
    'AFR2': 138,
    'AR': 52,
    'ARAB': 154,
    'AT': 101,
    'AU': 11,
    'AZ': 76,
    'BD': 47,
    'BE': 70,
    'BG': 117,
    'BN': 118,
    'BR': 23,
    'BY': 54,
    'CA': 37,
    'CAMR': 140,
    'CARB': 142,
    'CASI': 148,
    'CD': 123,
    'CH': 66,
    'CL': 62,
    'CN': 7,
    'CO': 60,
    'CZ': 112,
    'DE': 17,
    'DK': 73,
    'DZ': 63,
    'EAFR': 139,
    'ECRB': 143,
    'EG': 55,
    'ES': 16,
    'ET': 77,
    'EUR1': 144,
    'EUR2': 145,
    'EUR4': 146,
    'FI': 41,
    'FR': 14,
    'GB': 15,
    'GR': 103,
    'HK': 3,
    'ID': 34,
    'IE': 72,
    'IL': 115,
    'IN': 8,
    'IOIS': 149,
    'IQ': 59,
    'IR': 21,
    'IT': 18,
    'JM': 128,
    'JO': 108,
    'JP': 2,
    'KG': 109,
    'KH': 125,
    'KR': 1,
    'KZ': 53,
    'LA': 120,
    'LAM4': 153,
    'LAM5': 141,
    'LB': 121,
    'LK': 111,
    'LV': 114,
    'LY': 75,
    'MA': 61,
    'MELA': 151,
    'MM': 64,
    'MN': 107,
    'MX': 49,
    'MY': 20,
    'NG': 122,
    'NL': 45,
    'NO': 40,
    'NP': 65,
    'NZ': 19,
    'OM': 119,
    'PACI': 150,
    'PE': 50,
    'PG': 126,
    'PH': 44,
    'PK': 46,
    'PL': 67,
    'POLY': 152,
    'PT': 104,
    'PY': 51,
    'QA': 106,
    'RO': 102,
    'RS': 110,
    'RU': 6,
    'SA': 58,
    'SE': 68,
    'SG': 4,
    'SSEU': 147,
    'SY': 116,
    'TH': 27,
    'TL': 129,
    'TN': 113,
    'TR': 22,
    'TW': 10,
    'UA': 69,
    'US': 12,
    'UY': 127,
    'UZ': 105,
    'VN': 5,
    'WAFR': 130,
    'ZA': 56,
  };

  /// The country with the API's id for its code; unchanged when the code is not
  /// in [canonicalCountryIdByCode] (a custom country keeps whatever it had).
  static CountryModel withCanonicalCountryId(CountryModel country) {
    final canonical = canonicalCountryIdByCode[country.code.toUpperCase()];
    if (canonical == null || canonical == country.id) return country;
    return CountryModel(
      id: canonical,
      name: country.name,
      code: country.code,
      timezone: country.timezone,
      continent: country.continent,
      gmtOffset: country.gmtOffset,
      startGmt: country.startGmt,
      endGmt: country.endGmt,
      startTime: country.startTime,
      multiCountries: country.multiCountries,
    );
  }

  static const List<CountryModel> defaultFallbackCountries = [
    CountryModel(
        id: 23,
        name: 'BRAZIL',
        code: 'BR',
        timezone: 'America/Sao_Paulo',
        continent: 'South America'),
    CountryModel(
        id: 12,
        name: 'UNITED STATES',
        code: 'US',
        timezone: 'America/New_York',
        continent: 'North America'),
    CountryModel(
        id: 1,
        name: 'SOUTH KOREA',
        code: 'KR',
        timezone: 'Asia/Seoul',
        continent: 'Asia'),
    CountryModel(
        id: 2,
        name: 'JAPAN',
        code: 'JP',
        timezone: 'Asia/Tokyo',
        continent: 'Asia'),
    CountryModel(
        id: 7,
        name: 'CHINA',
        code: 'CN',
        timezone: 'Asia/Shanghai',
        continent: 'Asia'),
    CountryModel(
        id: 15,
        name: 'UNITED KINGDOM',
        code: 'GB',
        timezone: 'Europe/London',
        continent: 'Europe'),
    CountryModel(
        id: 104,
        name: 'PORTUGAL',
        code: 'PT',
        timezone: 'Europe/Lisbon',
        continent: 'Europe'),
    CountryModel(
        id: 16,
        name: 'SPAIN',
        code: 'ES',
        timezone: 'Europe/Madrid',
        continent: 'Europe'),
    CountryModel(
        id: 14,
        name: 'FRANCE',
        code: 'FR',
        timezone: 'Europe/Paris',
        continent: 'Europe'),
    CountryModel(
        id: 17,
        name: 'GERMANY',
        code: 'DE',
        timezone: 'Europe/Berlin',
        continent: 'Europe'),
    CountryModel(
        id: 18,
        name: 'ITALY',
        code: 'IT',
        timezone: 'Europe/Rome',
        continent: 'Europe'),
    CountryModel(
        id: 37,
        name: 'CANADA',
        code: 'CA',
        timezone: 'America/Toronto',
        continent: 'North America'),
    CountryModel(
        id: 49,
        name: 'MEXICO',
        code: 'MX',
        timezone: 'America/Mexico_City',
        continent: 'North America'),
    CountryModel(
        id: 52,
        name: 'ARGENTINA',
        code: 'AR',
        timezone: 'America/Argentina/Buenos_Aires',
        continent: 'South America'),
    CountryModel(
        id: 62,
        name: 'CHILE',
        code: 'CL',
        timezone: 'America/Santiago',
        continent: 'South America'),
    CountryModel(
        id: 60,
        name: 'COLOMBIA',
        code: 'CO',
        timezone: 'America/Bogota',
        continent: 'South America'),
    CountryModel(
        id: 50,
        name: 'PERU',
        code: 'PE',
        timezone: 'America/Lima',
        continent: 'South America'),
    CountryModel(
        id: 11,
        name: 'AUSTRALIA',
        code: 'AU',
        timezone: 'Australia/Sydney',
        continent: 'Oceania'),
    CountryModel(
        id: 8,
        name: 'INDIA',
        code: 'IN',
        timezone: 'Asia/Kolkata',
        continent: 'Asia'),
    CountryModel(
        id: 34,
        name: 'INDONESIA',
        code: 'ID',
        timezone: 'Asia/Jakarta',
        continent: 'Asia'),
    CountryModel(
        id: 5,
        name: 'VIETNAM',
        code: 'VN',
        timezone: 'Asia/Ho_Chi_Minh',
        continent: 'Asia'),
    CountryModel(
        id: 44,
        name: 'PHILIPPINES',
        code: 'PH',
        timezone: 'Asia/Manila',
        continent: 'Asia'),
    CountryModel(
        id: 22,
        name: 'TURKEY',
        code: 'TR',
        timezone: 'Europe/Istanbul',
        continent: 'Europe'),
    CountryModel(
        id: 6,
        name: 'RUSSIA',
        code: 'RU',
        timezone: 'Europe/Moscow',
        continent: 'Europe'),
    CountryModel(
        id: 58,
        name: 'SAUDI ARABIA',
        code: 'SA',
        timezone: 'Asia/Riyadh',
        continent: 'Middle East'),
    CountryModel(
        id: 57,
        name: 'UNITED ARAB EMIRATES',
        code: 'AE',
        timezone: 'Asia/Dubai',
        continent: 'Middle East'),
    CountryModel(
        id: 55,
        name: 'EGYPT',
        code: 'EG',
        timezone: 'Africa/Cairo',
        continent: 'Africa'),
    CountryModel(
        id: 56,
        name: 'SOUTH AFRICA',
        code: 'ZA',
        timezone: 'Africa/Johannesburg',
        continent: 'Africa'),
    CountryModel(
        id: 122,
        name: 'NIGERIA',
        code: 'NG',
        timezone: 'Africa/Lagos',
        continent: 'Africa'),
    CountryModel(
        id: 53,
        name: 'KAZAKHSTAN',
        code: 'KZ',
        timezone: 'Asia/Almaty',
        continent: 'Central Asia'),
  ];

  Future<List<CountryModel>> fetchCountries() async {
    try {
      final response = await _apiClient.get(
        '/category/countries',
        baseUrl: ApiConstants.metadataCdnUrl,
      );
      final data = response.data;
      if (data is Map<String, dynamic> &&
          data['s'] == true &&
          data['cs'] is List) {
        final list = (data['cs'] as List)
            .map((e) => CountryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          await _cacheCountries(list);
          return list;
        }
      }
    } catch (_) {}

    try {
      final response = await _apiClient.get(
        '/category/countries',
        baseUrl: ApiConstants.baseUrl,
      );
      final data = response.data;
      if (data is Map<String, dynamic> &&
          data['s'] == true &&
          data['cs'] is List) {
        final list = (data['cs'] as List)
            .map((e) => CountryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) {
          await _cacheCountries(list);
          return list;
        }
      }
    } catch (_) {}

    // The bundled list is a small subset (it has no Iran, for one), so a device
    // that cannot reach the endpoint used to lose most countries entirely. Use
    // the last complete list we saw before falling back to the subset.
    final cached = await _cachedCountries();
    if (cached != null && cached.isNotEmpty) return cached;

    return defaultFallbackCountries;
  }

  static const String keyCountriesCache = 'countries_cache_v1';

  Future<void> _cacheCountries(List<CountryModel> countries) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(
        keyCountriesCache,
        jsonEncode(countries.map((c) => c.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<List<CountryModel>?> _cachedCountries() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final raw = prefs.getString(keyCountriesCache);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((e) => CountryModel.fromJson(Map<String, dynamic>.from(e)))
          .where((c) => c.id > 0 && c.code.isNotEmpty)
          .toList();
    } catch (_) {
      return null;
    }
  }

  static const List<CategoryModel> defaultFallbackCategories = [
    CategoryModel(
        id: 198,
        title: 'Ensino Fundamental I',
        shortTitle: 'EF1',
        order: 1,
        section: 'Estudantes'),
    CategoryModel(
        id: 199,
        title: 'Ensino Fundamental II',
        shortTitle: 'EF2',
        order: 2,
        section: 'Estudantes'),
    CategoryModel(
        id: 432,
        title: 'Ensino Médio – 1º ano',
        shortTitle: 'EM1',
        order: 3,
        section: 'Estudantes'),
    CategoryModel(
        id: 433,
        title: 'Ensino Médio – 2º ano',
        shortTitle: 'EM2',
        order: 4,
        section: 'Estudantes'),
    CategoryModel(
        id: 200,
        title: 'Ensino Médio – 3º ano (ENEM/Vestibular)',
        shortTitle: 'EM3-ENEM',
        order: 11,
        section: 'Estudantes'),
    CategoryModel(
        id: 434,
        title: 'Ensino Médio – 3º ano (ITA/IME)',
        shortTitle: 'EM3-ITA/IME',
        order: 11,
        section: 'Estudantes'),
    CategoryModel(
        id: 435,
        title: 'Repetente – ENEM/Vestibular',
        shortTitle: 'REP-ENEM',
        order: 12,
        section: 'Estudantes'),
    CategoryModel(
        id: 436,
        title: 'Repetente – ITA/IME',
        shortTitle: 'REP-ITA/IME',
        order: 13,
        section: 'Estudantes'),
    CategoryModel(
        id: 201,
        title: 'Estudante de Graduação',
        shortTitle: 'Graduação',
        order: 21,
        section: 'Universidade e Carreira'),
    CategoryModel(
        id: 438,
        title: 'Estudante de Pós-graduação',
        shortTitle: 'Pós-graduação',
        order: 22,
        section: 'Universidade e Carreira'),
    CategoryModel(
        id: 439,
        title: 'Concurso Público',
        shortTitle: 'Concurso',
        order: 31,
        section: 'Concursos Públicos'),
    CategoryModel(
        id: 440,
        title: 'Magistério',
        shortTitle: 'Magistério',
        order: 32,
        section: 'Concursos Públicos'),
    CategoryModel(
        id: 441,
        title: 'Ordem dos Advogados do Brasil',
        shortTitle: 'OAB',
        order: 41,
        section: 'Exames Profissionais'),
    CategoryModel(
        id: 442,
        title: 'Exame do CFC',
        shortTitle: 'CFC',
        order: 42,
        section: 'Exames Profissionais'),
    CategoryModel(
        id: 202,
        title: 'Estudo de Idiomas',
        shortTitle: 'Idiomas',
        order: 52,
        section: 'Outros'),
    CategoryModel(
        id: 443,
        title: 'Leitura',
        shortTitle: 'Leitura',
        order: 53,
        section: 'Outros'),
    CategoryModel(
        id: 444,
        title: 'Preparação para Certificação',
        shortTitle: 'Certificação',
        order: 54,
        section: 'Outros'),
    CategoryModel(
        id: 203,
        title: 'Outros',
        shortTitle: 'Outros',
        order: 55,
        section: 'Outros'),
  ];

  Future<List<CategoryModel>> fetchCategoriesByCountry({
    required int countryId,
    required String language,
  }) async {
    try {
      final response = await _apiClient.get(
        '/category/category-by-country',
        baseUrl: ApiConstants.metadataCdnUrl,
        queryParameters: {
          'country_id': countryId,
          'countryID': countryId,
          'language': language,
          'lang': language,
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic> &&
          data['s'] == true &&
          data['cs'] is List) {
        final list = (data['cs'] as List)
            .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
            .toList();
        if (list.isNotEmpty) return list;
      }
    } catch (_) {
      try {
        final response = await _apiClient.get(
          '/category/category-by-country',
          baseUrl: ApiConstants.baseUrl,
          queryParameters: {
            'country_id': countryId,
            'countryID': countryId,
            'language': language,
            'lang': language,
          },
        );
        final data = response.data;
        if (data is Map<String, dynamic> &&
            data['s'] == true &&
            data['cs'] is List) {
          final list = (data['cs'] as List)
              .map((e) => CategoryModel.fromJson(e as Map<String, dynamic>))
              .toList();
          if (list.isNotEmpty) return list;
        }
      } catch (_) {}
    }
    return defaultFallbackCategories;
  }

  Future<CountryModel> getSavedCountry() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final id = prefs.getInt(keyCountryId);
      if (id == null) return defaultCountry;

      final code = prefs.getString(keyCountryCode) ?? defaultCountry.code;
      // Repair an id saved from the old calling-code list: a country-scoped
      // request (rankings, group discovery, categories) answers HTTP 500 with
      // it, which surfaced as empty screens. The code is authoritative.
      final canonicalId = canonicalCountryIdByCode[code.toUpperCase()] ?? id;

      final country = CountryModel(
        id: canonicalId,
        name: prefs.getString(keyCountryName) ?? defaultCountry.name,
        code: code,
        timezone: prefs.getString(keyTimezone) ?? defaultCountry.timezone,
        continent: '',
        gmtOffset: prefs.getDouble(keyGmtOffset) ??
            (canonicalId == defaultCountry.id
                ? defaultCountry.gmtOffset
                : null),
        startTime: prefs.getString(keyStartTime) ??
            (canonicalId == defaultCountry.id
                ? defaultCountry.startTime
                : null),
      );

      // Persist the migration once so every later read is already correct.
      if (canonicalId != id) await saveCountry(country);

      return country;
    } catch (_) {
      return defaultCountry;
    }
  }

  Future<void> saveCountry(CountryModel country) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setInt(keyCountryId, country.id);
      await prefs.setString(keyCountryName, country.name);
      await prefs.setString(keyCountryCode, country.code);
      await prefs.setString(keyTimezone, country.timezone);
      if (country.gmtOffset != null) {
        await prefs.setDouble(keyGmtOffset, country.gmtOffset!);
      } else {
        await prefs.remove(keyGmtOffset);
      }
      if (country.startTime != null) {
        await prefs.setString(keyStartTime, country.startTime!);
      } else {
        await prefs.remove(keyStartTime);
      }
    } catch (_) {}
  }

  String getInitialLanguage() {
    try {
      if (_prefs != null) {
        final saved = _prefs!.getString(keyLanguage);
        if (saved != null && saved.isNotEmpty) {
          return saved;
        }
      }
    } catch (_) {}

    return 'pt';
  }

  Future<String> getSavedLanguage() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final saved = prefs.getString(keyLanguage);
      if (saved != null && saved.isNotEmpty) {
        return saved;
      }
    } catch (_) {}

    return 'pt';
  }

  Future<void> saveLanguage(String languageCode) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(keyLanguage, languageCode);
    } catch (_) {}
  }

  Future<int> getDayResetHour() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getInt(keyDayResetHour) ?? 5;
    } catch (_) {
      return 5;
    }
  }

  Future<void> saveDayResetHour(int hour) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setInt(keyDayResetHour, hour);
    } catch (_) {}
  }

  Future<bool> getShowRestTime() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyShowRestTime) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> saveShowRestTime(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyShowRestTime, value);
    } catch (_) {}
  }

  Future<bool> getWakeNotifications() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyWakeNotifications) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> saveWakeNotifications(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyWakeNotifications, value);
    } catch (_) {}
  }

  Future<bool> getSoundEffects() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keySoundEffects) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> saveSoundEffects(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keySoundEffects, value);
    } catch (_) {}
  }

  /// Whether update checks should include pre-releases.
  ///
  /// When the user never touched the toggle, the default follows the running
  /// build: a pre-release build keeps the beta channel, a stable build does not.
  Future<bool> getBetaChannel() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyBetaChannel) ??
          UpdateChannel.defaultEnabledFor(AppConstants.appVersion);
    } catch (_) {
      return UpdateChannel.defaultEnabledFor(AppConstants.appVersion);
    }
  }

  Future<void> saveBetaChannel(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyBetaChannel, value);
    } catch (_) {}
  }

  Future<List<String>> getBlockedUsers() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getStringList(keyBlockedUsers) ?? [];
    } catch (_) {
      return [];
    }
  }

  Future<void> saveBlockedUsers(List<String> users) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setStringList(keyBlockedUsers, users);
    } catch (_) {}
  }

  Future<bool> getDiscordRpcEnabled() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyDiscordRpc) ?? true;
    } catch (_) {
      return true;
    }
  }

  Future<void> saveDiscordRpcEnabled(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyDiscordRpc, value);
    } catch (_) {}
  }

  Future<String> getTimerBackground() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return normalizeTimerBackground(prefs.getString(keyTimerBackground));
    } catch (_) {
      return timerBackgroundTheme;
    }
  }

  Future<void> saveTimerBackground(String value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(
          keyTimerBackground, normalizeTimerBackground(value));
    } catch (_) {}
  }

  Future<String?> getTimerBackgroundImagePath() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final path = prefs.getString(keyTimerBackgroundImagePath)?.trim();
      return path == null || path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTimerBackgroundImagePath(String? path) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      if (path == null || path.trim().isEmpty) {
        await prefs.remove(keyTimerBackgroundImagePath);
      } else {
        await prefs.setString(keyTimerBackgroundImagePath, path.trim());
      }
    } catch (_) {}
  }

  Future<String?> getTimerBackgroundVideoPath() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      final path = prefs.getString(keyTimerBackgroundVideoPath)?.trim();
      return path == null || path.isEmpty ? null : path;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveTimerBackgroundVideoPath(String? path) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      if (path == null || path.trim().isEmpty) {
        await prefs.remove(keyTimerBackgroundVideoPath);
      } else {
        await prefs.setString(keyTimerBackgroundVideoPath, path.trim());
      }
    } catch (_) {}
  }

  Future<String> getTimerFont() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return normalizeTimerFont(prefs.getString(keyTimerFont));
    } catch (_) {
      return timerFontDigital;
    }
  }

  Future<void> saveTimerFont(String value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(keyTimerFont, normalizeTimerFont(value));
    } catch (_) {}
  }

  Future<bool> getObsOverlayMode() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyObsOverlayMode) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveObsOverlayMode(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyObsOverlayMode, value);
    } catch (_) {}
  }

  Future<bool> getClassicYptLook() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyClassicYptLook) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveClassicYptLook(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyClassicYptLook, value);
    } catch (_) {}
  }

  Future<bool> getClassicTopTabs() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getBool(keyClassicTopTabs) ?? false;
    } catch (_) {
      return false;
    }
  }

  Future<void> saveClassicTopTabs(bool value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setBool(keyClassicTopTabs, value);
    } catch (_) {}
  }

  Future<double> getClassicUiScale() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getDouble(keyClassicUiScale) ?? 1.0;
    } catch (_) {
      return 1.0;
    }
  }

  Future<void> saveClassicUiScale(double value) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setDouble(keyClassicUiScale, value);
    } catch (_) {}
  }

  Future<String?> getThemePresetId() async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      return prefs.getString(keyThemePreset);
    } catch (_) {
      return null;
    }
  }

  String? getInitialThemePresetId() {
    try {
      return _prefs?.getString(keyThemePreset);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveThemePresetId(String themeId) async {
    try {
      final prefs = _prefs ?? await SharedPreferences.getInstance();
      await prefs.setString(keyThemePreset, themeId);
    } catch (_) {}
  }

  Future<String> getDarkThemePresetId() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    return prefs.getString(keyDarkThemePreset) ?? 'amoled_lilac';
  }

  Future<String> getLightThemePresetId() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    return prefs.getString(keyLightThemePreset) ?? 'daylight_lilac';
  }

  Future<void> saveSystemThemePresetIds({
    required String darkId,
    required String lightId,
  }) async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    await prefs.setString(keyDarkThemePreset, darkId);
    await prefs.setString(keyLightThemePreset, lightId);
  }
}
