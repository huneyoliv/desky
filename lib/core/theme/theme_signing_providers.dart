import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/secure_storage.dart';
import 'theme_signing.dart';

final themeSigningServiceProvider = Provider<ThemeSigningService>((ref) {
  return ThemeSigningService(
    identityStorage: SecureThemeIdentityStorage(storage: appSecureStorage),
  );
});
