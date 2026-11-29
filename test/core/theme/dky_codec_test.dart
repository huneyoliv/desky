import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:desky/core/theme/custom_theme.dart';
import 'package:desky/core/theme/dky_codec.dart';
import 'package:desky/core/theme/theme_palette.dart';
import 'package:flutter_test/flutter_test.dart';

const _png = <int>[0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];
const _font = <int>[0, 1, 0, 0, 1, 2, 3, 4];

CustomTheme _theme() => CustomTheme.create(
      name: 'Meu Tema',
      author: 'Autor',
      palette: DeskyThemePalette.amoledLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body', asset: 'assets/body.ttf'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.image('assets/wallpaper.png'),
      navigation: CustomThemeNavigation.transparent,
      assets: [
        CustomThemeAsset(path: 'assets/wallpaper.png', bytes: _png),
        CustomThemeAsset(path: 'assets/body.ttf', bytes: _font),
      ],
    );

List<int> _package(
  Map<String, dynamic> manifest,
  Map<String, List<int>> assets,
) {
  final archive = Archive();
  archive.add(
      ArchiveFile.bytes('manifest.json', utf8.encode(jsonEncode(manifest))));
  for (final entry in assets.entries) {
    archive.add(ArchiveFile.bytes(entry.key, entry.value));
  }
  return ZipEncoder().encode(archive);
}

Map<String, dynamic> _manifest(CustomTheme theme) =>
    jsonDecode(jsonEncode(theme.toManifest())) as Map<String, dynamic>;

void main() {
  test('roundtrip preserves metadata, palette, assets and stable id', () {
    final theme = _theme();
    final decoded = DkyCodec.decode(DkyCodec.encode(theme));

    expect(decoded.id, theme.id);
    expect(decoded.contentHash, theme.contentHash);
    expect(decoded.name, 'Meu Tema');
    expect(decoded.author, 'Autor');
    expect(decoded.navigation, CustomThemeNavigation.transparent);
    expect(decoded.palette.id, theme.palette.id);
    expect(decoded.assets['assets/wallpaper.png']!.bytes, _png);
    expect(decoded.assets['assets/body.ttf']!.bytes, _font);
    expect(decoded.fonts.body.asset, 'assets/body.ttf');
  });

  test('preset background works without assets', () {
    final theme = CustomTheme.create(
      name: 'Simples',
      author: 'Autor',
      palette: DeskyThemePalette.daylightLilac,
      fonts: const CustomThemeFonts(
        body: CustomThemeFont(family: 'Body'),
        display: CustomThemeFont(family: 'Display'),
        timer: CustomThemeFont(family: 'Timer'),
      ),
      background: const CustomThemeBackground.preset('aurora'),
      navigation: CustomThemeNavigation.solid,
    );
    final decoded = DkyCodec.decode(DkyCodec.encode(theme));
    expect(decoded.background.kind, CustomThemeBackgroundKind.preset);
    expect(decoded.background.value, 'aurora');
    expect(decoded.assets, isEmpty);
  });

  test('video is rejected on encode and decode', () {
    final theme = _theme();
    final manifest = _manifest(theme);
    manifest['background'] = {'kind': 'video', 'asset': 'assets/movie.mp4'};
    expect(
      () => DkyCodec.decode(_package(manifest, {
        'assets/wallpaper.png': _png,
        'assets/body.ttf': _font,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );
    expect(
      () => DkyCodec.encode(
        CustomTheme.create(
          name: 'Video',
          author: 'Autor',
          palette: DeskyThemePalette.amoledLilac,
          fonts: const CustomThemeFonts(
            body: CustomThemeFont(family: 'Body'),
            display: CustomThemeFont(family: 'Display'),
            timer: CustomThemeFont(family: 'Timer'),
          ),
          background: const CustomThemeBackground.video('assets/movie.mp4'),
          navigation: CustomThemeNavigation.solid,
        ),
      ),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('rejects hash mismatch and invalid asset signature', () {
    final theme = _theme();
    final manifest = _manifest(theme);
    final assets = manifest['assets'] as List<dynamic>;
    assets[0]['sha256'] = List.filled(64, '0').join();
    expect(
      () => DkyCodec.decode(_package(manifest, {
        'assets/wallpaper.png': _png,
        'assets/body.ttf': _font,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );

    final badBytes = <int>[1, 2, 3];
    final validManifest = _manifest(theme);
    final badAssets = validManifest['assets'] as List<dynamic>;
    badAssets[0]['size'] = badBytes.length;
    badAssets[0]['sha256'] = cryptoSha256(badBytes);
    expect(
      () => DkyCodec.decode(_package(validManifest, {
        'assets/wallpaper.png': badBytes,
        'assets/body.ttf': _font,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('rejects traversal, extra entries and missing manifest', () {
    final theme = _theme();
    final manifest = _manifest(theme);
    final assets = manifest['assets'] as List<dynamic>;
    assets[0]['path'] = '../wallpaper.png';
    manifest['background'] = {'kind': 'image', 'asset': '../wallpaper.png'};
    expect(
      () => DkyCodec.decode(_package(manifest, {
        '../wallpaper.png': _png,
        'assets/body.ttf': _font,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );

    expect(
      () => DkyCodec.decode(_package(_manifest(theme), {
        'assets/wallpaper.png': _png,
        'assets/body.ttf': _font,
        'assets/extra.png': _png,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );

    final archive = Archive();
    archive.add(ArchiveFile.bytes('assets/wallpaper.png', _png));
    expect(
      () => DkyCodec.decode(ZipEncoder().encode(archive)),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('rejects duplicate case-insensitive entries and oversized manifest', () {
    final archive = Archive();
    archive.add(ArchiveFile.bytes(
        'manifest.json', utf8.encode(jsonEncode(_manifest(_theme())))));
    archive.add(ArchiveFile.bytes('assets/A.png', _png));
    archive.add(ArchiveFile.bytes('assets/a.PNG', _png));
    expect(
      () => DkyCodec.decode(ZipEncoder().encode(archive)),
      throwsA(isA<CustomThemeValidationException>()),
    );

    final big = Archive();
    big.add(
        ArchiveFile.bytes('manifest.json', List<int>.filled(64 * 1024 + 1, 0)));
    expect(
      () => DkyCodec.decode(ZipEncoder().encode(big)),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });

  test('rejects unsupported schema and too many entries', () {
    final manifest = _manifest(_theme());
    manifest['schemaVersion'] = 2;
    expect(
      () => DkyCodec.decode(_package(manifest, {
        'assets/wallpaper.png': _png,
        'assets/body.ttf': _font,
      })),
      throwsA(isA<CustomThemeValidationException>()),
    );

    final archive = Archive();
    archive.add(ArchiveFile.bytes('manifest.json', <int>[123, 125]));
    for (var i = 0; i < 8; i++) {
      archive.add(ArchiveFile.bytes('assets/$i.png', _png));
    }
    expect(
      () => DkyCodec.decode(ZipEncoder().encode(archive)),
      throwsA(isA<CustomThemeValidationException>()),
    );
  });
}
