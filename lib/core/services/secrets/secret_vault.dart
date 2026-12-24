import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Raw encrypted key-value storage: the Android Keystore, the Apple Keychain,
/// or the desktop's credential store.
abstract interface class SecretVault {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class PlatformSecretVault implements SecretVault {
  const PlatformSecretVault();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // Never synced to iCloud nor restored on another device.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    // The data protection keychain needs a provisioning profile, which this
    // app does not have. The login keychain trusts the app by its signing
    // team, so a rebuild reads its keys without asking.
    mOptions: MacOsOptions(usesDataProtectionKeychain: false),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}
