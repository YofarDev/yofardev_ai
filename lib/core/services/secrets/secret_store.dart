import 'dart:async';

import 'package:shared_preferences/shared_preferences.dart';

import '../../errors/secret_storage_exception.dart';
import '../../utils/logger.dart';
import 'secret_vault.dart';

/// Where API keys live: encrypted in a [SecretVault], never in the plain
/// preferences.
///
/// Earlier versions kept them in the preferences under the same names. The
/// first read of a key moves its old value: the plain copy is removed only
/// once the vault has given the value back, so a failure never loses a key.
class SecretStore {
  SecretStore({SecretVault vault = const PlatformSecretVault()})
    : _vault = vault;

  final SecretVault _vault;

  /// Operations run one at a time: a move must not overwrite a newer value.
  Future<void> _tail = Future<void>.value();

  /// The value of [key], or null when there is none.
  ///
  /// Throws [SecretStorageException] when the vault cannot be read and no
  /// plain copy is left.
  Future<String?> read(String key) => _enqueue(() async {
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? legacy = prefs.getString(key);
    try {
      final String? stored = await _vault.read(key);
      if (legacy == null) return stored;
      if (stored == null && legacy.isNotEmpty) {
        await _vault.write(key, legacy);
        if (await _vault.read(key) != legacy) {
          throw const SecretStorageException('the moved value differs');
        }
      }
      await prefs.remove(key);
      return stored ?? legacy;
    } catch (e) {
      if (legacy == null) throw SecretStorageException.from(e);
      // Still usable; the next read tries to move it again.
      AppLogger.error(
        'Could not move "$key" to the secure storage (${e.runtimeType})',
        tag: 'SecretStore',
      );
      return legacy;
    }
  });

  /// Stores [value] under [key]; an empty value removes it.
  ///
  /// Throws [SecretStorageException] when it could not be stored: the plain
  /// preferences are never a fallback.
  Future<void> write(String key, String value) => _enqueue(() async {
    try {
      if (value.isEmpty) {
        await _vault.delete(key);
      } else {
        await _vault.write(key, value);
      }
    } catch (e) {
      throw SecretStorageException.from(e);
    }
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  });

  Future<T> _enqueue<T>(Future<T> Function() operation) {
    final Future<T> result = _tail.then((_) => operation());
    _tail = result.then<void>((_) {}, onError: (Object _) {});
    return result;
  }
}
