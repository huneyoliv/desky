import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/custom_theme.dart';
import 'theme_studio_preview.dart' show studioResourcesProvider;

/// Font loading for the Theme Studio editing session.
///
/// Imported font bytes live in [studioResourcesProvider] under their stable
/// relative asset ids. Each font is registered with FontLoader under a
/// content-derived alias so the live preview can reference it by family.
class StudioFonts {
  StudioFonts._();

  static const String prefix = 'studio-font';

  static bool _hasFontSignature(Uint8List bytes) {
    if (bytes.length < 4) return false;
    final isTrueType = bytes[0] == 0x00 &&
        bytes[1] == 0x01 &&
        bytes[2] == 0x00 &&
        bytes[3] == 0x00;
    final isOpenType = bytes[0] == 0x4f &&
        bytes[1] == 0x54 &&
        bytes[2] == 0x54 &&
        bytes[3] == 0x4f;
    return isTrueType || isOpenType;
  }

  /// Alias under which the font asset is registered in the engine.
  static String aliasFor(String assetId, List<int> bytes) =>
      '$prefix-${cryptoSha256(bytes).substring(0, 12)}';

  /// Loads every font asset present in [resources] and returns the
  /// assetId -> family alias map. Failures (invalid font data) resolve to
  /// a missing entry; the preview then falls back to the bundled family.
  static Future<Map<String, String>> loadAll(
    Map<String, Uint8List> resources,
  ) async {
    final aliases = <String, String>{};
    for (final entry in resources.entries) {
      if (!entry.key.startsWith('assets/fonts/')) continue;
      if (entry.value.isEmpty) continue;
      // Only register files with a font signature (mirrors the .dky codec
      // validation): anything else falls back to the bundled family.
      if (!_hasFontSignature(entry.value)) continue;
      final alias = aliasFor(entry.key, entry.value);
      try {
        final loader = FontLoader(alias)
          ..addFont(Future.value(ByteData.sublistView(entry.value)));
        await loader.load();
        aliases[entry.key] = alias;
      } catch (_) {
        // Invalid font data: leave the alias out and keep the editor usable.
      }
    }
    return aliases;
  }
}

/// Tracks the loaded font aliases for the current editing session.
final studioFontAliasesProvider =
    FutureProvider.autoDispose<Map<String, String>>(
  (ref) async {
    final resources = ref.watch(studioResourcesProvider);
    return StudioFonts.loadAll(resources);
  },
  dependencies: <ProviderOrFamily>[studioResourcesProvider],
);
