import 'dart:convert';
import 'dart:io';

import 'package:dio/io.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:desky/core/api/api_client.dart';
import 'package:desky/core/network/trusted_roots.dart';

/// Extracts the DER bytes from a single-certificate PEM block.
List<int> _derFromPem(String pem) {
  final body = pem
      .replaceAll('-----BEGIN CERTIFICATE-----', '')
      .replaceAll('-----END CERTIFICATE-----', '')
      .replaceAll(RegExp(r'\s+'), '');
  return base64.decode(body);
}

void main() {
  group('bundled Amazon trust anchors', () {
    test('both PEMs are valid certificates Dart can load into a SecurityContext', () {
      final context = createApiSecurityContext();
      // Loading succeeded; building the client must not throw either.
      final client = HttpClient(context: context);
      client.close(force: true);
    });

    test('every bundled root carries the expected Amazon subject', () {
      expect(bundledTrustedRootPems, hasLength(2));
      // X.509 subject CN is stored as an ASCII string in the DER sequence, so
      // the name is found directly in the decoded bytes.
      final ca3 = latin1.decode(_derFromPem(amazonRootCa3Pem));
      final ca1 = latin1.decode(_derFromPem(amazonRootCa1Pem));
      expect(ca3, contains('Amazon Root CA 3'));
      expect(ca1, contains('Amazon Root CA 1'));
      // Roots are self-signed: subject and issuer names appear twice.
      expect('Amazon Root CA 3'.allMatches(ca3).length, greaterThanOrEqualTo(2));
      expect('Amazon Root CA 1'.allMatches(ca1).length, greaterThanOrEqualTo(2));
    });

    test('apiSecurityContext is cached and reusable', () {
      final first = apiSecurityContext();
      final second = apiSecurityContext();
      expect(identical(first, second), isTrue);
    });

    test('createApiHttpClient returns a real client', () {
      final client = createApiHttpClient();
      expect(client, isA<HttpClient>());
      client.close(force: true);
    });

    test('ApiClient pins Dio to the shared TLS-fallback adapter', () {
      final apiClient = ApiClient();
      expect(apiClient.dio.httpClientAdapter, isA<IOHttpClientAdapter>());
      apiClient.dio.httpClientAdapter.close(force: true);
    });
  });
}
