import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yofardev_ai/core/errors/secret_storage_exception.dart';
import 'package:yofardev_ai/core/services/secrets/secret_store.dart';

import '../../../helpers/fake_secret_vault.dart';

void main() {
  late FakeSecretVault vault;
  late SecretStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    vault = FakeSecretVault();
    store = SecretStore(vault: vault);
  });

  Future<String?> plain() async =>
      (await SharedPreferences.getInstance()).getString('key');

  test('a value goes to the vault, never to the preferences', () async {
    await store.write('key', 'secret');

    expect(await store.read('key'), 'secret');
    expect(vault.values, <String, String>{'key': 'secret'});
    expect(await plain(), isNull);
  });

  test('an old plain value is moved on the first read', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'key': 'old'});

    expect(await store.read('key'), 'old');
    expect(vault.values['key'], 'old');
    expect(await plain(), isNull);
    expect(await store.read('key'), 'old');
  });

  test('a failed move keeps the plain value and is tried again', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'key': 'old'});
    vault.failWrites = true;

    expect(await store.read('key'), 'old');
    expect(await plain(), 'old');

    vault.failWrites = false;
    expect(await store.read('key'), 'old');
    expect(vault.values['key'], 'old');
    expect(await plain(), isNull);
  });

  test('a vault value wins over a leftover plain one', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'key': 'old'});
    vault.values['key'] = 'new';

    expect(await store.read('key'), 'new');
    expect(await plain(), isNull);
  });

  test('a write during a move is not overwritten by the old value', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'key': 'old'});

    final Future<String?> moving = store.read('key');
    final Future<void> writing = store.write('key', 'new');
    await Future.wait(<Future<void>>[moving, writing]);

    expect(await store.read('key'), 'new');
  });

  test('a failed write throws and never falls back to plain text', () async {
    vault.failWrites = true;

    await expectLater(
      store.write('key', 'secret'),
      throwsA(isA<SecretStorageException>()),
    );
    expect(await plain(), isNull);

    // The queue is not stuck behind the failure.
    vault.failWrites = false;
    await store.write('key', 'secret');
    expect(await store.read('key'), 'secret');
  });

  test('an empty value removes the key everywhere', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'key': 'old'});
    vault.values['key'] = 'old';

    await store.write('key', '');

    expect(vault.values, isEmpty);
    expect(await plain(), isNull);
    expect(await store.read('key'), isNull);
  });

  test('an unreadable vault throws when no plain value is left', () async {
    vault.failReads = true;

    await expectLater(
      store.read('key'),
      throwsA(isA<SecretStorageException>()),
    );
  });
}
