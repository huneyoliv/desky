import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import 'custom_theme.dart';

const String themeSignatureAlgorithm = 'Ed25519';
const String themeSignatureDomain = 'desky.theme/v3';

Uint8List themeSignedMessage(List<int> manifestBytes) => Uint8List.fromList(
      <int>[...utf8.encode(themeSignatureDomain), 0, ...manifestBytes],
    );

String themeFingerprint(List<int> publicKey) => cryptoSha256(publicKey);

String formatThemeFingerprint(String fingerprint) {
  final groups = <String>[];
  for (var offset = 0; offset < fingerprint.length; offset += 8) {
    final end = offset + 8;
    groups.add(fingerprint.substring(offset, end).toUpperCase());
  }
  return groups.join(' ');
}

abstract interface class ThemeIdentityStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class SecureThemeIdentityStorage implements ThemeIdentityStorage {
  SecureThemeIdentityStorage({
    FlutterSecureStorage storage = const FlutterSecureStorage(),
  }) : _storage = storage;

  static const String privateKey = 'desky.theme.signing.ed25519.private.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: privateKey);

  @override
  Future<void> write(String value) =>
      _storage.write(key: privateKey, value: value);
}

class MemoryThemeIdentityStorage implements ThemeIdentityStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String newValue) async => value = newValue;
}

abstract interface class ThemeTrustedSignerStorage {
  Future<String?> read();
  Future<void> write(String value);
}

class FileThemeTrustedSignerStorage implements ThemeTrustedSignerStorage {
  FileThemeTrustedSignerStorage({Future<Directory> Function()? rootDirectory})
      : _rootDirectory = rootDirectory ?? _defaultRoot;

  final Future<Directory> Function() _rootDirectory;

  static Future<Directory> _defaultRoot() async {
    final support = await getApplicationSupportDirectory();
    return Directory(p.join(support.path, 'themes'));
  }

  Future<File> _file() async {
    final root = await _rootDirectory();
    await root.create(recursive: true);
    return File(p.join(root.path, 'trusted_signers.json'));
  }

  @override
  Future<String?> read() async {
    final file = await _file();
    if (!await file.exists()) return null;
    return file.readAsString();
  }

  @override
  Future<void> write(String value) async {
    final file = await _file();
    final temporary = File('${file.path}.tmp-${const Uuid().v4()}');
    try {
      await temporary.writeAsString(value, flush: true);
      await temporary.rename(file.path);
    } catch (_) {
      if (await temporary.exists()) await temporary.delete();
      rethrow;
    }
  }
}

class MemoryThemeTrustedSignerStorage implements ThemeTrustedSignerStorage {
  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String newValue) async => value = newValue;
}

class ThemePackageSignature {
  ThemePackageSignature({
    required List<int> publicKey,
    required List<int> signatureBytes,
  })  : publicKey = List<int>.unmodifiable(publicKey),
        signatureBytes = List<int>.unmodifiable(signatureBytes) {
    if (this.publicKey.length != 32 || this.signatureBytes.length != 64) {
      throw ArgumentError('Invalid Ed25519 key or signature length.');
    }
  }

  final List<int> publicKey;
  final List<int> signatureBytes;
  String get keyId => themeFingerprint(publicKey);
  String get publicKeyBase64 => base64Encode(publicKey);
  String get signatureBase64 => base64Encode(signatureBytes);

  SimplePublicKey get simplePublicKey => SimplePublicKey(
        publicKey,
        type: KeyPairType.ed25519,
      );

  Signature get signature =>
      Signature(signatureBytes, publicKey: simplePublicKey);
}

class ThemeSignerIdentity {
  ThemeSignerIdentity._(this._keyPair, this.publicKey);

  final SimpleKeyPair _keyPair;
  final List<int> publicKey;
  String get keyId => themeFingerprint(publicKey);
  String get publicKeyBase64 => base64Encode(publicKey);
  SimpleKeyPair get keyPair => _keyPair;
}

/// Creates and uses the signing identity owned by this Desky installation.
///
/// Unknown public keys are never trusted implicitly. Trusting a key is a
/// separate, explicit operation performed only after signature verification
/// and user confirmation in the import UI.
class ThemeSigningService {
  ThemeSigningService({
    ThemeIdentityStorage? identityStorage,
    ThemeTrustedSignerStorage? trustedSignerStorage,
    Ed25519? algorithm,
  })  : _identityStorage = identityStorage ?? SecureThemeIdentityStorage(),
        _trustedSignerStorage =
            trustedSignerStorage ?? FileThemeTrustedSignerStorage(),
        _algorithm = algorithm ?? Ed25519();

  final ThemeIdentityStorage _identityStorage;
  final ThemeTrustedSignerStorage _trustedSignerStorage;
  final Ed25519 _algorithm;
  Future<ThemeSignerIdentity>? _identity;
  Future<Map<String, List<int>>>? _trustedKeys;

  Future<ThemeSignerIdentity> getIdentity() => _identity ??= _loadIdentity();

  Future<ThemeSignerIdentity> _loadIdentity() async {
    final encoded = await _identityStorage.read();
    SimpleKeyPair keyPair;
    if (encoded == null || encoded.isEmpty) {
      keyPair = await _algorithm.newKeyPair();
      final seed = await keyPair.extractPrivateKeyBytes();
      await _identityStorage.write(base64Encode(seed));
    } else {
      final List<int> seed;
      try {
        seed = base64Decode(encoded);
      } on FormatException {
        throw StateError('The Desky theme signing identity is corrupt.');
      }
      if (seed.length != 32) {
        throw StateError('The Desky theme signing identity is corrupt.');
      }
      keyPair = await _algorithm.newKeyPairFromSeed(seed);
    }
    final publicKey = await keyPair.extractPublicKey();
    return ThemeSignerIdentity._(
      keyPair,
      List<int>.unmodifiable(publicKey.bytes),
    );
  }

  Future<ThemePackageSignature> sign(List<int> message) async {
    final identity = await getIdentity();
    final signature = await _algorithm.sign(
      message,
      keyPair: identity.keyPair,
    );
    return ThemePackageSignature(
      publicKey: identity.publicKey,
      signatureBytes: signature.bytes,
    );
  }

  Future<bool> verify(
    List<int> message,
    ThemePackageSignature signature,
  ) async {
    if (signature.keyId.length != 64) return false;
    try {
      return await _algorithm.verify(message, signature: signature.signature);
    } on Object {
      return false;
    }
  }

  Future<bool> isTrusted(ThemePackageSignature signature) async {
    final identity = await getIdentity();
    if (signature.keyId == identity.keyId &&
        _keysEqual(signature.publicKey, identity.publicKey)) {
      return true;
    }
    final trusted = await _loadTrustedKeys();
    final key = trusted[signature.keyId];
    return key != null && _keysEqual(key, signature.publicKey);
  }

  Future<void> trust(ThemePackageSignature signature) async {
    final trusted = await _loadTrustedKeys();
    trusted[signature.keyId] = List<int>.unmodifiable(signature.publicKey);
    await _writeTrustedKeys(trusted);
  }

  Future<Map<String, List<int>>> trustedSigners() async =>
      Map<String, List<int>>.unmodifiable(await _loadTrustedKeys());

  Future<Map<String, List<int>>> _loadTrustedKeys() =>
      _trustedKeys ??= _readTrustedKeys();

  Future<Map<String, List<int>>> _readTrustedKeys() async {
    final result = <String, List<int>>{};
    final encoded = await _trustedSignerStorage.read();
    if (encoded == null || encoded.trim().isEmpty) return result;
    final Object? decoded;
    try {
      decoded = jsonDecode(encoded);
    } on FormatException {
      throw StateError('The Desky trusted theme signer store is corrupt.');
    }
    if (decoded is! List) {
      throw StateError('The Desky trusted theme signer store is corrupt.');
    }
    for (final item in decoded) {
      if (item is! String) {
        throw StateError('The Desky trusted theme signer store is corrupt.');
      }
      final key = base64Decode(item);
      if (key.length != 32) {
        throw StateError('The Desky trusted theme signer store is corrupt.');
      }
      result[themeFingerprint(key)] = List<int>.unmodifiable(key);
    }
    return result;
  }

  Future<void> _writeTrustedKeys(Map<String, List<int>> keys) async {
    final entries = keys.entries.toList(growable: false)
      ..sort((a, b) => a.key.compareTo(b.key));
    final encoded = jsonEncode(<String>[
      for (final entry in entries) base64Encode(entry.value),
    ]);
    await _trustedSignerStorage.write(encoded);
    _trustedKeys = Future<Map<String, List<int>>>.value(keys);
  }

  static bool _keysEqual(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var difference = 0;
    for (var index = 0; index < a.length; index++) {
      difference |= a[index] ^ b[index];
    }
    return difference == 0;
  }
}
