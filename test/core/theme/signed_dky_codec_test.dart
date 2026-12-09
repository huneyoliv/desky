import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:desky/core/theme/theme_signing.dart';
import 'package:desky/core/theme/theme_spec.dart';
import 'package:flutter_test/flutter_test.dart';

const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];
const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const _mp4 = <int>[
  0,
  0,
  0,
  0x18,
  0x66,
  0x74,
  0x79,
  0x70,
  0x6d,
  0x70,
  0x34,
  0x32,
];

ThemeSpec _spec({bool allFonts = false}) {
  final base = DkyCodec.initialSpecFromPalette(
    DeskyThemePalette.midnightNavy,
    name: 'Assinado',
    author: 'Autor',
  );
  return ThemeSpec(
    id: base.id,
    name: base.name,
    author: base.author,
    description: base.description,
    version: 1,
    basePresetId: base.basePresetId,
    palette: base.palette,
    typography: <TypographyRole, TextStyleSpec>{
      if (allFonts)
        for (final role in TypographyRole.values)
          role: TextStyleSpec(
            fontAssetId: 'assets/fonts/${role.name}.ttf',
          )
      else
        TypographyRole.app:
            const TextStyleSpec(fontAssetId: 'assets/fonts/app.ttf'),
    },
    wallpaper: const ThemeWallpaper(
      kind: 'image',
      assetId: 'assets/images/wall.png',
      perScreen: <String, ThemeWallpaper>{
        ThemeComponentScreenForTest.groups: ThemeWallpaper(
          kind: 'video',
          assetId: 'assets/videos/loop.mp4',
        ),
      },
    ),
    surfaces: base.surfaces,
    overrides: base.overrides,
    screenOverrides: base.screenOverrides,
  );
}

abstract final class ThemeComponentScreenForTest {
  static const String groups = 'screen.groups';
}

Map<String, List<int>> _assets({bool allFonts = false}) => <String, List<int>>{
      if (allFonts)
        for (final role in TypographyRole.values)
          'assets/fonts/${role.name}.ttf': _font
      else
        'assets/fonts/app.ttf': _font,
      'assets/images/wall.png': _png,
      'assets/videos/loop.mp4': _mp4,
    };

ThemeSigningService _service() => ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
      trustedSignerStorage: MemoryThemeTrustedSignerStorage(),
    );

List<int> _replaceEntry(
  List<int> packageBytes,
  String path,
  List<int> Function(List<int> bytes) replace,
) {
  final source = ZipDecoder().decodeBytes(packageBytes);
  final output = Archive();
  for (final entry in source) {
    final bytes = entry.readBytes()!;
    output.add(ArchiveFile.bytes(
      entry.name,
      entry.name == path ? replace(bytes) : bytes,
    ));
  }
  return ZipEncoder().encode(output);
}

void main() {
  test('own package roundtrips with all font roles and per-screen assets',
      () async {
    final service = _service();
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: _spec(allFonts: true),
      assets: _assets(allFonts: true),
      signingService: service,
      previewPng: _png,
    );

    final decoded = await DkyCodec.decodeSignedSpec(
      bytes,
      signingService: service,
    );
    expect(decoded.spec.typography, hasLength(TypographyRole.values.length));
    expect(decoded.assets, hasLength(10));
    expect(decoded.previewPng, _png);
    expect(await service.isTrusted(decoded.signature), isTrue);
  });

  test('friend must be trusted explicitly before installation', () async {
    final author = _service();
    final recipient = _service();
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: _spec(),
      assets: _assets(),
      signingService: author,
    );

    await expectLater(
      DkyCodec.decodeSignedSpec(bytes, signingService: recipient),
      throwsA(isA<UntrustedThemeSignerException>()),
    );
    final pending = await DkyCodec.decodeSignedSpec(
      bytes,
      signingService: recipient,
      requireTrusted: false,
    );
    await recipient.trust(pending.signature);
    final accepted = await DkyCodec.decodeSignedSpec(
      bytes,
      signingService: recipient,
    );
    expect(accepted.spec.id, pending.spec.id);
  });

  test('unsigned v2 package is rejected by the signed decoder', () async {
    final bytes = DkyCodec.encodeSpec(spec: _spec(), assets: _assets());
    await expectLater(
      DkyCodec.decodeSignedSpec(bytes, signingService: _service()),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('manifest tampering invalidates the signature', () async {
    final service = _service();
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: _spec(),
      assets: _assets(),
      signingService: service,
    );
    final tampered = _replaceEntry(bytes, 'manifest.json', (bytes) {
      final manifest = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      manifest['name'] = 'Adulterado';
      return utf8.encode(jsonEncode(manifest));
    });

    await expectLater(
      DkyCodec.decodeSignedSpec(tampered, signingService: service),
      throwsA(
        predicate(
          (error) =>
              error is CustomThemeValidationException &&
              error.message.contains('signature'),
        ),
      ),
    );
  });

  test('asset tampering is rejected by its signed SHA-256', () async {
    final service = _service();
    final bytes = await DkyCodec.encodeSignedSpec(
      spec: _spec(),
      assets: _assets(),
      signingService: service,
    );
    final tampered = _replaceEntry(bytes, 'assets/images/wall.png', (bytes) {
      final copy = List<int>.of(bytes);
      copy[0] = 0;
      return copy;
    });

    await expectLater(
      DkyCodec.decodeSignedSpec(tampered, signingService: service),
      throwsA(
        predicate(
          (error) =>
              error is CustomThemeValidationException &&
              error.message.contains('hash'),
        ),
      ),
    );
  });
}
