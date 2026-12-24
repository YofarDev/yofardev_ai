import 'package:yofardev_ai/core/services/secrets/secret_vault.dart';

/// In-memory [SecretVault] that can be made to fail.
class FakeSecretVault implements SecretVault {
  final Map<String, String> values = <String, String>{};
  bool failReads = false;
  bool failWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw StateError('read refused');
    return values[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('write refused');
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failWrites) throw StateError('delete refused');
    values.remove(key);
  }
}
