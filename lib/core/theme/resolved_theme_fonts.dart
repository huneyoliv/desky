import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'custom_theme.dart';
import 'custom_theme_providers.dart';
import 'custom_theme_store.dart';
import '../../features/settings/theme_notifier.dart';

/// Familias de fonte resolvidas para um tema customizado ativo.
///
/// Uma familia `null` significa "use a familia atual": o asset da fonte
/// nao existe, e invalido ou falhou ao carregar. O fallback e sempre
/// silencioso para a aparencia atual do app.
class ResolvedThemeTypography {
  const ResolvedThemeTypography({
    this.bodyFamily,
    this.displayFamily,
    this.timerFamily,
  });

  /// Alias carregado para a fonte de corpo (texto geral).
  final String? bodyFamily;

  /// Alias carregado para a fonte de display (titulos).
  final String? displayFamily;

  /// Alias carregado para a fonte do timer.
  ///
  /// Carregado e exposto para etapas futuras; nesta etapa ele NAO muda a
  /// preferencia atual do timer.
  final String? timerFamily;
}

/// Resolve `Future<File?>` para o asset de um tema customizado.
typedef CustomThemeAssetFileResolver = Future<File?> Function(
  CustomTheme theme,
  String assetPath,
);

/// Carrega fontes de temas customizados como familias dinamicas do engine.
class ResolvedThemeFonts {
  ResolvedThemeFonts._();

  /// Prefixo fixo dos aliases dinamicos: `desky-custom-<themeId8>-<role>`.
  static const String aliasPrefix = 'desky-custom';

  static const String _bodyRole = 'body';
  static const String _displayRole = 'display';
  static const String _timerRole = 'timer';

  static final CustomThemeStore _defaultStore = CustomThemeStore();

  /// Cache de resultados por (alias, hash do asset): evita recarregar a
  /// mesma fonte a cada resolucao e guarda tambem falhas (asset ausente ou
  /// invalido nao deve ser tentado de novo a cada rebuild).
  static final Map<String, String?> _cache = <String, String?>{};

  /// Primeiros 8 caracteres do id do tema (UUID normalizado).
  static String themeId8(String themeId) =>
      themeId.length >= 8 ? themeId.substring(0, 8) : themeId;

  /// Alias deterministico e colision-free por tema/papel.
  static String aliasFor(String themeId, String role) =>
      '$aliasPrefix-${themeId8(themeId)}-$role';

  /// Limpa o cache de fontes (uso em testes).
  @visibleForTesting
  static void clearCache() => _cache.clear();

  /// Carrega as fontes do [theme] sob aliases dinamicos.
  ///
  /// Qualquer problema (asset ausente, bytes invalidos, falha do engine)
  /// devolve familia `null` para o papel afetado sem propagar erro.
  static Future<ResolvedThemeTypography> resolve(
    CustomTheme? theme, {
    CustomThemeAssetFileResolver? assetFile,
  }) async {
    if (theme == null) return const ResolvedThemeTypography();
    final resolver = assetFile ?? _defaultStore.assetFile;
    final body = await _loadFontFamily(
      theme,
      theme.fonts.body,
      _bodyRole,
      resolver,
    );
    final display = await _loadFontFamily(
      theme,
      theme.fonts.display,
      _displayRole,
      resolver,
    );
    final timer = await _loadFontFamily(
      theme,
      theme.fonts.timer,
      _timerRole,
      resolver,
    );
    return ResolvedThemeTypography(
      bodyFamily: body,
      displayFamily: display,
      timerFamily: timer,
    );
  }

  static Future<String?> _loadFontFamily(
    CustomTheme theme,
    CustomThemeFont font,
    String role,
    CustomThemeAssetFileResolver resolver,
  ) async {
    final assetPath = font.asset;
    if (assetPath == null) return null;
    final alias = aliasFor(theme.id, role);
    final hash = theme.assets[assetPath]?.sha256 ?? assetPath;
    final cacheKey = '$alias|$hash';
    if (_cache.containsKey(cacheKey)) return _cache[cacheKey];

    String? result;
    try {
      final file = await resolver(theme, assetPath);
      final bytes = file == null ? null : await file.readAsBytes();
      if (bytes != null && _looksLikeFont(bytes)) {
        final loader = FontLoader(alias)
          ..addFont(
            Future<ByteData>.value(
              ByteData.sublistView(bytes),
            ),
          );
        await loader.load();
        result = alias;
      }
    } catch (_) {
      // Fallback silencioso: bytes invalidos, arquivo ilegivel ou engine
      // recusou a fonte. A familia atual continua em uso.
      result = null;
    }
    _cache[cacheKey] = result;
    return result;
  }

  static bool _looksLikeFont(Uint8List bytes) {
    if (bytes.length < 4) return false;
    final isTtf = bytes[0] == 0x00 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00;
    final isOtf = bytes[0] == 0x4F &&
        bytes[1] == 0x54 &&
        bytes[2] == 0x54 &&
        bytes[3] == 0x4F;
    return isTtf || isOtf;
  }
}

/// Tipografia do tema customizado ativo.
///
/// Devolve `null` quando nao ha tema custom ativo (a aparencia atual fica
/// intacta). E async-safe por natureza: o primeiro frame renderiza sem ela
/// (AsyncLoading) e o tema e reconstruido quando carrega.
final resolvedThemeTypographyProvider =
    FutureProvider<ResolvedThemeTypography?>((ref) async {
  // ref.watch de um FutureProvider devolve AsyncValue: so usamos o valor
  // quando ja resolvido. Enquanto carrega (ou sem custom) devolvemos null e
  // a aparencia atual fica intacta.
  final active = ref.watch(activeCustomThemeProvider);
  final theme = active.asData?.value;
  if (theme == null) return null;
  final store = ref.watch(customThemeStoreProvider);
  return ResolvedThemeFonts.resolve(theme, assetFile: store.assetFile);
});
