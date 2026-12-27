# AI Agent Documentation - Yofardev AI

> Short guide for AI agents and developers. Topic docs: [docs/README.md](docs/README.md).

---

## Project Overview

- **What**: animated AI avatar app. Chat with an LLM (OpenAI-format or Gemini) that answers with TTS, lip-synced animation and function calling (web search, weather, news…)
- **Version**: 3.0.0+6. Dart SDK `^3.11.0`, Flutter `>=3.41.0` in `pubspec.yaml` (README and CI use 3.50)
- **Architecture**: Clean Architecture, `lib/features/<name>/{data,domain,presentation}` + shared `lib/core/`
- **App shell**: `lib/app.dart`; `lib/main.dart` is bootstrap only
- **Platforms**: all Flutter targets present; Android is primary (iOS untested, web demo has reduced features)
- **CI**: `.github/workflows/ci.yml` runs `./scripts/fverify.sh` on macOS (Flutter 3.50.4); run it locally before finishing anyway

---

## Commands

```bash
flutter pub get                                            # install dependencies
./scripts/fphonon.sh                                       # voice weights, once per checkout (docs/voice.md)
./scripts/fcodegen.sh --models                             # regen freezed/json code (after model changes)
./scripts/fcodegen.sh --l10n                               # regen localizations (after .arb edits)
./scripts/ftest.sh                                         # all tests (includes architecture_test.dart)
./scripts/ftest.sh test/features/chat                      # focused: one directory
./scripts/ftest.sh --changed                               # only the tests the git diff can affect
./scripts/ftest.sh --update-goldens test/features/avatar   # regenerate golden images (intentionally only)
./scripts/frive.sh [sceneId ...]                           # rebuild .riv files (docs/rive-pipeline.md)

# Before finishing ANY change (quality gate):
./scripts/fverify.sh        # non-mutating gate (format check + analyze + test)
./scripts/fverify.sh --fix  # dart fix --apply + dart format on source dirs, then the gate
```

- Run tests through `./scripts/ftest.sh`, never a bare `flutter test`: it waits for a slot in a machine-wide queue shared with every project on this machine and compiles full runs into parallel shards. A file that only passes alone keeps its own isolate with a `// ftest:isolate` line.
- `fverify.sh` without `--fix` never rewrites source: resolve deps and codegen yourself first. `--fix` refuses `dart fix` when it would touch more than 25 files (an SDK migration: decide on it separately).
- Both end with one verdict line (`FTEST ok …`, `FVERIFY failed steps=… log=<path>`). After a failure read that log; do not run the tests again to see more.
- A pre-commit hook (`scripts/fguard.sh`) refuses app code that has not passed `fverify.sh`.

---

## Helper Scripts (`scripts/`, details in `scripts/README.md`)

Run a tool when its question comes up, not as a routine check. `./scripts/fverify.sh --fix`
is the gate: run it once when the change is done, and again only after fixing what it reported.

| Command | When to use it | Effects |
| --- | --- | --- |
| `./scripts/fmap.sh [feature [--api]]` | Start of a session, before exploring files; with a feature: its routes, consumers, tests and a test command; `--api`: the feature's public contracts (what its barrel exports) instead of reading its files. | Read-only: the translation folder and languages, then one line per feature (one block with a feature; needs `uv`). |
| `./scripts/ftest.sh [paths] [--changed[=REF]] [--slowest[=N]]` | Running tests, with paths or `--changed[=REF]` (tests affected by the git diff, against HEAD or merge-base(REF, HEAD); full suite when in doubt) while iterating; never a bare `flutter test`. | Waits its turn in a machine-wide queue: do not kill or retry a waiting run. Ends with up to 3 failing tests and why, then `FTEST ok` or `FTEST failed … log=<path>`: read that log, do not run the tests again to see more. Full runs and runs of 4 files or more share isolates: tests must not leak global state. |
| `./scripts/fverify.sh --fix` | Before finishing any app change. | Applies `dart fix` + `dart format`, then checks format, ARB, analysis and tests. Ends like `ftest.sh`, with `FVERIFY ok` or `FVERIFY failed steps=… log=<path>`. Without `--fix`: no rewrites. Content that already passed in the last 12 hours is not run again (`already-passed=…`; `FORGE_VERIFY_ALWAYS=1` forces it). A pre-commit hook refuses app code that has not passed it. |
| `./scripts/fgen.sh feature_name [--with-service] [--with-dto] \| [--screen-only]` | Add a new feature; `--screen-only` for a standalone page with no data (help, legal, about). | Writes the scaffold, tests and translations, and wires DI and router (router only with `--screen-only`: module routes, screen, flow test). |
| `./scripts/fgen.sh --batch features.yaml` | Add several features at once (YAML `features:` list with `name`, `screen_only`, `service`, `dto`): wiring, `gen-l10n` and `build_runner` run once. Only the features the task implements. | Same writes as one `fgen` per feature, then one `FGEN ok features=N files=M` line. Nothing is rolled back after publication: on failure run `./scripts/fgen.sh --check`. Needs `uv`; usage errors exit 64. |
| `./scripts/fgen.sh [feature_name] --check` | After a refactor that touches wiring (DI, router, route constants, DI smoke test), or to see what a feature lacks; no name: every feature. | Read-only, resolved by the analyzer (`fdart.dart`). Lines `✓` ok, `✗` proven problem, `!` warning, `–` not applicable, `i` cannot decide. Exit 0, 1 on any `✗`, 2 unknown feature, 64 usage. |
| `./scripts/fstr.sh key "French" "English" [key "French" "English"]...` | Add localization keys (several triples per call). | Updates both ARB files, regenerates localization, lists the languages that still lack a key. |
| `./scripts/fstr.sh [--update] --from file.json` | Same for any language: new keys, the languages a key still lacks, or (`--update`) changed texts. File (`-` = stdin): `{"key": {"en": "…", "de": "…"}}`. Instead of editing ARB files by hand. | Refuses, before writing, what `farb.sh check` would refuse. |
| `./scripts/fstr.sh --update key "French" "English" [...]` | Change the text of existing keys. | Rewrites both ARB values in place (position and `@key` metadata kept), regenerates localization. |
| `./scripts/fstr.sh --rename old new [--apply]` | Rename a key everywhere (every ARB file and the Dart code). | Preview by default: the exact edit list, written nowhere; references are resolved by the analyzer, dynamic uses are listed under "To check by hand". `--apply` writes, runs `gen-l10n` and `dart analyze`, and restores on failure. |
| `./scripts/fl10n.sh [paths] [--changed[=REF]]` | Find hardcoded user-facing strings; with paths or `--changed` only in those files or the lines changed against HEAD (or merge-base(REF, HEAD)). | Read-only. |
| `./scripts/farb.sh check [arb-dir] [--lang xx]` | After changing translations. | Read-only, blocking. |
| `./scripts/farb.sh diff [arb-dir] [--base REF] [--lang xx] [--json]` | After the source text of keys changed: which translations to look at again (potentially outdated, missing, kept after a deletion). Pair with `check --lang xx`. | Read-only, advisory; against merge-base(REF, HEAD), uncommitted changes included. Exit 0 whatever it finds, 2 on usage or an unresolved base. |
| `./scripts/fimp.sh`, then `--apply` | Repair broken imports. | Preview writes nothing: review it first. Apply keeps its edits even if it then fails. |
| `./scripts/fdead.sh` | Find potentially unreferenced files. | Read-only; resolved imports, from production roots and from tests: dead files, and a test-only section (reachable only from tests). Needs `uv`; cannot prove deletion is safe. |
| `./scripts/fcheck.sh [package_name]` | Review dependencies or one package's imports. | Read-only; check indirect usage before removing a package. |
| `./scripts/fcodegen.sh [--deps] [--l10n] [--models] [--verbose]` | Regenerate code: `pub get`, `gen-l10n`, `build_runner` (no flag: all three, in that order). | Writes generated files. One `FCODEGEN ok ...` line on success; on failure a short block ending in `Log:`. Exit 0, 1 failure, 2 usage. |
| `./scripts/fclean.sh [app_path...]`, then `--apply` | Disk space is low, or when leaving an app for a while; `--except build` keeps build caches of an app in use. | Dry run lists sizes. Apply removes git-ignored build caches (with the app's Xcode DerivedData), old store renders, `node_modules`/`.venv`, clean idle agent worktrees and merged agent branches (unmerged ones kept), then runs `flutter pub get`. `--xcode-orphans` adds machine-wide DerivedData of deleted projects. |
| `./scripts/fanal.sh [project_path]` | Gather leads for an audit. | Overwrites `flutter_analysis.md`; heuristic. |

Most tools also need [uv](https://docs.astral.sh/uv/) on PATH.

---

## Quick Reference

### Technology Stack

- **State**: flutter_bloc ^9.1.1 (Cubit default)
- **Models**: freezed ^4.0.1 (union types) + json_serializable
- **Errors**: `Result<T>` from `lib/core/models/result.dart` (`Result.ok` / `Result.err(Failure)`); fpdart is banned
- **DI**: get_it ^9.2.1
- **Routing**: go_router ^18.1.1
- **L10n**: ARB files in `lib/core/l10n/` (en/fr), generated code in `lib/core/l10n/generated/`
- **Animation and voice**: Rive, Phonon TTS on device

### Critical Rules

1. **All DI in `lib/core/di/service_locator.dart`** - Never wire elsewhere
2. **No cubit-to-cubit dependencies** - Use domain services
3. **No cross-feature imports** - Features may only import another feature's
   public API barrel (`lib/features/<name>/<name>.dart`) or `core/services/`.
   A feature's barrel is its whole public API (it may re-export its
   presentation layer — that is how Home consumes features). Feature
   dependencies must stay **acyclic**; a contract two features both need goes
   into `core/repositories/`. `core/` never imports `features/` (except the
   composition roots `core/di/` and `core/router/`). The app shell lives in
   `lib/app.dart`; `lib/main.dart` is bootstrap only.
4. **`getIt` resolved ONLY in** `lib/core/di/service_locator.dart`,
   `lib/app.dart`, and `lib/core/router/app_router.dart` — everything else
   receives dependencies via constructor injection (enforced by
   `test/architecture_test.dart`)
5. **DI registrations (`getIt.register*`) appear only in `service_locator.dart`**
   (enforced)
6. **Feature `domain/` must not import that feature's `data/` or
   `presentation/`** (enforced)
7. **No raw colors or fonts outside `lib/core/design/`** — no
   `AppColors`/`AppPalette`/`Colors.*` (except `Colors.transparent`), and
   `google_fonts` only in `lib/core/design/` and `lib/main.dart` (enforced)

Note: `lib/core/repositories/` holds the shared repository contracts —
`settings_repository.dart` (consumed by `core/services/agent`),
`chat_repository.dart` (also consumed by demo) and
`global_memory_repository.dart` (also consumed by settings); keeping them in
core is what keeps feature dependencies acyclic, and core may not import
features. `AvatarRepository` (avatar) lives in its owning feature's
`domain/repositories/` — import via the feature barrel.

These layering rules are **enforced by `test/architecture_test.dart`**: an
analyzer-based gate (`test/support/architecture_checker.dart`, the FlutterForge
checker with this project's documented adaptations — whole-feature barrels, the
app logger allowed in domain) plus scan rules for the fpdart ban, barrel-only
imports and the design-layer rules, so `flutter test` fails on violation.

### Conventions

- **Explicit types everywhere** (`always_specify_types: true`): no `var` or inference in new code
- **Relative imports** within the package (`prefer_relative_imports`)
- **State idiom**: union states (freezed) for load-lifecycle screens, flat `copyWith` states for persistent interactive state
- **User-facing strings** go through `AppLocalizations`: add keys with `./scripts/fstr.sh`, never edit `lib/core/l10n/generated/`
- **Generated files** (`*.g.dart`, `*.freezed.dart`): never hand-edit; rerun `build_runner`
- **Design layer** in `lib/core/design/` (import `design.dart`): colours via `context.colors` / `context.tokens`, text via `context.text`, scene accent via `context.tokens.scene` (`accent`, `onAccent`, `glow`). Theme and accents: [docs/avatar.md](docs/avatar.md#scene-colours-and-theme)
- **UI kit** in `lib/core/design/components/`, own barrel `components.dart` (not re-exported by `design.dart`): `AppIconButton` (48 dp hit area), `GlassPanel` (optional `shape:`), `AppPill`, `AppScaffold`, `SpeechBubbleBorder`. Glass is the only surface style. Rive widgets: [docs/rive-pipeline.md](docs/rive-pipeline.md#ui-kit)
- **What Home shows** is one drawn file, `assets/rive/stage.riv` (place + avatar), driven by `StageLife` and `RiveStageView`: [docs/avatar.md](docs/avatar.md#the-ghibli-stage-contract-v27). The older vector avatar and scenes are kept but unused on Home
- **Home's stage** lives in `lib/features/home/presentation/widgets/stage/`, assembled by `widgets/home_content_stack.dart`. Keep the Rive scene and avatar layer free of `MediaQuery` and theme reads
- **New features**: `./scripts/fgen.sh` wires DI, router and the DI test at the `// fgen:` markers (`service_locator.dart`, `app_router.dart`, `route_constants.dart`, the DI test); hand-written features register as before. The template's `flayout.sh` is left out on purpose: this app's theme comes from the scene

### Gotchas

- Changing a freezed model or ARB file **requires regeneration**, or analysis and tests fail.
- Codegen is scoped by `build.yaml`: `@freezed` classes must live in `models/` or `bloc/` (plus `core/services/stream_processor/`, `core/services/llm/`, `features/sound/domain/`). Elsewhere they get no generated part: move the class or extend `build.yaml`.
- Golden images live in `test/**/goldens/`: regenerate only for an intentional visual change.
- Widget tests that need app styling use `AppTheme.dark`; goldens go through `GoldenTestHelper.init()` + `makeTestableWidget` + `matchGolden`.
- Fonts are bundled in `assets/fonts/google_fonts/` (Fraunces 400/500/600, Manrope 400/500), runtime fetching is off: a new weight needs a new TTF.
- The architecture test bans the substring `Outfit` under `lib/`, even inside an identifier.
- Rive types stay in `lib/features/avatar/presentation/` and `lib/core/design/rive/` (enforced).
- Never hand-edit a `.riv`: change `rive/tools/` and run `./scripts/frive.sh` (`stage.riv`: `rive/ghibli/build.sh`). `rive/CONTRACT.md` names everything ([pipeline](docs/rive-pipeline.md)).
- Audio players come from `newAudioPlayer()`, never `AudioPlayer()` (a test scans `lib/`) ([why](docs/voice.md#audio-players)).
- A new secret goes through `SecretStore`, never the preferences ([secrets](docs/platform-notes.md#secrets-and-signing)).
- Never stop painting the Rive avatar: paused, it sends no events ([avatar passage](docs/avatar.md#avatar-passage)).
- Haptics go only through `FoleyService` (a test checks it).
- Without the voice weights the app runs text-only ([voice](docs/voice.md#getting-the-weights)).
- macOS: Impeller is off (Rive crashes it); covered windows stop rendering ([macOS](docs/platform-notes.md#macos)).
- Fresh worktree: `rive_native` host tests fail with "Failed to lookup symbol 'init'" until you [install the library](docs/platform-notes.md#fresh-worktree-rive_native-host-tests).

### Read before touching

| Area | Doc |
| --- | --- |
| Ghibli stage, avatar, scenes, camera, journeys, wardrobe, captions, drags, tiers, accessibility, UI lab | [docs/avatar.md](docs/avatar.md) |
| `.riv` files, generators, id ranges, gates, captures, frame cost | [docs/rive-pipeline.md](docs/rive-pipeline.md), [rive/CONTRACT.md](rive/CONTRACT.md) |
| TTS, lip sync, sound, speech input | [docs/voice.md](docs/voice.md) |
| Android, macOS, signing, secrets | [docs/platform-notes.md](docs/platform-notes.md) |
| Scripts and scaffolding | [scripts/README.md](scripts/README.md) |

### Common Operations

```dart
// Resolve a service (composition roots ONLY: service_locator.dart, app.dart,
// app_router.dart; elsewhere use constructor injection)
getIt<ServiceType>()

// State pattern (freezed)
@freezed
sealed class ChatState with _$ChatState {
  const factory ChatState.initial() = _Initial;
  const factory ChatState.loading() = _Loading;
  const factory ChatState.success() = _Success;
  const factory ChatState.failure(String message) = _Failure;
}

// Error handling (Result<T>): classify unknown exceptions in
// repositories/datasources via mapExceptionToFailure(e, stackTrace: st,
// tag: '<ClassName>') from lib/core/errors/exception_mapper.dart; show UI text
// via localizeFailure(AppLocalizations.of(context), failure) from
// lib/core/l10n/failure_localization.dart. Never display failure.message or
// e.toString().
Future<Result<Chat>> getCurrentChat();
result.when(
  err: (failure) => emit(state.copyWith(
    error: localizeFailure(AppLocalizations.of(context), failure),
  )),
  ok: (chat) => emit(state.copyWith(chat: chat)),
);
```

---

## Feature Structure

```
lib/features/
├── avatar/          # Rive avatar + scenes
├── chat/            # ❗ CORE: chat, streaming, TTS
├── demo/            # Demo mode
├── home/            # Home screen (no barrel: never imported cross-feature)
├── settings/        # App configuration
├── sound/           # Sound effects and TTS
└── talking/         # Lip-sync animation
```

Each feature except `home` exposes a public API barrel at `lib/features/<name>/<name>.dart`; cross-feature imports go through it only.

| Key file | Purpose |
| --- | --- |
| `lib/core/di/service_locator.dart` | All DI wiring |
| `lib/features/chat/presentation/bloc/chat_cubit.dart` | Main chat coordinator |
| `lib/features/chat/domain/services/chat_streaming_service.dart` | Streaming + inline tool calling |
| `lib/features/sound/domain/services/tts_queue_service.dart` | TTS queue |
