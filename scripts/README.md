## CLI Tools

The following utility scripts are included in this app. Run them from the app
root. Bash and Flutter/Dart must be on `PATH`; `fgen`, `fstr`, `fl10n`, `farb`,
`fimp`, `fclean`, `fmap <feature>`, `fdead`, `frive`, and `ftest.sh --slowest` / `--changed` also require [uv](https://docs.astral.sh/uv/).

| Script | Purpose |
|--------|---------|
| `./scripts/ftest.sh [paths] [--slowest[=N]] [flutter test args]` | Run tests (use it instead of a bare `flutter test`). Waits for a slot in a machine-wide queue shared by every project (lock in `~/.cache/flutterforge/test-queue`; runs scoped to paths use a separate light lane, so a one-file check never waits behind another project's full suite; a slot is reclaimed only when its holder and its `flutter test` are both gone), runs niced, and prints each compile error once without tool stack frames. The output ends with at most 3 failing tests, two lines each (`✗ file: test (line N)`, then the reason), and one verdict line: `FTEST ok tests=12 duration=8.1s`, or `FTEST failed tests=5 shown=3 duration=8.1s log=.dart_tool/flutterforge/logs/ftest-….log`. The log holds the whole output (the 10 newest are kept), so nothing is lost behind `\| tail`, and a verdict stays readable when a pipe hides the exit code (no verdict with a JSON reporter). A full run (no paths) imports the test files into `FORGE_TEST_SHARDS` generated entrypoints (default 4, balanced by file size; `.dart_tool/flutterforge/shard_<n>_test.dart`) that run in parallel: one compile and one isolate per shard instead of per file — 2–4× faster on small suites, ~30% on a 260-file one; golden tests, files with library-level `@TestOn`/`@Tags`/`@Timeout`/`@Skip`, files whose `main` returns a Future and files with a `// ftest:isolate` line run in their own isolate (add that line to a test that passes alone but fails in a full run). It also skips `test/architecture_test.dart` when `lib/`, `pubspec.lock` and the checker are unchanged since its last green unfiltered run (only a full run without `--name`/`--tags`-style options records it; always on CI, or `FORGE_ARCH_ALWAYS=1`). `--changed[=REF]` runs only the tests the git diff (against `HEAD`, or against `git merge-base REF HEAD` with `REF`; plus untracked files) can affect, mapped by `scripts/fdeps.py`: the changed feature's tests and its consumers'; the full suite when `lib/core/`, `pubspec`, ARB files or anything it cannot place changed (the one-line output says which file); `fverify.sh` refuses it. `--slowest[=N]` (default 10) runs one isolate per file and prints the slowest files and tests (needs `uv`). Environment: `FORGE_QUEUE=0`, `FORGE_QUEUE_SLOTS` / `FORGE_QUEUE_LIGHT_SLOTS` (default 1), `FORGE_NICE` (default 10), `FORGE_TEST_CONCURRENCY` (default 4 full, 2 scoped), `FORGE_TEST_SHARDS`, `FORGE_TEST_AGGREGATE=0` (one isolate per file). |
| `./scripts/fverify.sh [--fix]` | **Quality Gate**: `dart format` check, then `flutter analyze` + `flutter test` (failures-only reporter; pass `--reporter expanded` for full output). Non-mutating by default; `--fix` first runs `dart fix --apply` and `dart format` on the Dart source dirs (`lib`, `test`, `bin`, `tool`, `integration_test` — never `build/`). A format failure still runs analysis and tests so everything is reported in one pass. The output ends with the first problems of each failed step and one verdict line: `FVERIFY ok steps=format,arb,analyze,test duration=52.1s`, or `FVERIFY failed steps=format,test duration=52.1s log=.dart_tool/flutterforge/logs/fverify-….log` (the whole output). Run `--fix` before finishing any change. |
| `./scripts/fguard.sh` | **Commit Guard** (run for you): the first `fverify.sh` run outside CI installs a git pre-commit hook (never replacing an existing one). The hook refuses a commit touching app code (`lib`, `test`, other Dart source dirs, `l10n`, `pubspec.lock`, `analysis_options.yaml`, `build.yaml`, `l10n.yaml`) unless the current working tree passed a full `fverify.sh`. It compares fingerprints and runs no tests; Markdown and `pubspec.yaml` (version bumps) never need a run, verified work can be split into several commits, and passed states are shared between worktrees. Runs narrowed by extra test arguments are not recorded. Opt out: `git commit --no-verify` once, or `git config flutterforge.commitguard false`. |
| `./scripts/fgen.sh "name" [--with-service] [--with-dto] \| [--screen-only]` | **Generate New Feature**: Creates Clean Architecture boilerplate (lean by default; optional layers via flags; `--screen-only` for a standalone page with no data: module routes, localized screen and flow test only) and runs code generation. Refuses to overwrite an existing feature; snake_case or camelCase names. `--check` and `--batch`: see the two rows below. |
| `./scripts/fgen.sh [name] --check` | **Feature Integration Check** (read-only, usable alone): with a name, one feature; without, every feature. Facts come from the analyzer (`scripts/fdart.dart feature-check`), so any accepted form passes (extra arguments, custom route path, renamed files). Checks the module, its DI registration and router wiring, route constants, the DI smoke test, the localization keys it uses against the template ARB, and that generated code exists and is current. Prints one line per finding: `✓` ok, `✗` proven problem, `!` warning, `–` not applicable, `i` cannot decide (says why). Exit 0 (`!` and `i` never fail), 1 on any `✗` or when the analysis cannot run, 2 unknown feature, 64 usage (combined with other options). Run it after a refactor that touches wiring. |
| `./scripts/fgen.sh --batch features.yaml` | **Generate Several Features**: `features.yaml` holds a `features:` list whose items have `name` and the optional booleans `screen_only`, `service`, `dto` (`screen_only` cannot combine with the others; unknown keys, an empty list or a duplicate name are refused with every error listed, exit 64, nothing written). Same layouts as single `fgen`; the wiring is staged and published once, then one `fstr` call (one `gen-l10n`), one `build_runner` run (skipped when no feature has a model or DTO), one format and one analysis. Takes no other argument. Output: one line per feature, then `FGEN ok features=N files=M duration=...`; the full output is in `.dart_tool/flutterforge/logs/`. After publication nothing is rolled back: on failure the features stay in place, the block says what is missing and ends with `Next: ./scripts/fgen.sh --check`. Batch only the features the task implements. Needs `uv`. |
| `./scripts/fstr.sh "key" "FR" "EN" [...more triples] [project_path]` | **Add Localization**: Adds one or more keys to both French and English `.arb` files (folder and names from `l10n.yaml`) in one validated pass, then regenerates localization once. Requires a new lowerCamelCase key, valid ARB JSON, and matching placeholders. Defaults to the current project. It lists the languages that still lack a key, because the gate requires all of them. `--from file.json` (`-` = stdin) writes any set of languages: `{"key": {"en": "Hello", "fr": "Bonjour", "pt_BR": "Olá"}}`; it adds new keys and the languages an existing key lacks, never replaces a text without `--update`, and refuses before writing what `farb.sh check` would refuse (placeholders, plural categories, glossary, script). `--update` (a flag, so a key may be named `update`) changes the text of keys that already exist, keeping their position and `@key` metadata, with the same validation. `--rename old new [--apply] [project_path]` renames a key in every ARB file (ARB metadata included) and in the Dart code: references are resolved by the analyzer (`scripts/fdart.dart l10n-refs`), not by text. Without `--apply` it prints the exact edit list and writes nothing, plus a "To check by hand" list (uses it cannot prove, such as a key built at runtime), never edited. `--apply` refuses when a file changed since planning, writes, runs `flutter gen-l10n` and `dart analyze`, and on failure restores only the files that still hold what the rename wrote. Success: `FSTR ok renamed=old->new arb_files=N dart_edits=M`. |
| `./scripts/fl10n.sh [--test] [PATH...] [--changed[=REF]]` | **Find Unlocalized Strings**: Scans `lib/` (`--test`: and `test/`) for hardcoded user-facing strings that should use `AppLocalizations`. With paths, only those files or directories; with `--changed`, only the lines changed against `HEAD` (plus untracked files), or since `git merge-base REF HEAD` with `=REF`. |
| `./scripts/farb.sh check [arb-dir] [--lang xx] [--glossary path]` | **ARB Translation Gate** (read-only, blocking): reads `arb-dir`, `template-arb-file` and `relax-syntax` from `l10n.yaml` (Flutter defaults otherwise) and checks every translated ARB against the template: missing/extra keys, empty values, ICU syntax, placeholders and select cases, CLDR plural categories (via Babel; `=N` branches count when they cover every integer of a category), `l10n/glossary.yaml` do-not-translate and fixed terms, `x-maxLength`, expected script, untranslated copies, whitespace and endings. A template `@key` with `"x-doNotTranslate": true` (endonyms, emails) must be copied verbatim (rule `do-not-translate`); values that are only an email, URL, number or symbols skip the script and untranslated rules. Prints `file:key: rule: message` per failure and exits 1 on any; warnings (`length-ratio`, `plural-extra`) never fail. `fverify.sh` runs it when the app has ARB files and uv is installed. `farb.sh score <lang>` is a placeholder for the advisory semantic checks. |
| `./scripts/farb.sh diff [arb-dir] [--base REF] [--lang xx] [--json]` | **ARB Change Review** (advisory): after the source ARB file changed, lists the translations to look at again: potentially outdated (source text changed), missing, and kept after a deletion. Compares with `git merge-base REF HEAD` (`--base`, default `main`, else `master`, else `HEAD`: uncommitted changes only); uncommitted changes count. `--lang xx` limits it to one locale; `--json` adds each key's `@metadata`, for a translator brief. Exit 0 whatever it finds, 2 on usage, configuration, outside a git repository or an unresolved base. Use it with `farb.sh check --lang xx`. |
| `./scripts/fcodegen.sh [--all] [--deps] [--l10n] [--models] [--verbose]` | **Code Generation**: `flutter pub get`, `flutter gen-l10n` (skipped without `l10n.yaml`) and `dart run build_runner build --delete-conflicting-outputs` (skipped without `build_runner`), always in that order, stopping at the first failure; no step flag = `--all`. Success: one line, `FCODEGEN ok steps=... duration=...`. Failure: on stderr `FCODEGEN failed step=<step>`, at most 30 relevant lines, `Next:` and `Log:` (the full output is in `.dart_tool/flutterforge/logs/`); `--verbose` streams the tools' output. Two runs in the same app wait for each other. Exit 0, 1 failure, 2 usage or outside an app. `fgen` and `fstr` use it. |
| `./scripts/fanal.sh [project_path]` | **Audit**: Writes or overwrites `flutter_analysis.md` in the selected project (defaults to the current directory). Heuristic findings guide source review; they do not establish architecture violations. |
| `./scripts/fmap.sh [feature [--api]]` | **Project Map** (read-only): one line per feature with its routes, DI/router wiring, optional layers and barrel dependencies. Run it at the start of a session instead of exploring files. `fmap.sh <feature>` prints one feature's routes, consumers, state, repositories, tests and a test command (needs `uv`). `--api` prints the feature's public contracts, what its barrel exports (read from the syntax tree by `scripts/fdart.dart api`); an unknown feature exits 2. |
| `./scripts/fdead.sh` | **Potentially Unreferenced Files** (advisory only; needs `uv`): follows resolved import/export/part chains (`fdeps.py imports`), not file names, from two kinds of roots: production (`lib/main*.dart`, `bin/`, `tool/`) and tests (`test/**/*_test.dart`, `test/flutter_test_config.dart`, `integration_test/`). *Dead* files are reachable from neither (files that only import each other form one cluster); the *test-only* section lists files reachable from tests but not from production, with the shortest test path as evidence. `--test` also scans test helper files. Never deletes anything — conditional imports count every branch, and custom entry points and reflection are invisible, so review every finding manually. |
| `./scripts/fimp.sh` / `./scripts/fimp.sh --apply` | **Fix Imports** (preview-first): with no flags, displays proposed repairs and writes nothing; `--apply` repairs unambiguous broken imports, then re-runs analysis and reports failure without rollback. Never repairs a `lib/` import into `test/`, and never gives a test helper a `package:` URI. |
| `./scripts/fcheck.sh [package_name]` | **Dependency Inventory** (review aid): compares dependencies with direct imports, or lists imports of one package. Results do not establish that a dependency is removable; inspect exports, indirect usage, code generation, assets and platform channels. |
| `./scripts/fclean.sh [app_path...] [--apply] [--only cats] [--except cats] [--idle-hours N] [--xcode-orphans] [--no-pub-get]` | **Reclaim Disk Space** (dry run first): lists, with sizes, what it would remove from this app (or the apps given) in four categories, and removes it only with `--apply`. `build`: `build/`, `.dart_tool/`, `android/.gradle`, `android/.kotlin`, Python and coverage caches, and the Xcode DerivedData folders whose recorded workspace is this app. `renders`: `assets/appstore/<version>/` for every version except the pubspec one (else the newest; `out_dir` of `store_shots.yaml` is honoured), `assets/appstore/promo/screens`, `ux-audit/screens`, `graphify-out`. `deps`: `node_modules/`, `.venv/`. `worktrees`: linked worktrees of the app that live inside it (agent worktrees under `.claude/worktrees/`) or in an agent folder (`../_worktrees/`, `~/.zcode-executor/worktrees/`, extra ones in `FCLEAN_AGENT_ROOTS`), with no uncommitted or untracked change and no checkout or commit for `--idle-hours` (default 3), plus DerivedData of worktrees that no longer exist; a removed worktree's branch and any `worktree-*` / `task/*` branch without a worktree are deleted only when merged into the app's HEAD (`git branch -d`), so no commit is lost. `--xcode-orphans` adds a machine-wide section (also outside an app): every DerivedData folder whose recorded workspace no longer exists. A path is removed only when git ignores it and it holds no tracked file (outside git, only `build/` and `.dart_tool/`); symlinks are never followed. After removing `.dart_tool/` it runs `flutter pub get` (skip with `--no-pub-get`); the next build, test run and architecture check are slower once. The commit guard's verified state lives in `.git` and survives. Exit 1 if a removal failed, 2 on usage errors. |
| `./scripts/frive.sh [scene...]` | **Rebuild Rive Assets**: regenerates the RML sources and rebuilds every `.riv` in `assets/rive/` deterministically (fixed seeds/ids). Fails on build warnings, size budgets (avatar 600 KB, scene 400 KB) or any name drifting from `rive/CONTRACT.md`. A scene argument (e.g. `campfire`) builds the avatar plus only that scene. Then runs the objective gates (`rive/tools/rive_gates.py`): per built scene `review_diorama.py --gates-only` (parallax corners and plane travel, pointer proofs, rain wet ground and seams, front-layer gates), and, with `FRIVE_GATES=all`, `motion_review.py --gates-only` (tablet and newspaper pop, hold seam and IK gates: run it after any avatar prop or gesture change); no images are written, and any `FAIL` fails the script. `FRIVE_GATES=0 ./scripts/frive.sh` skips them. Measured (M6, sequential renders): the build takes about 25 s, the scene gates about 2 min per scene (about 7 min for all four), the prop gates about 23 min more; `rive_gates.py [--props] <sceneId>` checks one scene. Requires the `rive` CLI (>= 1.7.0) and `uv`. |
| `./scripts/fphonon.sh [--check]` | **Install Phonon Voice Assets**: puts the gitignored voice weights in `assets/phonon/` (Android/Linux) and `assets/phonon_coreml/` (iOS/macOS). Downloads the pinned files from Hugging Face and checks their SHA-256; the model is gated, so accept its terms and set `HF_TOKEN` (or `hf auth login`). `PHONON_MODELS=<folder>`, or `git config phonon.models <folder>`, copies from a local folder first: the only source of the Core ML bundle, which is exported on a Mac (`docs/voice.md`). `--check` verifies the installed files and exits 1 if any is missing. Run it once per checkout before building; without it the app is text-only. |
| `./scripts/fcoverage.sh [min]` | Coverage floor — full suite with `--coverage`, scoped to `core/` + feature `domain/` layers; fails under `min` (default 75 %) |
| `./scripts/sync_skills.sh [--check] [--user]` | **Sync Skills**: Copies every file of each canonical skill in `.agents/skills` (Markdown, helper scripts, permission bits) into matching skill directories in existing `.codex/skills/` targets. A target skill directory that is a symlink into another checkout's canonical `.agents/skills/` is never written. Missing target/skill directories are skipped and extras are retained. `--check` writes nothing and exits nonzero on drift. `--user` also targets existing `~/.agents/skills/` and `~/.claude/skills/` copies; use when user-level synchronization is requested. In the template checkout, `--user` also lists the skills missing there with the command that links each one, and `--check --user` fails on them. |

The read-only scans (`fmap`, `fl10n`, `farb`, `fgen --check`, `fdead`, `fcheck`, import preview, and skill drift
check) require judgment before acting on their output. `fanal` writes a report;
`fgen`, `fstr`, `fcodegen`, import apply, skill sync, `fclean --apply`, and `frive` modify files.

`scripts/fimp.py`, `scripts/farb.py`, `scripts/fclean.py`, `scripts/fdeps.py`,
`scripts/render_feature.py`, `scripts/fwire.py`, `scripts/fdart.dart`, `scripts/fout.sh`,
`scripts/internal/` and `scripts/feature_templates/` are supporting assets used by the shell entry points.

## Coverage floor (`fcoverage.sh`)

`fcoverage.sh` measures line coverage where regressions hurt most — `lib/core/`
and every feature's `domain/` layer — and fails below the floor (default 75 %,
`FCOVERAGE_MIN=…` or first argument to override, `0` to measure only). It runs
the whole suite itself, so it is deliberately not part of `fverify.sh`; run it
when the balance of your change touches logic in the scoped layers. The floor
should be ratcheted up as the measured baseline allows — check the table it
prints before raising it.

## Development Commands

```bash
# Install dependencies and regenerate localization and Freezed/JSON code
./scripts/fcodegen.sh

# Run tests
./scripts/ftest.sh

# Run the app
flutter run

# Before finishing a change
./scripts/fverify.sh --fix
```

Resolve dependencies and regenerate localization/Freezed/JSON code above when
needed before verification. The gate checks formatting, analyzes, and runs
tests; it does not fix source or generate missing code. Any failed step exits
nonzero and must be resolved before finishing.

`fimp` edits static URI tokens in the library header, preserving comments,
strings, prefixes and combinators. It supports relative imports in both `lib/`
and `test/`, including conditional branches. Unsupported forms (such as
annotated directives or URI literals with hex/Unicode escapes) are reported
without edits. Preview is advisory; `--apply` exits nonzero when analysis fails
or a repair remains ambiguous, unresolved or unsupported. Candidate matching
uses filenames, so review every proposal before applying it.

Feature source templates live in `scripts/feature_templates/`; `fgen` renders
them with explicit values through `scripts/render_feature.py`, without shell
evaluation. Keep these assets alongside the scripts when sharing the tooling.

## Continuous Integration

`.github/workflows/ci.yml` runs `./scripts/fverify.sh` on every push to `main`
and every pull request, on macOS because the golden images are rendered there.
Run the same gate locally before finishing any change.

## Adding a New Feature

To add a new feature, use the generation script:

```bash
./scripts/fgen.sh my_new_feature                           # lean default
./scripts/fgen.sh my_new_feature --with-service            # + placeholder domain service
./scripts/fgen.sh my_new_feature --with-dto                # + transport DTO + serialization
./scripts/fgen.sh my_new_feature --with-service --with-dto # full layout
./scripts/fgen.sh myNewFeature                             # camelCase also works
```

Layout is proportional to complexity:

- **Lean default** — only what a simple feature needs: freezed domain model
  (no JSON serialization), repository interface, placeholder data source (the
  external-I/O seam; it returns the domain model directly and does NOT
  represent a real transport schema), repository implementation with typed
  results and the exception mapper, cubit depending on the repository
  interface, union state, a single screen widget, and one flow test. A reload
  keeps the loaded content on screen.
- **`--screen-only`** — a standalone page with no data (help, legal, about):
  module routes, localized screen and flow test.
- **`--with-dto`** — additionally generates the transport DTO (with JSON
  serialization), the DTO→domain conversion, and DTO mapping tests. Use it
  when a real transport representation exists (API payloads, cache schemas).
- **`--with-service`** — additionally inserts a placeholder domain service
  between the cubit and the repository (no tests: it only forwards). The placeholder must gain
  actual rules/coordination or be removed — a forwarding service is NOT
  mandatory architecture (compare `TtsQueueService`, which owns real queueing
  and playback behavior).

Generation contract:

- The script must run inside this application; the app root is resolved by
  walking up from the current directory (`pubspec.yaml` + `lib/`). There is no
  fallback project name.
- Feature names are normalized to snake_case and validated as Dart identifiers:
  empty values, path separators, `..`, punctuation, invalid starting
  characters and Dart reserved identifiers are rejected, and nothing is
  written for an invalid name.
- It refuses to run if the feature's `lib/features/<name>` or
  `test/features/<name>` directory already exists (symlinks included) — an
  existing feature is never partially overwritten.
- Files are rendered into a temporary directory and published only after
  validation. Screen localization keys are then added via `scripts/fstr.sh`
  (with a key-collision check); if that or `build_runner` fails, the published
  feature is kept, the incomplete state is reported, and the script exits
  non-zero.

`fgen` registers the feature's module in `service_locator.dart` and the router, and adds it
to the DI test, at the `// fgen:` markers. After generation, replace the placeholder data
source with real I/O and run `./scripts/fverify.sh --fix`. `./scripts/fgen.sh <name> --check`
shows what wiring a feature lacks; features written before modules existed report
`Module: … missing`, which is expected.

Features generated with the previous full layout keep working as-is; no
migration is required.

## Guardrails

- `test/architecture_test.dart` enforces the layering rules at test time (no cross-feature
  imports into internals, presentation never imports `data/`, no cubit-to-cubit fields,
  `core/` stays infrastructure-only outside the composition roots).
- `test/core/di/service_locator_test.dart` smoke-tests every DI registration.
- State idioms: union states for load-lifecycle screens (`features/home`), flat
  `copyWith` states for persistent interactive state (`features/chat`,
  `features/avatar`). See the `flutter-architecture` skill for the full rules.
