import 'dart:io';

/// Root certificates bundled with the app as a fallback trust store.
///
/// Dart's TLS stack on Windows verifies certificates with BoringSSL against the
/// certificate stores it copies at startup; it does not trigger Windows' lazy
/// root installation the way Schannel (curl, browsers, PowerShell) does. On a
/// machine where the issuing root was never fetched into the local store, every
/// request to the API fails with `unable to get local issuer certificate`
/// (dart-lang/sdk#52266).
///
/// The API (`pi.tgclab.com`) and metadata CDN (`picf.tgclab.com`) are served
/// behind Amazon Trust Services. Bundling Amazon's public roots keeps those
/// connections verifiable on every install without weakening TLS: the chain
/// and hostname are still fully verified, just against a known-good anchor.
///
/// Certificates are the official Amazon Trust Services roots:
/// - https://www.amazontrust.com/repository/AmazonRootCA3.pem (ECDSA, API)
/// - https://www.amazontrust.com/repository/AmazonRootCA1.pem (RSA, CDN)
const String amazonRootCa3Pem = '''
-----BEGIN CERTIFICATE-----
MIIBtjCCAVugAwIBAgITBmyf1XSXNmY/Owua2eiedgPySjAKBggqhkjOPQQDAjA5
MQswCQYDVQQGEwJVUzEPMA0GA1UEChMGQW1hem9uMRkwFwYDVQQDExBBbWF6b24g
Um9vdCBDQSAzMB4XDTE1MDUyNjAwMDAwMFoXDTQwMDUyNjAwMDAwMFowOTELMAkG
A1UEBhMCVVMxDzANBgNVBAoTBkFtYXpvbjEZMBcGA1UEAxMQQW1hem9uIFJvb3Qg
Q0EgMzBZMBMGByqGSM49AgEGCCqGSM49AwEHA0IABCmXp8ZBf8ANm+gBG1bG8lKl
ui2yEujSLtf6ycXYqm0fc4E7O5hrOXwzpcVOho6AF2hiRVd9RFgdszflZwjrZt6j
QjBAMA8GA1UdEwEB/wQFMAMBAf8wDgYDVR0PAQH/BAQDAgGGMB0GA1UdDgQWBBSr
ttvXBp43rDCGB5Fwx5zEGbF4wDAKBggqhkjOPQQDAgNJADBGAiEA4IWSoxe3jfkr
BqWTrBqYaGFy+uGh0PsceGCmQ5nFuMQCIQCcAu/xlJyzlvnrxir4tiz+OpAUFteM
YyRIHN8wfdVoOw==
-----END CERTIFICATE-----
''';

const String amazonRootCa1Pem = '''
-----BEGIN CERTIFICATE-----
MIIDQTCCAimgAwIBAgITBmyfz5m/jAo54vB4ikPmljZbyjANBgkqhkiG9w0BAQsF
ADA5MQswCQYDVQQGEwJVUzEPMA0GA1UEChMGQW1hem9uMRkwFwYDVQQDExBBbWF6
b24gUm9vdCBDQSAxMB4XDTE1MDUyNjAwMDAwMFoXDTM4MDExNzAwMDAwMFowOTEL
MAkGA1UEBhMCVVMxDzANBgNVBAoTBkFtYXpvbjEZMBcGA1UEAxMQQW1hem9uIFJv
b3QgQ0EgMTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBALJ4gHHKeNXj
ca9HgFB0fW7Y14h29Jlo91ghYPl0hAEvrAIthtOgQ3pOsqTQNroBvo3bSMgHFzZM
9O6II8c+6zf1tRn4SWiw3te5djgdYZ6k/oI2peVKVuRF4fn9tBb6dNqcmzU5L/qw
IFAGbHrQgLKm+a/sRxmPUDgH3KKHOVj4utWp+UhnMJbulHheb4mjUcAwhmahRWa6
VOujw5H5SNz/0egwLX0tdHA114gk957EWW67c4cX8jJGKLhD+rcdqsq08p8kDi1L
93FcXmn/6pUCyziKrlA4b9v7LWIbxcceVOF34GfID5yHI9Y/QCB/IIDEgEw+OyQm
jgSubJrIqg0CAwEAAaNCMEAwDwYDVR0TAQH/BAUwAwEB/zAOBgNVHQ8BAf8EBAMC
AYYwHQYDVR0OBBYEFIQYzIU07LwMlJQuCFmcx7IQTgoIMA0GCSqGSIb3DQEBCwUA
A4IBAQCY8jdaQZChGsV2USggNiMOruYou6r4lK5IpDB/G/wkjUu0yKGX9rbxenDI
U5PMCCjjmCXPI6T53iHTfIUJrU6adTrCC2qJeHZERxhlbI1Bjjt/msv0tadQ1wUs
N+gDS63pYaACbvXy8MWy7Vu33PqUXHeeE6V/Uq2V8viTO96LXFvKWlJbYK8U90vv
o/ufQJVtMVT8QtPHRh8jrdkPSHCa2XV4cdFyQzR1bldZwgJcJmApzyMZFo6IQ6XU
5MsI+yMRQ+hDKXJioaldXgjUkK642M4UwtBV8ob2xJNDd2ZhwLnoQdeXeGADbkpy
rqXRfboQnoZsG4q5WTP468SQvvG5
-----END CERTIFICATE-----
''';

/// The fallback roots the API clients trust in addition to the platform store.
const List<String> bundledTrustedRootPems = [amazonRootCa3Pem, amazonRootCa1Pem];

/// Builds a [SecurityContext] that trusts the platform roots plus the bundled
/// Amazon anchors. Throws [TlsException] only if the embedded PEM is corrupt.
SecurityContext createApiSecurityContext() {
  final context = SecurityContext(withTrustedRoots: true);
  for (final pem in bundledTrustedRootPems) {
    context.setTrustedCertificatesBytes(pem.codeUnits);
  }
  return context;
}

SecurityContext? _cachedApiSecurityContext;

/// Shared [SecurityContext] for the app's API clients. Built once: every
/// repository owns an [ApiClient], and re-parsing the PEMs per client is
/// needless work.
SecurityContext apiSecurityContext() {
  return _cachedApiSecurityContext ??= createApiSecurityContext();
}

/// Creates the [HttpClient] used for API and OAuth token requests.
///
/// The `HttpClient` factory already honors [HttpOverrides.current], so tests
/// and embedders that swap the client keep working while production installs
/// get the bundled roots.
HttpClient createApiHttpClient() {
  return HttpClient(context: apiSecurityContext());
}
