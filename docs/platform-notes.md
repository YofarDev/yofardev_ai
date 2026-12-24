# Platform notes

Android is the primary platform. All Flutter targets are present; iOS is untested and the web demo has reduced features.

## Android

### Rive textures

`RiveTexturesPlugin.kt` (added in `MainActivity` after the generated plugins, so its handler answers Rive's channel) gives `rive_native` surfaces whose images are freed on their own thread.

- With Flutter's own `SurfaceProducer` the app froze for good at launch: Rive waits for a free image (`eglSwapBuffers`) on the merged UI/platform thread, the only one that frees them.
- The `MergedPlatformUIThread=disabled` manifest flag is not a way out (unsupported on Android).
- Re-check on every `rive_native` or Flutter upgrade with several cold starts of a **release** build.
- Drop the plugin when Rive stops drawing through a `SurfaceProducer` (0.2.0, `androidHardwareBuffers`).

### Other

- `allowBackup` is off.
- Audio: low-latency players never report their end. See [voice.md](voice.md#audio-players).
- Frame-cost measurements run on an emulator, never the physical phone ([rive-pipeline.md](rive-pipeline.md#performance)).

## Secrets and signing

- API keys (the whole `llm_configs` JSON and the three tool keys) live in `SecretStore` (`lib/core/services/secrets/`, `flutter_secure_storage`), never in the preferences. A new secret goes through it; DI provides one shared instance.
- The first read moves a value an older version left in plain preferences. A failed save is shown to the user; nothing is written in plain text.
- Tests get an in-memory store from `test/flutter_test_config.dart` (`FakeSecretVault` makes it fail). A capture harness must call `FlutterSecureStorage.setMockInitialValues`. Real platforms are covered by `integration_test/secret_store_test.dart`.
- macOS is signed with the Apple Development certificate of team `69966ZMJ9A` (manual style, no profile). An ad-hoc signature makes the Keychain ask again after every rebuild.

## macOS

- Impeller is disabled in `macos/Runner/Info.plist`: Rive crashes the Impeller Metal backend.
- A covered window stops rendering. Keep it unoccluded when capturing.
- An unfocused window pauses Rive's pointer handling. The integration tests pin the app to resumed.

## Fresh worktree: `rive_native` host tests

They fail with "Failed to lookup symbol 'init'" until the native library is there (`build/` is gitignored). CI and a fresh clone download it:

```bash
dart run rive_native:setup --platform macos
```

When another checkout on the machine already did, link the package's copy instead (match the version in `pubspec.lock`):

```bash
mkdir -p build/rive_native && ln -sfn ~/.pub-cache/hosted/pub.dev/rive_native-0.1.11/native build/rive_native/native
```
