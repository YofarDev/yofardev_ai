import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/services/secrets/secret_store.dart';
import 'package:yofardev_ai/core/services/secrets/secret_vault.dart';

/// The API key storage on the real platform (Keystore, Keychain): not part of
/// `fverify.sh`. Uses its own throwaway key, never the app's:
///
///     flutter test integration_test/secret_store_test.dart -d <emulator>
///
/// `--dart-define=STEP=write`, then `STEP=read` from a new build, checks that
/// a value survives an app update.
void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  const String step = String.fromEnvironment('STEP');
  const String key = 'secret_store_integration_test';
  const String value = 'é "quoted" {json}\n🔑';

  test('moves a plain value into the platform vault', () async {
    const PlatformSecretVault vault = PlatformSecretVault();
    final SharedPreferences prefs = await SharedPreferences.getInstance();

    if (step == 'read') {
      expect(await SecretStore().read(key), value);
      await vault.delete(key);
      return;
    }

    await vault.delete(key);
    await prefs.setString(key, value);
    expect(await SecretStore().read(key), value);
    expect(prefs.getString(key), isNull);
    expect(await vault.read(key), value);
    if (step == 'write') return;

    await SecretStore().write(key, '');
    expect(await vault.read(key), isNull);
  }, timeout: const Timeout(Duration(seconds: 60)));
}
