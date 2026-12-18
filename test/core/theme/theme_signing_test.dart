import 'dart:convert';

import 'package:desky/core/theme/theme_signing.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('identity persists and signatures detect modified payloads', () async {
    final storage = MemoryThemeIdentityStorage();
    final first = ThemeSigningService(identityStorage: storage);
    final message = utf8.encode('signed theme payload');
    final signature = await first.sign(message);

    expect(signature.publicKey, hasLength(32));
    expect(signature.signatureBytes, hasLength(64));
    expect(signature.keyId, hasLength(64));
    expect(await first.verify(message, signature), isTrue);
    expect(
      await first.verify(utf8.encode('modified payload'), signature),
      isFalse,
    );

    final restarted = ThemeSigningService(identityStorage: storage);
    expect((await restarted.getIdentity()).keyId, signature.keyId);
    expect(await restarted.verify(message, signature), isTrue);
  });

  test('unknown signer requires explicit trust and trust persists', () async {
    final author = ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
    );
    final message = utf8.encode('friend theme');
    final signature = await author.sign(message);
    final trustStorage = MemoryThemeTrustedSignerStorage();
    final recipient = ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
      trustedSignerStorage: trustStorage,
    );

    expect(await recipient.verify(message, signature), isTrue);
    expect(await recipient.isTrusted(signature), isFalse);
    await recipient.trust(signature);
    expect(await recipient.isTrusted(signature), isTrue);

    final restarted = ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
      trustedSignerStorage: trustStorage,
    );
    expect(await restarted.isTrusted(signature), isTrue);
  });

  test('own identity is trusted without writing it to the trust store',
      () async {
    final trustStorage = MemoryThemeTrustedSignerStorage();
    final service = ThemeSigningService(
      identityStorage: MemoryThemeIdentityStorage(),
      trustedSignerStorage: trustStorage,
    );
    final signature = await service.sign(<int>[1, 2, 3]);

    expect(await service.isTrusted(signature), isTrue);
    expect(trustStorage.value, isNull);
    expect(formatThemeFingerprint(signature.keyId).split(' '), hasLength(8));
  });

  test('corrupt persisted identity is not silently replaced', () async {
    final storage = MemoryThemeIdentityStorage()..value = 'not-base64';
    final service = ThemeSigningService(identityStorage: storage);

    await expectLater(service.getIdentity(), throwsStateError);
    expect(storage.value, 'not-base64');
  });
}
