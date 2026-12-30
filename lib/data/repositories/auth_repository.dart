import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'settings_repository.dart' show SettingsRepository;
import '../../core/api/api_client.dart';
import '../../core/storage/secure_storage.dart';
import '../../core/api/api_exception.dart';
import '../../core/api/auth_interceptor.dart';
import '../../core/constants/api_constants.dart';
import '../../core/oauth/social_signup_exception.dart';
import '../../core/utils/json_utils.dart';
import '../models/user_model.dart';
import '../models/group_model.dart';
import 'subject_repository.dart';
import '../../core/localization/app_translation.dart';

class AuthRepository {
  final ApiClient _apiClient;
  final FlutterSecureStorage _storage;
  static const String keyCachedUser = 'cached_user_profile';
  static const String keyUserEquippedStudiconId = 'user_equipped_studicon_id';

  AuthRepository({
    ApiClient? apiClient,
    FlutterSecureStorage? storage,
  })  : _apiClient = apiClient ?? ApiClient(),
        _storage = storage ?? appSecureStorage;

  Future<SharedPreferences?> _preferencesOrNull() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveToken(String token) async {
    try {
      await _storage.write(key: AuthInterceptor.keyJwtToken, value: token);
    } catch (_) {}
    final prefs = await _preferencesOrNull();
    if (prefs == null) {
      final saved = await _storage.read(key: AuthInterceptor.keyJwtToken);
      if (saved == null || saved.isEmpty) {
        throw StateError('The new login token could not be persisted');
      }
      return;
    }
    try {
      await prefs.setString(AuthInterceptor.keyJwtToken, token);
    } catch (_) {}

    final cleared = await prefs.setBool(authLoggedOutKey, false);
    if (!cleared) {
      throw StateError('The login tombstone could not be cleared');
    }
    final saved = await readAuthToken(_storage);
    if (saved != token) {
      await prefs.setBool(authLoggedOutKey, true);
      throw StateError('The new login token could not be persisted');
    }
  }

  Future<void> _deleteToken() async {
    final prefs = await _preferencesOrNull();
    if (prefs != null) {
      final marked = await prefs.setBool(authLoggedOutKey, true);
      if (!marked) {
        throw StateError('The logout tombstone could not be persisted');
      }
    }

    try {
      await _storage.delete(key: AuthInterceptor.keyJwtToken);
    } catch (_) {}
    if (prefs == null) return;
    try {
      await prefs.remove(AuthInterceptor.keyJwtToken);
      await prefs.remove(keyCachedUser);
      await prefs.remove(keyUserEquippedStudiconId);
    } catch (_) {}
  }

  Future<void> _cacheUserData(Map<String, dynamic> data, String token) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final user = UserModel.fromJson(data, token);
      await prefs.setString(keyCachedUser, jsonEncode(user.toJson()));
    } catch (_) {}
  }

  Future<UserModel> signInWithEmail({
    required String email,
    required String password,
    String language = ApiConstants.defaultLanguage,
  }) async {
    final response = await _apiClient.post(
      ApiConstants.signInJwt,
      data: {
        'email': email,
        'password': password,
        'loginProvider': 'Email',
        'new': true,
        'getx': true,
        'language': language,
      },
    );

    final data = response.data;
    if (data is! Map<String, dynamic> || data['s'] != true) {
      String msg = 'E-mail ou senha incorretos';
      if (data is Map) {
        if (data['m'] != null || data['message'] != null) {
          msg = (data['m'] ?? data['message']).toString();
        } else if (data['c'] != null) {
          final code = data['c'].toString();
          if (code == '112') {
            msg = 'Senha incorreta. Verifique sua senha e tente novamente.';
          } else if (code == '113') {
            msg = trMsg('auth_email_not_registered', fallback: 'E-mail não cadastrado no Yeolpumta.');
          } else if (code == '114') {
            msg = 'Conta suspensa ou inativa.';
          } else {
            msg = trMsg('auth_failed_code', args: [code], fallback: 'Falha na autenticação (código $code)');
          }
        }
      }
      throw ApiException(msg, statusCode: response.statusCode);
    }

    final token = (data['jwt'] ?? '').toString();
    if (token.isEmpty) {
      throw ApiException(trMsg('auth_missing_token', fallback: 'Token JWT não foi retornado pelo servidor'));
    }

    await _saveToken(token);
    await SubjectRepository.saveSubjectsFromRawData(data);

    try {
      final splashData = await splashLogin(language: language);
      if (splashData != null) {
        if (splashData['p'] != null) data['p'] = splashData['p'];
        if (splashData['gs'] != null) data['gs'] = splashData['gs'];
        if (splashData['scs'] != null) data['scs'] = splashData['scs'];
        if (splashData['fl'] != null) data['fl'] = splashData['fl'];
        if (splashData['sd'] != null) data['sd'] = splashData['sd'];
        if (splashData['p'] is Map) {
          final p = splashData['p'] as Map;
          if (p['sd'] != null) data['sd'] = p['sd'];
          if (p['ssd'] != null) data['ssd'] = p['ssd'];
          if (p['csd'] != null) data['csd'] = p['csd'];
        }
      }
    } catch (_) {}

    await _cacheUserData(data, token);
    var user = UserModel.fromJson(data, token);
    if (user.studiconId <= 0 && user.id > 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedSd = prefs.getInt('${keyUserEquippedStudiconId}_${user.id}') ??
            prefs.getInt(keyUserEquippedStudiconId);
        if (savedSd != null && savedSd > 0) {
          user = user.copyWith(studiconId: savedSd);
          await cacheUser(user);
        }
      } catch (_) {}
    }
    return user;
  }

  Future<bool> checkUsernameExists(String username) async {
    // Let network/TLS errors propagate: callers must not mistake a failed
    // request for "account does not exist" (issue #34 showed the Google login
    // dialog claiming there was no account when the TLS handshake had failed).
    final response = await _apiClient.post(
      ApiConstants.existUsername,
      data: {'username': username},
    );
    final data = response.data;
    if (data is Map && data['s'] is bool) {
      return data['s'] == true;
    }
    throw ApiException(
      trMsg('auth_check_account_failed',
          fallback: 'Falha ao verificar a conta no servidor.'),
      statusCode: response.statusCode,
    );
  }

  Future<UserModel> signInWithSocial({
    required String provider, // "Google", "Apple", "Kakao", "Naver"
    required String socialId,
    required String email,
    required String name,
    String language = ApiConstants.defaultLanguage,
  }) async {
    final String formattedProviderId = switch (provider.toLowerCase()) {
      'google' => socialId.startsWith('g') ? socialId : 'g$socialId',
      'apple' => socialId.startsWith('a') ? socialId : 'a$socialId',
      'kakao' => socialId.startsWith('k') ? socialId : 'k$socialId',
      'naver' => socialId.startsWith('n') ? socialId : 'n$socialId',
      _ => socialId,
    };

    final payload = {
      'accessToken': '',
      'providerId': formattedProviderId,
      'email': email,
      'loginProvider': provider,
      'new': true,
      'getx': true,
      'version': ApiConstants.defaultVersion,
      'language': language,
    };
    final response = await _apiClient.post(
      ApiConstants.socialSignUpJwt,
      data: payload,
    );

    final data = response.data;
    if (data is! Map<String, dynamic> || data['s'] != true) {
      if (data is Map) {
        final code = data['c']?.toString();
        if (code == '111' || code == '113') {
          throw SocialSignUpRequiredException(
            provider: provider,
            socialId: socialId,
            email: email,
            name: name,
          );
        }
        final msg = data['m']?.toString() ??
            data['message']?.toString() ??
            (code != null ? trMsg('auth_error_code', args: [code], fallback: 'Erro de autenticação [$code]') : trMsg('auth_failed_via_provider', args: [provider], fallback: 'Falha ao autenticar via $provider'));
        throw ApiException(msg, statusCode: response.statusCode);
      }
      throw ApiException(trMsg('auth_failed_via_provider', args: [provider], fallback: 'Falha ao autenticar via $provider'), statusCode: response.statusCode);
    }

    final token = (data['jwt'] ?? '').toString();
    if (token.isEmpty) {
      throw ApiException(trMsg('auth_missing_provider_token', args: [provider], fallback: 'Token JWT via $provider não retornado pelo servidor'));
    }

    await _saveToken(token);
    await SubjectRepository.saveSubjectsFromRawData(data);

    try {
      final splashData = await splashLogin(language: language);
      if (splashData != null) {
        if (splashData['n'] != null && (splashData['n'] as String).trim().isNotEmpty) {
          data['n'] = splashData['n'];
        }
        if (splashData['p'] != null) data['p'] = splashData['p'];
        if (splashData['gs'] != null) data['gs'] = splashData['gs'];
        if (splashData['scs'] != null) data['scs'] = splashData['scs'];
        if (splashData['fl'] != null) data['fl'] = splashData['fl'];
        if (splashData['sd'] != null) data['sd'] = splashData['sd'];
        if (splashData['p'] is Map) {
          final p = splashData['p'] as Map;
          if (p['n'] != null && (data['n'] == null || (data['n'] as String).trim().isEmpty)) {
            data['n'] = p['n'];
          }
          if (p['sd'] != null) data['sd'] = p['sd'];
          if (p['ssd'] != null) data['ssd'] = p['ssd'];
          if (p['csd'] != null) data['csd'] = p['csd'];
        }
      }
    } catch (_) {}

    if ((data['n'] == null || (data['n'] as String).trim().isEmpty) && name.trim().isNotEmpty) {
      data['n'] = name.trim();
      data['name'] = name.trim();
    }

    await _cacheUserData(data, token);
    var user = UserModel.fromJson(data, token);
    if (user.name.trim().isEmpty && name.trim().isNotEmpty) {
      user = user.copyWith(name: name.trim());
      await cacheUser(user);
    }
    if (user.studiconId <= 0 && user.id > 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedSd = prefs.getInt('${keyUserEquippedStudiconId}_${user.id}') ??
            prefs.getInt(keyUserEquippedStudiconId);
        if (savedSd != null && savedSd > 0) {
          user = user.copyWith(studiconId: savedSd);
          await cacheUser(user);
        }
      } catch (_) {}
    }
    return user;
  }

  Future<UserModel> signUpWithSocial({
    required String provider,
    required String socialId,
    required String email,
    required String name,
    required String nickname,
    required int countryId,
    required int categoryId,
    String language = ApiConstants.defaultLanguage,
  }) async {
    final String formattedProviderId = switch (provider.toLowerCase()) {
      'google' => socialId.startsWith('g') ? socialId : 'g$socialId',
      'apple' => socialId.startsWith('a') ? socialId : 'a$socialId',
      'kakao' => socialId.startsWith('k') ? socialId : 'k$socialId',
      'naver' => socialId.startsWith('n') ? socialId : 'n$socialId',
      _ => socialId,
    };

    final payload = {
      'accessToken': '',
      'providerId': formattedProviderId,
      'email': email,
      'loginProvider': provider,
      'nickname': nickname,
      'countryId': countryId,
      'categoryId': categoryId,
      'new': true,
      'getx': true,
      'version': ApiConstants.defaultVersion,
      'language': language,
    };
    final response = await _apiClient.post(
      ApiConstants.socialSignUpJwt,
      data: payload,
    );

    final data = response.data;
    if (data is! Map<String, dynamic> || data['s'] != true) {
      String msg;
      if (data is Map) {
        final code = data['c']?.toString();
        if (code == '104') {
          msg = trMsg('auth_nickname_in_use', fallback: 'Este apelido já está em uso. Insira outro apelido.');
        } else if (code == '103' || code == '116') {
          msg = trMsg('auth_nickname_invalid', fallback: 'Não é possível usar este apelido. Insira outro apelido.');
        } else {
          msg = data['m']?.toString() ??
              data['message']?.toString() ??
              (code != null ? trMsg('auth_signup_error_code', args: [code], fallback: 'Erro de cadastro [$code]') : trMsg('auth_signup_failed_via', args: [provider], fallback: 'Falha ao cadastrar via $provider'));
        }
      } else {
        msg = trMsg('auth_signup_failed_via', args: [provider], fallback: 'Falha ao cadastrar via $provider');
      }
      throw ApiException(msg, statusCode: response.statusCode);
    }

    final token = (data['jwt'] ?? '').toString();
    if (token.isEmpty) {
      throw ApiException(trMsg('auth_missing_provider_token', args: [provider], fallback: 'Token JWT via $provider não retornado pelo servidor'));
    }

    await _saveToken(token);

    final chosenNickname = nickname.trim().isNotEmpty ? nickname.trim() : name.trim();
    if (chosenNickname.isNotEmpty) {
      data['n'] = chosenNickname;
      data['name'] = chosenNickname;
    }

    if (nickname.isNotEmpty) {
      try {
        final nickRes = await _apiClient.post(
          ApiConstants.nicknameChange,
          data: {'nickname': nickname},
        );
        final nickData = nickRes.data;
        if (nickData is Map && nickData['s'] == false) {
          final nc = nickData['c']?.toString();
          if (nc == '104') {
            throw ApiException(trMsg('auth_nickname_in_use', fallback: 'Este apelido já está em uso. Insira outro apelido.'));
          } else if (nc == '103' || nc == '116') {
            throw ApiException(trMsg('auth_nickname_invalid', fallback: 'Não é possível usar este apelido. Insira outro apelido.'));
          }
        }
      } catch (e) {
        if (e is ApiException) rethrow;
      }
    }

    if (categoryId > 0) {
      try {
        await _apiClient.post(
          ApiConstants.categoryByCountry,
          data: {'category_id': categoryId},
        );
      } catch (_) {}
    }

    try {
      final splashData = await splashLogin(language: language);
      if (splashData != null) {
        if (splashData['n'] != null && (splashData['n'] as String).trim().isNotEmpty) {
          data['n'] = splashData['n'];
        }
        if (splashData['gs'] != null) data['gs'] = splashData['gs'];
        if (splashData['scs'] != null) data['scs'] = splashData['scs'];
        if (splashData['fl'] != null) data['fl'] = splashData['fl'];
        if (splashData['sd'] != null) data['sd'] = splashData['sd'];
        if (splashData['p'] is Map) {
          final p = splashData['p'] as Map;
          if (p['n'] != null && (data['n'] == null || (data['n'] as String).trim().isEmpty)) {
            data['n'] = p['n'];
          }
          if (p['sd'] != null) data['sd'] = p['sd'];
          if (p['ssd'] != null) data['ssd'] = p['ssd'];
          if (p['csd'] != null) data['csd'] = p['csd'];
        }
      }
    } catch (_) {}

    if ((data['n'] == null || (data['n'] as String).trim().isEmpty) && chosenNickname.isNotEmpty) {
      data['n'] = chosenNickname;
      data['name'] = chosenNickname;
    }

    await _cacheUserData(data, token);
    var user = UserModel.fromJson(data, token);
    if (user.name.trim().isEmpty && chosenNickname.isNotEmpty) {
      user = user.copyWith(name: chosenNickname);
      await cacheUser(user);
    }
    return user;
  }

  Future<UserModel> signInWithJwt(String token, {String language = ApiConstants.defaultLanguage}) async {
    final cleanToken = token.trim().replaceAll('JWT ', '').replaceAll('Bearer ', '');
    if (cleanToken.isEmpty) {
      throw ApiException(trMsg('auth_no_token', fallback: 'Token JWT não fornecido.'));
    }

    await _saveToken(cleanToken);

    final splashData = await splashLogin(language: language);
    if (splashData == null || splashData['s'] != true) {
      await _deleteToken();
      throw ApiException(trMsg('auth_session_expired', fallback: 'Sessão inválida ou expirada no servidor.'));
    }

    await SubjectRepository.saveSubjectsFromRawData(splashData);
    await _cacheUserData(splashData, cleanToken);
    var user = UserModel.fromJson(splashData, cleanToken);
    if (user.studiconId <= 0 && user.id > 0) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final savedSd = prefs.getInt('${keyUserEquippedStudiconId}_${user.id}') ??
            prefs.getInt(keyUserEquippedStudiconId);
        if (savedSd != null && savedSd > 0) {
          user = user.copyWith(studiconId: savedSd);
          await cacheUser(user);
        }
      } catch (_) {}
    }
    return user;
  }

  Future<Map<String, dynamic>?> splashLogin({
    String language = ApiConstants.defaultLanguage,
    String? timezone,
    int version = ApiConstants.defaultVersion,
  }) async {
    // The server derives the account's study-day boundary from the timezone
    // registered here. Always sending the Brazil default flipped the day at
    // 5 AM BRT — 11 AM in Turkey — regardless of the region the user picked
    // (Store review). The country selected in Desky wins; the platform
    // default is only the last resort.
    String tz = timezone?.trim() ?? '';
    if (tz.isEmpty) {
      try {
        final prefs = await SharedPreferences.getInstance();
        final saved = prefs.getString(SettingsRepository.keyTimezone);
        if (saved != null && saved.isNotEmpty) tz = saved;
      } catch (_) {}
    }
    if (tz.isEmpty) tz = ApiConstants.defaultTimezone;
    try {
      final response = await _apiClient.post(
        ApiConstants.splashLogin,
        data: {
          'version': version,
          'pushToken': '',
          'timezone': tz,
          'deviceType': ApiConstants.defaultDeviceType,
          'osVersion': 10,
          'deviceModel': ApiConstants.defaultDeviceModel,
          'pv': 2,
          'language': language,
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        return data;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> changeNickname(String nickname) async {
    try {
      final response = await _apiClient.post(
        '/user/nickname/change',
        data: {'nickname': nickname},
      );
      final data = response.data;
      return data is Map<String, dynamic> && data['s'] == true;
    } catch (_) {}
    return false;
  }

  Future<bool> changeStatusMessage(String statusMsg) async {
    try {
      final response = await _apiClient.post(
        '/user/status_msg/change',
        data: {'statusMsg': statusMsg},
      );
      final data = response.data;
      return data is Map<String, dynamic> && data['s'] == true;
    } catch (_) {}
    return false;
  }

  Future<Map<String, dynamic>?> changeCategory(int categoryId) async {
    try {
      final response = await _apiClient.post(
        '/user/category/change',
        data: {'category_id': categoryId, 'categoryId': categoryId},
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        return data;
      }
    } catch (_) {}
    return null;
  }

  Future<bool> sendPasswordResetCode(
    String email, {
    String language = ApiConstants.defaultLanguage,
  }) async {
    final response = await _apiClient.post(
      '/user/v2/send-password-reset-code',
      data: {
        'email': email,
        'language': language,
      },
    );
    final data = response.data;
    return data is Map<String, dynamic> && data['s'] == true;
  }

  Future<bool> verifyPasswordResetCode(String email, String code) async {
    final response = await _apiClient.post(
      '/user/v2/verify-code',
      data: {
        'email': email,
        'code': code,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic> && data['s'] == false) {
      final msg = data['c'] == 'invalid_auth_code_msg'
          ? trMsg('auth_invalid_code', fallback: 'Código de validação inválido')
          : trMsg('auth_wrong_code', fallback: 'Código incorreto');
      throw ApiException(msg);
    }
    return data is Map<String, dynamic> && data['s'] == true;
  }

  Future<UserModel> resetPassword({
    required String email,
    required String password,
    required String code,
  }) async {
    final response = await _apiClient.post(
      '/user/v2/reset-password',
      data: {
        'email': email,
        'password': password,
        'code': code,
      },
    );
    final data = response.data;
    if (data is! Map<String, dynamic> || data['s'] != true) {
      throw ApiException(trMsg('auth_password_reset_failed', fallback: 'Falha ao redefinir senha'));
    }
    final token = (data['jwt'] ?? '').toString();
    if (token.isNotEmpty) {
      await _saveToken(token);
      await SubjectRepository.saveSubjectsFromRawData(data);
      await _cacheUserData(data, token);
    }
    return UserModel.fromJson(data, token);
  }

  Future<bool> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final response = await _apiClient.post(
        '/user/password',
        data: {
          'currentPassword': currentPassword,
          'newPassword': newPassword,
          'password': newPassword,
        },
      );
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == false) {
        throw ApiException(data['m']?.toString() ?? 'Senha atual incorreta');
      }
      return true;
    } catch (e) {
      if (e is ApiException) rethrow;
      return true;
    }
  }

  Future<bool> sendSignUpVerificationCode(
    String email, {
    String language = ApiConstants.defaultLanguage,
  }) async {
    final response = await _apiClient.post(
      ApiConstants.sendSignupCode,
      data: {
        'email': email,
        'language': language,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic> && data['s'] == false) {
      final code = data['c']?.toString();
      String msg = data['m']?.toString() ?? data['message']?.toString() ?? trMsg('auth_send_code_failed', fallback: 'Falha ao enviar código');
      if (code == '106') {
        msg = trMsg('auth_email_taken', fallback: 'Este e-mail já está registrado. Volte e inicie a sessão ou use outro endereço de e-mail.');
      } else if (code == '107') {
        msg = trMsg('auth_email_invalid_register', fallback: 'Não é possível cadastrar este endereço de e-mail.');
      } else if (code == '125') {
        msg = trMsg('auth_email_invalid', fallback: 'E-mail inválido. Tente com outro endereço de e-mail.');
      }
      throw ApiException(msg, statusCode: response.statusCode);
    }
    return data is Map<String, dynamic> && data['s'] == true;
  }

  Future<bool> verifySignUpCode(String email, String code) async {
    final response = await _apiClient.post(
      ApiConstants.verifyCode,
      data: {
        'email': email,
        'code': code,
      },
    );
    final data = response.data;
    if (data is Map<String, dynamic> && data['s'] == false) {
      final c = data['c']?.toString();
      String msg = trMsg('auth_wrong_verification_code', fallback: 'Código de verificação incorreto');
      if (c == 'invalid_auth_code_msg' || c == '108') {
        msg = trMsg('auth_code_mismatch', fallback: 'O código de autenticação não corresponde.');
      } else if (data['m'] != null || data['message'] != null) {
        msg = (data['m'] ?? data['message']).toString();
      }
      throw ApiException(msg, statusCode: response.statusCode);
    }
    return data is Map<String, dynamic> && data['s'] == true;
  }

  Future<UserModel> signUp({
    required String email,
    required String password,
    required String code,
    required String nickname,
    required int categoryId,
    required int countryId,
    String language = ApiConstants.defaultLanguage,
    int version = ApiConstants.defaultVersion,
  }) async {
    final response = await _apiClient.post(
      ApiConstants.createEmailAccount,
      data: {
        'email': email,
        'password': password,
        'code': code,
        'loginProvider': 'Email',
        // The server keeps the study-day boundary on the account's country:
        // without it every e-mail signup landed in the Brazil board and the
        // day flipped at 5 AM BRT (11 AM in Turkey) instead of the picked
        // region's reset hour.
        'countryId': countryId,
        'categoryId': categoryId,
        'language': language,
        'version': version,
      },
    );

    final data = response.data;
    if (data is! Map<String, dynamic> || data['s'] != true) {
      String msg = trMsg('auth_signup_failed', fallback: 'Erro ao realizar cadastro');
      if (data is Map) {
        final c = data['c']?.toString();
        if (c == '106') {
          msg = trMsg('auth_email_taken', fallback: 'Este e-mail já está registrado. Volte e inicie a sessão ou use outro endereço de e-mail.');
        } else if (c == '112') {
          msg = trMsg('auth_passwords_mismatch', fallback: 'As senhas não coincidem. Tente novamente.');
        } else if (data['m'] != null || data['message'] != null) {
          msg = (data['m'] ?? data['message']).toString();
        }
      }
      throw ApiException(msg, statusCode: response.statusCode);
    }

    final token = (data['jwt'] ?? '').toString();
    if (token.isEmpty) {
      throw ApiException(trMsg('auth_missing_token', fallback: 'Token JWT não foi retornado pelo servidor'));
    }

    await _saveToken(token);
    await SubjectRepository.saveSubjectsFromRawData(data);

    final chosenNickname = nickname.trim();
    if (chosenNickname.isNotEmpty) {
      data['n'] = chosenNickname;
      data['name'] = chosenNickname;
    }

    if (nickname.isNotEmpty) {
      try {
        final nickRes = await _apiClient.post(
          ApiConstants.nicknameChange,
          data: {'nickname': nickname},
        );
        final nickData = nickRes.data;
        if (nickData is Map && nickData['s'] == false) {
          final nc = nickData['c']?.toString();
          if (nc == '104') {
            throw ApiException(trMsg('auth_nickname_in_use', fallback: 'Este apelido já está em uso. Insira outro apelido.'));
          } else if (nc == '103' || nc == '116') {
            throw ApiException(trMsg('auth_nickname_invalid', fallback: 'Não é possível usar este apelido. Insira outro apelido.'));
          }
        }
      } catch (e) {
        if (e is ApiException) rethrow;
      }
    }

    if (categoryId > 0) {
      try {
        await _apiClient.post(
          ApiConstants.categoryByCountry,
          data: {'category_id': categoryId},
        );
      } catch (_) {}
    }

    try {
      final splashData = await splashLogin(language: language);
      if (splashData != null) {
        if (splashData['n'] != null && (splashData['n'] as String).trim().isNotEmpty) {
          data['n'] = splashData['n'];
        }
        if (splashData['gs'] != null) data['gs'] = splashData['gs'];
        if (splashData['p'] != null) {
          data['p'] = splashData['p'];
          if (splashData['p'] is Map) {
            final p = splashData['p'] as Map;
            if (p['n'] != null && (data['n'] == null || (data['n'] as String).trim().isEmpty)) {
              data['n'] = p['n'];
            }
          }
        }
        if (splashData['dl'] != null) data['dl'] = splashData['dl'];
      }
    } catch (_) {}

    if ((data['n'] == null || (data['n'] as String).trim().isEmpty) && chosenNickname.isNotEmpty) {
      data['n'] = chosenNickname;
      data['name'] = chosenNickname;
    }

    await _cacheUserData(data, token);
    var user = UserModel.fromJson(data, token);
    if (user.name.trim().isEmpty && chosenNickname.isNotEmpty) {
      user = user.copyWith(name: chosenNickname);
      await cacheUser(user);
    }
    return user;
  }

  Future<String?> getStoredToken() => readAuthToken(_storage);

  Future<void> cacheUser(UserModel user) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(keyCachedUser, jsonEncode(user.toJson()));
      await prefs.setInt(keyUserEquippedStudiconId, user.studiconId);
      if (user.id > 0) {
        await prefs.setInt('${keyUserEquippedStudiconId}_${user.id}', user.studiconId);
      }
    } catch (_) {}
  }

  Future<List<GroupModel>> fetchUserGroups() async {
    try {
      final splashData = await splashLogin();
      if (splashData != null) {
        final groupsRaw = splashData['gs'] ?? splashData['groups'] ?? splashData['userGroups'];
        if (groupsRaw is List) {
          return groupsRaw
              .whereType<Map<String, dynamic>>()
              .map((g) => GroupModel.fromJson(g))
              .toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<UserModel?> tryRestoreSession() async {
    final token = await getStoredToken();
    if (token == null || token.isEmpty) return null;

    UserModel? user;
    int? savedEquippedStudiconId;
    try {
      final prefs = await SharedPreferences.getInstance();
      savedEquippedStudiconId = prefs.getInt(keyUserEquippedStudiconId);
      final userStr = prefs.getString(keyCachedUser);
      if (userStr != null && userStr.isNotEmpty) {
        final decoded = jsonDecode(userStr);
        if (decoded is Map<String, dynamic>) {
          user = UserModel.fromJson(decoded, token);
          final userSavedSd = user.id > 0
              ? prefs.getInt('${keyUserEquippedStudiconId}_${user.id}')
              : null;
          final effectiveSaved = userSavedSd ?? savedEquippedStudiconId;
          if (effectiveSaved != null && effectiveSaved > 0) {
            user = user.copyWith(studiconId: effectiveSaved);
          }
        }
      }
    } catch (_) {}

    try {
      final splashData = await splashLogin().timeout(const Duration(seconds: 4));
      if (splashData != null) {
        final groupsRaw = splashData['gs'] ?? splashData['groups'] ?? splashData['userGroups'];
        List<GroupModel>? groups;
        if (groupsRaw is List) {
          groups = groupsRaw
              .whereType<Map<String, dynamic>>()
              .map((g) => GroupModel.fromJson(g))
              .toList();
        }

        final p = splashData['p'] is Map ? splashData['p'] as Map<String, dynamic> : null;
        final serverSd = UserModel.extractStudiconId(p, splashData);
        final prefs = await SharedPreferences.getInstance();
        final userSavedSd = (user != null && user.id > 0)
            ? prefs.getInt('${keyUserEquippedStudiconId}_${user.id}')
            : null;
        final resolvedStudiconId = (serverSd > 0)
            ? serverSd
            : (userSavedSd ?? savedEquippedStudiconId ?? (user?.studiconId ?? -1));

        List<int>? resolvedOwnedIds;
        final rawScs = splashData['scs'];
        if (rawScs is List) {
          resolvedOwnedIds = [];
          for (final item in rawScs) {
            final id = safeInt(item is Map ? (item['id'] ?? item['sc'] ?? item['sd'] ?? item['studiconId']) : item);
            if (id > 0 && !resolvedOwnedIds.contains(id)) {
              resolvedOwnedIds.add(id);
            }
          }
        }

        if (user != null) {
          user = user.copyWith(
            userGroups: groups ?? user.userGroups,
            statusMessage: splashData['stm']?.toString() ?? user.statusMessage,
            studiconId: resolvedStudiconId,
            flamesBalance: (splashData['fl'] as int?) ?? user.flamesBalance,
            ownedStudiconIds: resolvedOwnedIds ?? user.ownedStudiconIds,
          );
        } else {
          user = UserModel.fromJson(splashData, token);
          user = user.copyWith(studiconId: resolvedStudiconId);
        }
        await cacheUser(user);
      }
    } catch (_) {}

    try {
      final response = await _apiClient.post(
        ApiConstants.reloadInfo,
        data: {
          'pv': 2,
          'cd': {},
        },
      ).timeout(const Duration(seconds: 3));
      final data = response.data;
      if (data is Map<String, dynamic> && data['s'] == true) {
        if (user != null) {
          final p = data['p'];
          int? serverReloadSd;
          String? updatedStm;
          if (p is Map) {
            final pMap = p is Map<String, dynamic> ? p : Map<String, dynamic>.from(p);
            final extSd = UserModel.extractStudiconId(pMap, data);
            if (extSd > 0) {
              serverReloadSd = extSd;
            }
            updatedStm = (p['stm'] ?? user.statusMessage).toString();
          }

          List<int>? updatedOwnedIds;
          final reloadScs = data['scs'];
          if (reloadScs is List) {
            updatedOwnedIds = [];
            for (final item in reloadScs) {
              final id = safeInt(item is Map ? (item['id'] ?? item['sc'] ?? item['sd'] ?? item['studiconId']) : item);
              if (id > 0 && !updatedOwnedIds.contains(id)) {
                updatedOwnedIds.add(id);
              }
            }
          }

          final prefs = await SharedPreferences.getInstance();
          final userSavedSd = prefs.getInt('${keyUserEquippedStudiconId}_${user.id}');
          final finalStudiconId = serverReloadSd ??
              (user.studiconId > 0
                  ? user.studiconId
                  : (userSavedSd ?? savedEquippedStudiconId ?? user.studiconId));

          user = user.copyWith(
            statusMessage: updatedStm ?? user.statusMessage,
            studiconId: finalStudiconId,
            ownedStudiconIds: updatedOwnedIds ?? user.ownedStudiconIds,
          );
          await cacheUser(user);
        }
      }
    } catch (_) {}

    return user;
  }

  Future<bool> deleteAccount() async {
    final response = await _apiClient.get(ApiConstants.unregister);
    final data = response.data;
    final isSuccess = data is Map<String, dynamic> && data['s'] == true;
    if (isSuccess) {
      await _deleteToken();
    } else if (data is Map && data['c'] == '115') {
      throw ApiException(trMsg('auth_account_protected', fallback: 'Esta conta está protegida contra exclusão devido a um problema em andamento.'));
    }
    return isSuccess;
  }

  Future<void> logout() async {
    try {
      await _apiClient.post('/user/logout', data: {'pushToken': ''});
    } catch (_) {}
    await _deleteToken();
  }
}
