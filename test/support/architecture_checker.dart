/// Analyzer-based architecture boundary checker for the FlutterForge template.
///
/// Enforces the layering, dependency-direction, DI and stored-state rules from
/// the flutter-architecture skill with the Dart analyzer (AST + resolved types)
/// instead of regexes. The checker is independent of the filesystem/test
/// runner:
///
/// - [ArchitectureChecker.checkSources] analyzes an in-memory fixture project
///   (sources keyed by app-relative `lib/...` paths). Fixtures get a package
///   configuration derived from the hosting app so `package:` imports of the
///   app and of its real dependencies (flutter, flutter_bloc, get_it, …)
///   resolve like they would in a generated application.
/// - [ArchitectureChecker.checkDirectory] analyzes a real application `lib/`
///   directory on disk with a single analysis context.
///
/// Results are structured: [CheckerResult.violations] carries rule id, source
/// path, line and explanation per finding; [CheckerResult.errors] carries
/// checker-level failures (syntax errors, unresolved URIs, failed analysis).
/// Callers must treat a non-empty error list as a failure (fail closed): an
/// error means the gate could not evaluate the code, never that it passed.
///
/// Scope limitation (by design): only statically visible dependencies are
/// checked. Dependencies hidden behind `dynamic`, runtime service resolution
/// or callbacks are not detected — those need flow tests and review.
///
/// ## Project adaptations (yofardev_ai)
///
/// This file is the FlutterForge template checker with three documented
/// divergences required by this app's AGENTS.md conventions (AGENTS.md
/// overrides the skill defaults):
///
/// 1. **Public barrels are whole-feature APIs.** The template holds feature
///    barrels to domain-only exports (`barrel-exposes-implementation`); here
///    a feature's `<feature>.dart` barrel legitimately re-exports its
///    presentation layer (cubits, widgets — that is how Home and the
///    composition roots consume features). Barrels are therefore not treated
///    as domain-like, the `barrel-exposes-implementation` rule is removed,
///    and domain-purity re-export chains STOP at a public barrel instead of
///    descending into it: the barrel is the feature's declared API surface.
/// 2. **The app logger is allowed in domain.** Domain services log through
///    `core/utils/logger.dart` by convention; the template bans it there.
/// 3. **`lib/core/design` replaces `lib/core/theme`** as the domain-forbidden
///    theme location (this app's design layer lives in `core/design/`).
library;

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/session.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
// The persistent analysis cache (see [_persistentByteStore]) is only reachable
// through the analyzer's implementation classes; analyzer is pinned to one
// major version (packages_to_add.json), and these have been stable for years.
// ignore: implementation_imports
import 'package:analyzer/src/dart/analysis/analysis_context_collection.dart';
// ignore: implementation_imports
import 'package:analyzer/src/dart/analysis/byte_store.dart';
// ignore: implementation_imports
import 'package:analyzer/src/dart/analysis/file_byte_store.dart';

/// Package name used for fixture projects.
///
/// Deliberately NOT the `my_flutter_app` template placeholder: generated apps
/// substitute that placeholder with their real package name, and a fixture
/// package named like the host app would collide with the host's entry in the
/// fixture package configuration (duplicate package names make the analyzer's
/// URI resolution undefined).
const String fixturePackageName = 'flutterforge_arch_fixture';

/// Files allowed to *resolve* from get_it — import `package:get_it` or
/// reference the app's `getIt` variable — by exact app-relative path.
///
/// `lib/main.dart` is deliberately NOT here: bootstrap may import
/// `service_locator.dart` and call the setup function (see
/// [serviceLocatorImportAllowlist]), but it must not resolve `getIt` or
/// register dependencies.
const List<String> locatorAllowlist = <String>[
  'lib/app.dart',
  'lib/core/di/service_locator.dart',
  'lib/core/router/app_router.dart',
];

/// Files allowed to *import* `service_locator.dart`, by exact app-relative
/// path. `lib/main.dart` is included so bootstrap can call the setup
/// function; everything else (features in particular) must receive
/// dependencies through constructors instead of reaching into the DI file.
const List<String> serviceLocatorImportAllowlist = <String>[
  'lib/app.dart',
  'lib/main.dart',
  'lib/core/di/service_locator.dart',
  'lib/core/router/app_router.dart',
];

/// The app-wide DI composition root.
const String serviceLocatorPath = 'lib/core/di/service_locator.dart';

/// True for a feature's composition root, `lib/features/<f>/<f>_module.dart`.
///
/// A feature module registers that feature's dependencies on the `GetIt` it
/// receives and declares its routes. Like [serviceLocatorPath] it may import
/// `package:get_it` and register; it never imports `service_locator.dart`
/// (the locator is passed in), and other features cannot import it (only the
/// public barrel crosses feature boundaries).
bool isFeatureModule(String appRelativePath) =>
    RegExp(r'^lib/features/([^/]+)/\1_module\.dart$').hasMatch(appRelativePath);

/// Files allowed to import a feature module (`lib/features/<f>/<f>_module.dart`):
/// the app-wide composition roots that call `register<F>Feature` and spread
/// `<f>Routes`. Anything else importing a module could reach its locator.
const List<String> featureModuleImportAllowlist = <String>[
  'lib/core/di/service_locator.dart',
  'lib/core/router/app_router.dart',
];

/// App-wide state shared by several features (e.g. a wallet or session cubit
/// used by many screens). It sits above the features: it may import `core/`
/// and feature PUBLIC barrels (domain contracts) only, and only presentation
/// code, other app-state files and the composition roots may import it —
/// never domain, data or core.
const String appStatePrefix = 'lib/app_state/';

/// Non-presentation files that may import app state: the composition roots
/// that construct and provide it.
const List<String> appStateImportAllowlist = <String>[
  'lib/app.dart',
  'lib/main.dart',
  'lib/core/di/service_locator.dart',
  'lib/core/router/app_router.dart',
];

/// Files that may use get_it directly: the [locatorAllowlist] plus feature
/// modules.
bool _mayUseLocator(String appRelativePath) =>
    locatorAllowlist.contains(appRelativePath) ||
    isFeatureModule(appRelativePath);

/// Files that may register dependencies.
bool _mayRegister(String appRelativePath) =>
    appRelativePath == serviceLocatorPath || isFeatureModule(appRelativePath);

/// App paths a domain file must never depend on. The design layer replaces
/// the template's `lib/core/theme` (project adaptation 3).
const List<String> domainForbiddenAppPrefixes = <String>[
  'lib/core/l10n',
  'lib/core/router',
  'lib/core/di',
  'lib/core/design',
];

/// A single enforced-rule violation.
final class ArchitectureViolation {
  ArchitectureViolation({
    required this.ruleId,
    required this.path,
    required this.line,
    required this.explanation,
  });

  /// Stable identifier of the violated rule, e.g. `inward-dependency`.
  final String ruleId;

  /// App-relative, slash-normalized path of the offending file (`lib/...`).
  final String path;

  /// One-based line of the offending construct.
  final int line;

  /// Human-readable explanation of the violation.
  final String explanation;

  @override
  String toString() => '$ruleId: $path:$line — $explanation';
}

/// A checker-level failure: the code could not be analyzed and the gate must
/// fail closed rather than pass silently.
final class CheckerError {
  CheckerError({required this.path, required this.message});

  /// App-relative path of the file the failure relates to.
  final String path;

  /// Actionable description of the failure.
  final String message;

  @override
  String toString() => 'checker-error: $path — $message';
}

/// Aggregated outcome of one checker run.
final class CheckerResult {
  CheckerResult({required this.violations, required this.errors});

  final List<ArchitectureViolation> violations;
  final List<CheckerError> errors;

  /// True only when no violations were found AND the sources were fully
  /// analyzable. Always assert on this, not on `violations.isEmpty`.
  bool get isClean => violations.isEmpty && errors.isEmpty;
}

/// Analyzer-based architecture checker entry points.
abstract final class ArchitectureChecker {
  /// Analyzes an in-memory fixture app. [sources] maps app-relative paths
  /// (`lib/**.dart`) to file contents. The fixture gets a package
  /// configuration merging the hosting app's resolved packages (so flutter,
  /// flutter_bloc, get_it, fpdart, … resolve) with the fixture itself as
  /// [packageName].
  static Future<CheckerResult> checkSources(
    Map<String, String> sources, {
    String packageName = fixturePackageName,
  }) async {
    final _TempDirProject project = _TempDirProject(sources, packageName);
    return project.run();
  }

  /// Analyzes the real application rooted at [appRoot] (defaults to the
  /// current directory). Only `lib/` is checked, per the generated-file
  /// policy. One analysis context is created for the whole directory.
  static Future<CheckerResult> checkDirectory({String? appRoot}) async {
    final String root = _normalizePath(appRoot ?? Directory.current.path);
    final String libRoot = '$root/lib';
    final Directory libDir = Directory(libRoot);
    if (!libDir.existsSync()) {
      return CheckerResult(
        violations: const <ArchitectureViolation>[],
        errors: <CheckerError>[
          CheckerError(path: libRoot, message: 'lib/ directory not found'),
        ],
      );
    }

    final List<String> files = <String>[];
    for (final FileSystemEntity entity in libDir.listSync(recursive: true)) {
      if (entity is File && entity.path.endsWith('.dart')) {
        files.add(_normalizePath(entity.path));
      }
    }
    files.sort();

    final _AnalyzerRun run = _AnalyzerRun();
    await run.analyze(
      rootPath: libRoot,
      files: files,
      packageName: _packageNameFromPubspec(root),
    );
    return run.result;
  }
}

// ---------------------------------------------------------------------------
// Internal runner — one analysis context per project, shared rule engine
// ---------------------------------------------------------------------------

/// One analysis pass over a set of files sharing a single analysis context.
class _AnalyzerRun {
  final List<ArchitectureViolation> violations = <ArchitectureViolation>[];
  final List<CheckerError> errors = <CheckerError>[];
  final Map<String, ResolvedUnitResult> _resolved =
      <String, ResolvedUnitResult>{};

  /// Feature dependency graph: feature → (feature → first directive that
  /// created the edge). Populated from statically visible cross-feature
  /// imports/exports/parts, including every conditional branch.
  final Map<String, Map<String, _FeatureEdge>> _featureGraph =
      <String, Map<String, _FeatureEdge>>{};

  /// `part-location` findings already reported, keyed `library|part`, so the
  /// library-side `part` and the part-side `part of` report a pair once.
  final Set<String> _reportedPartLocations = <String>{};

  late final String rootPath;
  late final String packageName;
  late final AnalysisSession _session;

  CheckerResult get result =>
      CheckerResult(violations: violations, errors: errors);

  Future<void> analyze({
    required String rootPath,
    required List<String> files,
    required String packageName,
  }) async {
    this.rootPath = rootPath;
    this.packageName = packageName;

    final List<String> checkable = <String>[
      for (final String path in files)
        if (!_isGeneratedFile(path)) path,
    ];
    if (checkable.isEmpty) {
      errors.add(
        CheckerError(path: rootPath, message: 'No dart files found to check.'),
      );
      return;
    }

    final AnalysisContextCollection collection = AnalysisContextCollectionImpl(
      includedPaths: <String>[rootPath],
      sdkPath: _dartSdkPath(),
      byteStore: _persistentByteStore(),
    );
    try {
      final AnalysisSession session = collection
          .contextFor(rootPath)
          .currentSession;
      _session = session;
      for (final String path in checkable) {
        final SomeResolvedUnitResult someResult = await session.getResolvedUnit(
          path,
        );
        if (someResult is! ResolvedUnitResult) {
          errors.add(
            CheckerError(
              path: _relative(path),
              message: 'Analysis returned no resolved unit for this file.',
            ),
          );
          continue;
        }
        _resolved[path] = someResult;

        // Fail closed on anything the analyzer could not resolve: syntax
        // errors and unresolved URIs would silently void the rules.
        for (final Diagnostic diagnostic in someResult.diagnostics) {
          if (diagnostic.severity != Severity.error) {
            continue;
          }
          errors.add(
            CheckerError(
              path: _relative(path),
              message:
                  '${diagnostic.diagnosticCode.lowerCaseName} at line '
                  '${_lineOf(someResult, diagnostic.offset)}: '
                  '${diagnostic.problemMessage.messageText(includeUrl: false)}',
            ),
          );
        }
      }

      // Rule evaluation runs even for files with errors (more findings is
      // better), but the caller must still fail on errors.
      // Traversal may resolve generated libraries on demand. Their own
      // declarations remain exempt; only the original handwritten set is run.
      for (final String path in List<String>.of(_resolved.keys)) {
        await _checkFile(path);
      }

      // Whole-graph rules run once every file has been seen.
      _detectFeatureCycles();
    } finally {
      await collection.dispose();
    }
  }

  void _recordFeatureEdge(
    String fromFeature,
    String toFeature,
    String importerPath,
    int line,
  ) {
    final Map<String, _FeatureEdge> outgoing = _featureGraph.putIfAbsent(
      fromFeature,
      () => <String, _FeatureEdge>{},
    );
    outgoing.putIfAbsent(
      toFeature,
      () => _FeatureEdge(path: importerPath, line: line),
    );
  }

  /// Feature-cycle detection: features are graph nodes; statically visible
  /// cross-feature imports/exports/parts (including every conditional branch)
  /// are edges. A strongly connected component with more than one feature is
  /// a cycle — public-barrel access does not conceal it. Findings are
  /// deterministic (sorted nodes, smallest-first cycle) and deduplicated by
  /// edge, so repeated imports never produce duplicate diagnostics.
  void _detectFeatureCycles() {
    final List<String> nodes = _featureGraph.keys.toList()..sort();
    final Map<String, int> index = <String, int>{};
    final Map<String, int> low = <String, int>{};
    final List<String> stack = <String>[];
    final Set<String> onStack = <String>{};
    final List<List<String>> components = <List<String>>[];
    int counter = 0;

    void strongConnect(String node) {
      index[node] = counter;
      low[node] = counter;
      counter++;
      stack.add(node);
      onStack.add(node);
      final List<String> successors =
          (_featureGraph[node] ?? const <String, _FeatureEdge>{}).keys.toList()
            ..sort();
      for (final String successor in successors) {
        if (!index.containsKey(successor)) {
          strongConnect(successor);
          low[node] = low[node]! < low[successor]!
              ? low[node]!
              : low[successor]!;
        } else if (onStack.contains(successor)) {
          low[node] = low[node]! < index[successor]!
              ? low[node]!
              : index[successor]!;
        }
      }
      if (low[node] == index[node]) {
        final List<String> component = <String>[];
        while (true) {
          final String member = stack.removeLast();
          onStack.remove(member);
          component.add(member);
          if (member == node) {
            break;
          }
        }
        components.add(component);
      }
    }

    for (final String node in nodes) {
      if (!index.containsKey(node)) {
        strongConnect(node);
      }
    }

    for (final List<String> component in components) {
      if (component.length < 2) {
        continue; // single-feature components cannot be a cycle
      }
      component.sort();
      final List<String> cycle = _deterministicCycle(component);
      final _FeatureEdge? firstHop = _featureGraph[cycle.first]?[cycle[1]];
      violations.add(
        ArchitectureViolation(
          ruleId: 'feature-dependency-cycle',
          path: firstHop?.path ?? _relative(rootPath),
          line: firstHop?.line ?? 1,
          explanation:
              'features form a dependency cycle: ${cycle.join(' → ')} '
              '(strongly connected features: ${component.join(', ')}) — '
              'public-barrel access remains subject to acyclic feature '
              'dependencies',
        ),
      );
    }
  }

  /// A deterministic simple cycle through [component]: smallest-first DFS
  /// from the alphabetically first feature, always taking the smallest
  /// successor within the component. The component is strongly connected,
  /// so a cycle back to the start exists.
  List<String> _deterministicCycle(List<String> component) {
    final Set<String> members = component.toSet();
    final String start = component.first;
    final List<String> path = <String>[start];
    final Set<String> visited = <String>{start};

    bool walk(String node) {
      final List<String> successors =
          (_featureGraph[node] ?? const <String, _FeatureEdge>{}).keys.toList()
            ..sort();
      for (final String successor in successors) {
        if (successor == start && path.length >= 2) {
          path.add(start);
          return true;
        }
        if (members.contains(successor) && !visited.contains(successor)) {
          visited.add(successor);
          path.add(successor);
          if (walk(successor)) {
            return true;
          }
          path.removeLast();
          visited.remove(successor);
        }
      }
      return false;
    }

    if (!walk(start)) {
      path.add(start); // unreachable for a genuine SCC; keeps reporting valid
    }
    return path;
  }

  Future<void> _checkFile(String path) async {
    final ResolvedUnitResult result = _resolved[path]!;
    final _FileClassification importer = _classifyFile(_relative(path));

    // Rule: every handwritten file under lib/features/ has a role. A file
    // outside a feature's barrel, module and data/domain/presentation layers
    // would have no layer rules, so one re-export through it could launder any
    // dependency.
    final String? unclassified = _unclassifiedFeatureFileReason(importer);
    if (unclassified != null) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'unclassified-location',
          path: importer.path,
          line: 1,
          explanation: unclassified,
        ),
      );
    }

    _rejectFileUris(path, result);

    // Directive checks: import/export/part (incl. conditional
    // configurations). `part`/`part of` are dependencies like any import —
    // the included file participates in this library's layer.
    for (final Directive directive in result.unit.directives) {
      if (directive is ImportDirective) {
        _checkDirective(importer, path, directive);
        if (importer.isDomainLike) {
          await _checkDomainImportChain(path, directive);
        }
      } else if (directive is ExportDirective) {
        _checkDirective(importer, path, directive);
        if (importer.isDomainLike) {
          await _checkDomainImportChain(path, directive);
        }
      } else if (directive is PartDirective) {
        _checkDirective(importer, path, directive);
      } else if (directive is PartOfDirective) {
        // Reverse direction: the library named by `part of` includes this
        // part file, so the layering rules are evaluated from the library's
        // side (e.g. a data file that is `part of` a domain library is a
        // domain→data dependency of that library).
        _checkPartOf(path, directive);
      }
    }

    // Usage checks via the resolved AST.
    result.unit.accept(_RuleVisitor(this, path, importer));
  }

  void _checkDirective(
    _FileClassification importer,
    String importerPath,
    UriBasedDirective directive,
  ) {
    final int line = _lineOf(_resolved[importerPath]!, directive.offset);
    for (final String uri in _directiveUris(directive)) {
      final String? targetPath = _resolveTarget(importerPath, uri);
      if (targetPath == null) {
        // External dependency — only `package:get_it` and, in domain, Flutter
        // UI libraries are restricted.
        if (uri.startsWith('package:get_it/') &&
            !_mayUseLocator(importer.path)) {
          violations.add(
            ArchitectureViolation(
              ruleId: 'locator-access',
              path: importer.path,
              line: line,
              explanation:
                  'imports $uri — get_it is owned by $serviceLocatorPath and '
                  'feature modules (<f>/<f>_module.dart); feature classes '
                  'receive dependencies through constructors',
            ),
          );
        }
        if (importer.isDomainLike && _isFlutterUiImport(uri)) {
          violations.add(
            ArchitectureViolation(
              ruleId: 'domain-purity',
              path: importer.path,
              line: line,
              explanation:
                  'domain depends on Flutter UI/state library $uri — keep '
                  'domain free of UI, dart:ui, flutter_bloc/bloc and '
                  'go_router (package:flutter/foundation.dart excepted)',
            ),
          );
        }
        continue;
      }
      _checkDependency(importer, line, uri, targetPath);
      if (directive is PartDirective) {
        _checkPartLocation(
          library: importer,
          part: _classifyFile(_relative(targetPath)),
          line: line,
        );
      }
    }
  }

  /// Rule `part-location`: a `part` file must live in the same feature and
  /// layer as the library that includes it. A part is compiled into its
  /// library, so a part in another layer or feature would carry that
  /// library's code (and imports) outside the layer rules that apply to its
  /// own path.
  void _checkPartLocation({
    required _FileClassification library,
    required _FileClassification part,
    required int line,
  }) {
    if (library.feature == part.feature &&
        library.layer == part.layer &&
        library.isPublicBarrel == part.isPublicBarrel &&
        library.isCoreLike == part.isCoreLike) {
      return;
    }
    if (!_reportedPartLocations.add('${library.path}|${part.path}')) {
      return;
    }
    violations.add(
      ArchitectureViolation(
        ruleId: 'part-location',
        path: library.path,
        line: line,
        explanation:
            '${library.path} includes part ${part.path} from another '
            'feature or layer — a part file must live in the same feature '
            'and layer as its library',
      ),
    );
  }

  /// Fails closed on `file:` URIs: an absolute file URI is not resolved
  /// against the app tree, so it would bypass every layer rule. Reported as a
  /// checker error (never a silent pass).
  void _rejectFileUris(String path, ResolvedUnitResult result) {
    for (final Directive directive in result.unit.directives) {
      final List<String> uris = <String>[
        if (directive is UriBasedDirective) ..._directiveUris(directive),
        if (directive is PartOfDirective && directive.uri?.stringValue != null)
          directive.uri!.stringValue!,
      ];
      for (final String uri in uris) {
        final Uri? parsed = Uri.tryParse(uri);
        if (parsed != null && parsed.scheme == 'file') {
          errors.add(
            CheckerError(
              path: _relative(path),
              message:
                  "line ${_lineOf(result, directive.offset)}: 'file:' URI "
                  "'$uri' cannot be checked — use a relative or package: URI "
                  'so the layer rules can see the dependency',
            ),
          );
        }
      }
    }
  }

  /// Evaluates every per-dependency rule for one resolved `import`/`export`/
  /// `part`/`part of` relationship from [importer] to [targetPath].
  void _checkDependency(
    _FileClassification importer,
    int line,
    String uri,
    String targetPath,
  ) {
    final _FileClassification target = _classifyFile(_relative(targetPath));

    // Rule: locator access — importing the DI composition root is reserved
    // for the composition roots and bootstrap. This catches relative- and
    // package-syntax imports of `service_locator.dart` from features and
    // other files, independent of how the file's symbols are then used.
    if (_relative(targetPath) == serviceLocatorPath &&
        !serviceLocatorImportAllowlist.contains(importer.path)) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'locator-access',
          path: importer.path,
          line: line,
          explanation:
              'imports $serviceLocatorPath — the service locator is only '
              'imported by ${serviceLocatorImportAllowlist.join(', ')}; '
              'features receive dependencies through constructors',
        ),
      );
    }

    // Rule: app state (lib/app_state/) sits above the features. It reads
    // features through their public barrels only, and only presentation code,
    // other app state and the composition roots may depend on it.
    if (target.isAppState &&
        !importer.isAppState &&
        importer.layer != _Layer.presentation &&
        !isFeatureModule(importer.path) &&
        !appStateImportAllowlist.contains(importer.path)) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'app-state-access',
          path: importer.path,
          line: line,
          explanation:
              'imports app state ${_relative(targetPath)} — only presentation '
              'code, lib/app_state/ and the composition roots may depend on '
              'app-wide state; domain, data and core never do',
        ),
      );
    }
    if (importer.isAppState && target.feature != null) {
      final String publicBarrel =
          'lib/features/${target.feature}/${target.feature}.dart';
      if (_relative(targetPath) != publicBarrel) {
        violations.add(
          ArchitectureViolation(
            ruleId: 'app-state-imports-internals',
            path: importer.path,
            line: line,
            explanation:
                'app state imports ${_relative(targetPath)} — it may read a '
                'feature only through its public barrel $publicBarrel',
          ),
        );
      }
    }

    // Rule: feature modules are imported only by the app-wide composition
    // roots. (Another feature importing a module is already reported as
    // cross-feature-internals.)
    if (isFeatureModule(_relative(targetPath)) &&
        !featureModuleImportAllowlist.contains(importer.path) &&
        (importer.feature == null || importer.feature == target.feature)) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'module-import',
          path: importer.path,
          line: line,
          explanation:
              'imports feature module ${_relative(targetPath)} — modules are '
              'imported only by ${featureModuleImportAllowlist.join(' and ')}; '
              'feature code receives dependencies through constructors',
        ),
      );
    }

    // Rule: inward dependencies (domain files; barrels are whole-feature
    // APIs here — project adaptation 1).
    if (importer.isDomainLike &&
        (target.layer == _Layer.data || target.layer == _Layer.presentation)) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'inward-dependency',
          path: importer.path,
          line: line,
          explanation:
              'domain imports ${target.layer.name} file ${_relative(targetPath)}',
        ),
      );
    }
    if (importer.layer == _Layer.data && target.layer == _Layer.presentation) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'inward-dependency',
          path: importer.path,
          line: line,
          explanation:
              'data imports presentation file ${_relative(targetPath)}',
        ),
      );
    }
    if (importer.layer == _Layer.presentation && target.layer == _Layer.data) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'inward-dependency',
          path: importer.path,
          line: line,
          explanation:
              'presentation imports data file ${_relative(targetPath)}',
        ),
      );
    }

    // Rule: domain purity (domain files).
    if (importer.isDomainLike &&
        _isDomainForbiddenAppPath(_relative(targetPath))) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'domain-purity',
          path: importer.path,
          line: line,
          explanation:
              'domain depends on ${_relative(targetPath)} — l10n, router, DI '
              'and the design layer are not domain dependencies',
        ),
      );
    }

    // Rule: cross-feature access.
    if (importer.feature != null && target.feature != null) {
      if (importer.feature != target.feature) {
        _recordFeatureEdge(
          importer.feature!,
          target.feature!,
          importer.path,
          line,
        );
        final String publicBarrel =
            'lib/features/${target.feature}/${target.feature}.dart';
        if (_relative(targetPath) != publicBarrel) {
          violations.add(
            ArchitectureViolation(
              ruleId: 'cross-feature-internals',
              path: importer.path,
              line: line,
              explanation:
                  'cross-feature import of ${_relative(targetPath)} — only '
                  'the public barrel $publicBarrel may be imported',
            ),
          );
        }
      }
    }

    // Rule: infrastructure (core and root-level non-composition files).
    if (importer.isCoreLike &&
        target.feature != null &&
        !locatorAllowlist.contains(importer.path)) {
      violations.add(
        ArchitectureViolation(
          ruleId: 'core-imports-feature',
          path: importer.path,
          line: line,
          explanation:
              'core imports feature internals ${_relative(targetPath)} '
              'outside the designated composition roots',
        ),
      );
    }
  }

  /// Domain purity through re-export chains: a domain file that imports a
  /// local library which — transitively, through ANY conditional export
  /// branch — re-exports a forbidden dependency violates domain-purity, even
  /// when a `show` clause narrows the symbols. The reported explanation
  /// carries the full chain, e.g.
  /// `domain/model.dart → core/shared.dart → package:flutter/material.dart`.
  ///
  /// Scoped by design to app-local re-export chains ending in KNOWN
  /// forbidden targets (Flutter UI libraries and forbidden app files);
  /// third-party package internals are not audited exhaustively.
  ///
  /// Project adaptation 1: the chain STOPS at a public feature barrel
  /// (`lib/features/<f>/<f>.dart`) without reporting — the barrel is the
  /// feature's whole-feature public API here, so what it re-exports is the
  /// owning feature's concern, not the importer's.
  Future<void> _checkDomainImportChain(
    String importerPath,
    UriBasedDirective directive,
  ) async {
    final int line = _lineOf(_resolved[importerPath]!, directive.offset);
    final List<List<String>> toVisit = <List<String>>[];
    for (final String uri in _directiveUris(directive)) {
      final String? target = _resolveTarget(importerPath, uri);
      if (target != null) {
        toVisit.add(<String>[target]);
      }
    }
    final Set<String> visited = <String>{};
    while (toVisit.isNotEmpty) {
      final List<String> chain = toVisit.removeLast();
      final String current = chain.last;
      if (!visited.add(current)) {
        continue; // cyclic pure exports terminate here
      }
      if (_classifyFile(_relative(current)).isPublicBarrel) {
        continue; // public barrel = API boundary (project adaptation 1)
      }
      final ResolvedUnitResult? unitResult = await _unitForTraversal(current);
      if (unitResult == null) {
        continue; // _unitForTraversal records resolution errors (fail closed).
      }
      for (final Directive nested in unitResult.unit.directives) {
        if (nested is! ExportDirective && nested is! PartDirective) {
          continue;
        }
        for (final String uri in _directiveUris(nested as UriBasedDirective)) {
          final String? next = _resolveTarget(current, uri);
          if (next != null) {
            final _FileClassification target = _classifyFile(_relative(next));
            if (_isDomainForbiddenAppPath(target.path) ||
                target.layer == _Layer.data ||
                target.layer == _Layer.presentation) {
              _reportChainViolation(importerPath, line, <String>[
                ...chain.map(_relative),
                _relative(next),
              ]);
            } else {
              toVisit.add(<String>[...chain, next]);
            }
          } else if (_isFlutterUiImport(uri)) {
            _reportChainViolation(importerPath, line, <String>[
              ...chain.map(_relative),
              uri,
            ]);
          }
        }
      }
    }
  }

  /// Generated files are exempt from standalone declaration rules, but cannot
  /// conceal a dependency reached from a handwritten domain/public barrel.
  /// Resolve reached units (including unselected conditional branches) on
  /// demand and cache them for the rest of this analysis pass.
  Future<ResolvedUnitResult?> _unitForTraversal(String path) async {
    final ResolvedUnitResult? cached = _resolved[path];
    if (cached != null) {
      return cached;
    }
    final SomeResolvedUnitResult result = await _session.getResolvedUnit(path);
    if (result is! ResolvedUnitResult) {
      errors.add(
        CheckerError(
          path: _relative(path),
          message:
              'Could not resolve a library reached through an export chain.',
        ),
      );
      return null;
    }
    _resolved[path] = result;
    _rejectFileUris(path, result);
    for (final Diagnostic diagnostic in result.diagnostics) {
      if (diagnostic.severity == Severity.error) {
        errors.add(
          CheckerError(
            path: _relative(path),
            message:
                '${diagnostic.diagnosticCode.lowerCaseName} at line '
                '${_lineOf(result, diagnostic.offset)}: '
                '${diagnostic.problemMessage.messageText(includeUrl: false)}',
          ),
        );
      }
    }
    return result;
  }

  void _reportChainViolation(
    String importerPath,
    int line,
    List<String> chain,
  ) {
    violations.add(
      ArchitectureViolation(
        ruleId: 'domain-purity',
        path: _relative(importerPath),
        line: line,
        explanation:
            'domain depends on ${chain.last} through a re-export chain '
            '(${chain.join(' → ')}) — importing a barrel that re-exports a '
            'forbidden dependency is forbidden, even behind a show clause',
      ),
    );
  }

  /// `part of` with a file URI: the named library includes this part file, so
  /// the layering rules are evaluated with the LIBRARY as the importer and
  /// the PART FILE as the target (e.g. a data-layer part of a domain library
  /// is a domain→data dependency of that library, reported even when the
  /// library's own `part` directive was never seen — generated libraries,
  /// excluded files).
  void _checkPartOf(String partPath, PartOfDirective directive) {
    final String? uri = directive.uri?.stringValue;
    // `part of some.library.name;` carries no file URI to resolve.
    if (uri == null) {
      return;
    }
    final String? libraryPath = _resolveTarget(partPath, uri);
    if (libraryPath == null) {
      return;
    }
    final _FileClassification library = _classifyFile(_relative(libraryPath));
    final int line = _lineOf(_resolved[partPath]!, directive.offset);
    _checkDependency(library, line, uri, partPath);
    _checkPartLocation(
      library: library,
      part: _classifyFile(_relative(partPath)),
      line: line,
    );
  }

  /// The base URI of [directive] plus the URI of every conditional
  /// configuration branch — each branch is a real dependency on some platform.
  List<String> _directiveUris(UriBasedDirective directive) => <String>[
    if (directive.uri.stringValue != null) directive.uri.stringValue!,
    for (final Configuration configuration
        in directive is NamespaceDirective
            ? directive.configurations
            : const <Configuration>[])
      if (configuration.uri.stringValue != null) configuration.uri.stringValue!,
  ];

  // -- helpers --------------------------------------------------------------

  /// App-relative path (`lib/...`) — violations and errors always report
  /// paths as they appear in the app, not as analyzed-directory paths.
  String _relative(String absolutePath) {
    final String normalized = _normalizePath(absolutePath);
    final String root = _normalizePath(rootPath);
    final String relative = normalized.startsWith('$root/')
        ? normalized.substring(root.length + 1)
        : normalized;
    return root.endsWith('/lib') ? 'lib/$relative' : relative;
  }

  int _lineOf(ResolvedUnitResult result, int offset) =>
      result.lineInfo.getLocation(offset).lineNumber;

  /// Resolves an import/export/part URI to an app file path (absolute), or
  /// `null` when it is external. Handles relative URIs (including `../`,
  /// `./`, redundant separators) and same-package `package:` URIs; both are
  /// segment-normalized (`.`, `..` and empty segments collapsed) BEFORE any
  /// layer classification, so `package:p/features/x/domain/../data/a.dart`
  /// cannot masquerade as a domain path. Returns `null` for `dart:` and
  /// third-party packages.
  String? _resolveTarget(String importerAbsPath, String uri) {
    if (uri.isEmpty || uri.startsWith('dart:')) {
      return null;
    }
    // Any other scheme (`file:` is rejected as a checker error by
    // [_rejectFileUris]; `http:` etc. cannot be app files) is external.
    final Uri? parsed = Uri.tryParse(uri);
    if (parsed != null && parsed.hasScheme && parsed.scheme != 'package') {
      return null;
    }
    String resolved;
    if (uri.startsWith('package:')) {
      final int slash = uri.indexOf('/');
      if (slash < 0) {
        return null;
      }
      final String pkg = uri.substring('package:'.length, slash);
      if (pkg != packageName) {
        return null;
      }
      resolved =
          '$rootPath/${_normalizeSegments(uri.substring(slash + 1).split('/'))}';
    } else {
      final List<String> dir = _normalizePath(importerAbsPath).split('/')
        ..removeLast();
      resolved = _normalizeSegments(<String>[...dir, ...uri.split('/')]);
    }
    resolved = _normalizePath(resolved);
    final String root = _normalizePath(rootPath);
    return resolved.startsWith('$root/') ? resolved : null;
  }
}

/// Finds identifiers under an expression that the locator-access rule reports.
class _LocatorReferenceFinder extends RecursiveAstVisitor<void> {
  _LocatorReferenceFinder(this._visitor);

  final _RuleVisitor _visitor;
  bool found = false;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final Element? element = node.element;
    if (element != null &&
        (_visitor._isGetItElement(element) ||
            _visitor._isDiFileVariableElement(element))) {
      found = true;
    }
    super.visitSimpleIdentifier(node);
  }
}

/// AST visitor enforcing usage rules (locator access, registration ownership,
/// stored cubit/bloc fields).
class _RuleVisitor extends RecursiveAstVisitor<void> {
  _RuleVisitor(this._run, this._path, this._importer);

  final _AnalyzerRun _run;
  final String _path;
  final _FileClassification _importer;

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final Element? element = node.element;
    if (element != null &&
        !_mayUseLocator(_importer.path) &&
        !_isReportedLocatorMethodName(node)) {
      final bool isGetItReference =
          _isGetItElement(element) || _isDiFileVariableElement(element);
      if (isGetItReference) {
        _run.violations.add(
          ArchitectureViolation(
            ruleId: 'locator-access',
            path: _importer.path,
            line: _line(node),
            explanation:
                "references the service locator ('${node.token.lexeme}') — "
                'resolution is limited to ${locatorAllowlist.join(', ')} and '
                'feature modules; feature classes use constructor injection',
          ),
        );
      }
    }
    super.visitSimpleIdentifier(node);
  }

  /// True for the method-name identifier of an invocation such as
  /// `getIt.registerFactory(...)` whose target already references the locator
  /// (and is reported on its own) — the method name is not a second finding.
  bool _isReportedLocatorMethodName(SimpleIdentifier node) {
    final AstNode? parent = node.parent;
    if (parent is! MethodInvocation ||
        parent.methodName != node ||
        parent.target == null) {
      return false;
    }
    final _LocatorReferenceFinder finder = _LocatorReferenceFinder(this);
    parent.target!.accept(finder);
    return finder.found;
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final Identifier methodName = node.methodName;
    final Element? element = methodName.element;
    if (element != null &&
        (element.name?.startsWith('register') ?? false) &&
        _isGetItElement(element) &&
        !_mayRegister(_importer.path)) {
      _run.violations.add(
        ArchitectureViolation(
          ruleId: 'registration-outside-di',
          path: _importer.path,
          line: _line(node),
          explanation:
              "registers a dependency ('${methodName.name}') outside "
              '$serviceLocatorPath and feature modules '
              '(lib/features/<f>/<f>_module.dart)',
        ),
      );
    }
    _checkCubitLifetime(node);
    super.visitMethodInvocation(node);
  }

  static const Set<String> _cubitRegistrationAllowlist = <String>{
    'registerFactory',
    'registerFactoryParam',
    'registerFactoryAsync',
    'registerFactoryParamAsync',
  };

  /// `cubit-lifetime`: a route Cubit/Bloc is closed with its route, so any
  /// `GetIt.register*` other than the factory family would hand the next visit
  /// a closed instance. An allowlist on purpose. Cubits declared under
  /// [appStatePrefix] (app-wide state) may live for the whole app.
  void _checkCubitLifetime(MethodInvocation node) {
    final Element? element = node.methodName.element;
    final String name = node.methodName.name;
    if (element == null ||
        !name.startsWith('register') ||
        !_isGetItElement(element) ||
        _cubitRegistrationAllowlist.contains(name)) {
      return;
    }
    final InterfaceType? registered = _registeredType(node);
    if (registered == null || !_isBlocBaseInterface(registered)) {
      return;
    }
    if (_isDeclaredInAppState(registered.element)) {
      return;
    }
    _run.violations.add(
      ArchitectureViolation(
        ruleId: 'cubit-lifetime',
        path: _importer.path,
        line: _line(node),
        explanation:
            "registers the Cubit/Bloc '${registered.getDisplayString()}' with "
            "'$name' — Route Cubits are closed with their route: register "
            'them with registerFactory so each route gets a fresh instance. '
            'A Cubit that must live for the whole app belongs in '
            '$appStatePrefix.',
      ),
    );
  }

  /// The registered type: the explicit or inferred type argument; failing
  /// that, the static type of the instance argument or the return type of the
  /// factory argument (futures unwrapped).
  InterfaceType? _registeredType(MethodInvocation node) {
    final List<DartType>? typeArguments = node.typeArgumentTypes;
    if (typeArguments != null && typeArguments.isNotEmpty) {
      final DartType first = typeArguments.first;
      if (first is InterfaceType) {
        return first;
      }
    }
    for (final Object argument in node.argumentList.arguments) {
      // Positional arguments are expressions; named ones are a separate node.
      if (argument is! Expression) {
        continue;
      }
      DartType? type = argument.staticType;
      if (type is FunctionType) {
        type = type.returnType;
      }
      if (type is InterfaceType &&
          (type.isDartAsyncFuture || type.isDartAsyncFutureOr) &&
          type.typeArguments.isNotEmpty) {
        type = type.typeArguments.first;
      }
      return type is InterfaceType ? type : null;
    }
    return null;
  }

  bool _isBlocBaseInterface(InterfaceType type) {
    if (_isBlocFamilyElement(type.element)) {
      return true;
    }
    return type.allSupertypes.any(
      (InterfaceType supertype) => _isBlocFamilyElement(supertype.element),
    );
  }

  bool _isDeclaredInAppState(InterfaceElement element) {
    final String identifier = element.library.identifier;
    if (identifier.startsWith('package:')) {
      return identifier.startsWith(
        'package:${_run.packageName}/${appStatePrefix.substring('lib/'.length)}',
      );
    }
    return _normalizePath(identifier).contains('/$appStatePrefix');
  }

  @override
  void visitFieldDeclaration(FieldDeclaration node) {
    // Widgets and their State objects receive a cubit (or a cubit factory)
    // through their constructor and wrap it in BlocProvider.value — the
    // dialog/pushed-screen pattern — so they may store one.
    if (!_isInWidgetOrState(node)) {
      _checkStoredCubit(node.fields);
    }
    super.visitFieldDeclaration(node);
  }

  /// `class A(final XCubit cubit)`: a declaring parameter of a primary
  /// constructor is a field, but no [FieldDeclaration] exists for it. An
  /// extension type is only a view of the value it wraps, not a holder.
  @override
  void visitPrimaryConstructorDeclaration(PrimaryConstructorDeclaration node) {
    if (node.parent is! ExtensionTypeDeclaration && !_isInWidgetOrState(node)) {
      for (final FormalParameter parameter
          in node.formalParameters.parameters) {
        final FormalParameterElement? element =
            parameter.declaredFragment?.element;
        if (element is FieldFormalParameterElement &&
            element.isDeclaring &&
            _isCubitType(element.type, <DartType>{})) {
          _reportStoredCubit(
            parameter,
            parameter.name?.lexeme ?? '?',
            element.type,
            'field',
          );
        }
      }
    }
    super.visitPrimaryConstructorDeclaration(node);
  }

  @override
  void visitTopLevelVariableDeclaration(TopLevelVariableDeclaration node) {
    _checkStoredCubit(node.variables);
    super.visitTopLevelVariableDeclaration(node);
  }

  /// A `@freezed` class keeps its fields in the excluded `*.freezed.dart`, so
  /// the handwritten redirecting factory constructor's parameters are the
  /// stored state: a cubit-typed parameter there is a stored cubit.
  @override
  void visitClassDeclaration(ClassDeclaration node) {
    final ClassBody body = node.body;
    if (body is BlockClassBody && _isFreezedClass(node)) {
      for (final ClassMember member in body.members) {
        if (member is! ConstructorDeclaration ||
            member.factoryKeyword == null ||
            member.redirectedConstructor == null) {
          continue;
        }
        for (final FormalParameter parameter in member.parameters.parameters) {
          final DartType? type = parameter.declaredFragment?.element.type;
          if (type != null && _isCubitType(type, <DartType>{})) {
            _reportStoredCubit(
              parameter,
              parameter.name?.lexeme ?? '?',
              type,
              'freezed factory parameter',
            );
          }
        }
      }
    }
    super.visitClassDeclaration(node);
  }

  bool _isFreezedClass(ClassDeclaration node) {
    for (final Annotation annotation in node.metadata) {
      final Element? element = annotation.element;
      final String? name = element is ConstructorElement
          ? element.enclosingElement.name
          : element?.name;
      if ((name == 'freezed' || name == 'Freezed') &&
          (element?.library?.identifier.startsWith(
                'package:freezed_annotation/',
              ) ??
              false)) {
        return true;
      }
    }
    return false;
  }

  /// True when [member] belongs to a class extending a Flutter `Widget` or
  /// `State` (any subtype), or to a mixin declared `on` one: its fields end up
  /// in that widget or State.
  bool _isInWidgetOrState(AstNode member) {
    final AstNode? declaration = member.thisOrAncestorMatching(
      (AstNode node) => node is ClassDeclaration || node is MixinDeclaration,
    );
    final InterfaceElement? element = switch (declaration) {
      ClassDeclaration() => declaration.declaredFragment?.element,
      MixinDeclaration() => declaration.declaredFragment?.element,
      _ => null,
    };
    if (element == null) {
      return false;
    }
    for (final InterfaceType supertype in element.allSupertypes) {
      final InterfaceElement supertypeElement = supertype.element;
      if ((supertypeElement.name == 'Widget' ||
              supertypeElement.name == 'State') &&
          supertypeElement.library.identifier.startsWith('package:flutter/')) {
        return true;
      }
    }
    return false;
  }

  void _checkStoredCubit(VariableDeclarationList fields) {
    for (final VariableDeclaration variable in fields.variables) {
      final PropertyInducingElement? element =
          variable.declaredFragment?.element as PropertyInducingElement?;
      final DartType? type = element?.type;
      if (type == null) {
        continue;
      }
      if (_isCubitType(type, <DartType>{})) {
        _reportStoredCubit(variable, variable.name.lexeme, type, 'field');
      }
    }
  }

  void _reportStoredCubit(
    AstNode node,
    String name,
    DartType type,
    String what,
  ) {
    _run.violations.add(
      ArchitectureViolation(
        ruleId: 'stored-cubit',
        path: _importer.path,
        line: _line(node),
        explanation:
            "stores a Cubit/Bloc-typed dependency as $what "
            "('$name' of type ${type.getDisplayString()}) — cubits must not "
            'depend on other cubits or be stored by services; extract a '
            'domain service (only widgets and State objects may receive a '
            'cubit through their constructor)',
      ),
    );
  }

  /// True when [type] is, contains, or derives from a bloc-family type:
  /// `Cubit`, `Bloc`, `BlocBase` (so every subtype), `StateStreamable`,
  /// `StateStreamableSource` or `Emittable`. "Contains" covers type
  /// arguments (containers, generics, futures), record fields, the return
  /// type of a function type (a stored cubit factory) and the erasure of an
  /// extension type. Type aliases are already resolved into their aliased
  /// type; nullability is irrelevant.
  bool _isCubitType(DartType type, Set<DartType> visited) {
    if (!visited.add(type)) {
      return false;
    }
    final DartType erased = type.extensionTypeErasure;
    if (erased != type && _isCubitType(erased, visited)) {
      return true;
    }
    if (type is InterfaceType) {
      final InterfaceElement element = type.element;
      if (_isBlocFamilyElement(element)) {
        return true;
      }
      for (final InterfaceType supertype in type.allSupertypes) {
        if (_isBlocFamilyElement(supertype.element)) {
          return true;
        }
      }
    }
    if (type is ParameterizedType) {
      for (final DartType argument in type.typeArguments) {
        if (_isCubitType(argument, visited)) {
          return true;
        }
      }
    }
    if (type is RecordType) {
      for (final RecordTypePositionalField field in type.positionalFields) {
        if (_isCubitType(field.type, visited)) {
          return true;
        }
      }
      for (final RecordTypeNamedField field in type.namedFields) {
        if (_isCubitType(field.type, visited)) {
          return true;
        }
      }
    }
    if (type is FunctionType && _isCubitType(type.returnType, visited)) {
      return true;
    }
    return false;
  }

  static const Set<String> _blocFamilyNames = <String>{
    'Cubit',
    'Bloc',
    'BlocBase',
    'StateStreamable',
    'StateStreamableSource',
    'Emittable',
  };

  bool _isBlocFamilyElement(InterfaceElement element) {
    if (!_blocFamilyNames.contains(element.name)) {
      return false;
    }
    // These live in package:bloc and are re-exported by flutter_bloc.
    return element.library.identifier.startsWith('package:bloc/') ||
        element.library.identifier.startsWith('package:flutter_bloc/');
  }

  bool _isGetItElement(Element element) {
    final LibraryElement? library = element.library;
    if (library == null) {
      return false;
    }
    return library.identifier.startsWith('package:get_it/');
  }

  /// True when [element] resolves to a top-level variable or property declared
  /// in the app's own DI composition root (`service_locator.dart`) — i.e. the
  /// app's `getIt`, however it is named. Functions (the bootstrap setup) are
  /// deliberately excluded so `main.dart` may call setup. This catches
  /// references that resolve through the app's library instead of
  /// `package:get_it`, which a plain get_it-library check would miss.
  bool _isDiFileVariableElement(Element element) {
    final PropertyInducingElement variable;
    if (element is PropertyAccessorElement) {
      variable = element.variable;
    } else if (element is PropertyInducingElement) {
      variable = element;
    } else {
      return false;
    }
    // Top-level variables/getters always know their library (non-nullable
    // override of Element.library).
    final LibraryElement library = variable.library;
    final String identifier = library.identifier;
    if (identifier.startsWith('package:')) {
      return identifier ==
          'package:${_run.packageName}/core/di/service_locator.dart';
    }
    return _normalizePath(
      identifier,
    ).endsWith('/lib/core/di/service_locator.dart');
  }

  int _line(AstNode node) => _run._lineOf(_run._resolved[_path]!, node.offset);
}

// ---------------------------------------------------------------------------
// Classification helpers
// ---------------------------------------------------------------------------

enum _Layer { none, data, domain, presentation }

/// The first directive observed to create a feature→feature edge; used to
/// report cycles at the source directive that participates in them.
final class _FeatureEdge {
  const _FeatureEdge({required this.path, required this.line});

  final String path;
  final int line;
}

/// Classification of one app file by its normalized app-relative path.
final class _FileClassification {
  const _FileClassification({
    required this.path,
    required this.layer,
    required this.feature,
    required this.isPublicBarrel,
    required this.isCoreLike,
    this.isAppState = false,
  });

  /// App-relative normalized path (`lib/...`).
  final String path;
  final _Layer layer;

  /// Feature name when the file lives under `lib/features/<feature>/`.
  final String? feature;
  final bool isPublicBarrel;

  /// True for every file in `lib/` outside `lib/features/` — `lib/core/**`,
  /// root-level `lib/*.dart` and any other folder such as `lib/shared/` —
  /// excluding `lib/app.dart`, `lib/main.dart` and the DI composition root.
  final bool isCoreLike;

  /// True for app-wide state under [appStatePrefix] (not core: it may read
  /// feature barrels).
  final bool isAppState;

  /// Domain files share the purity rules. Public feature barrels do NOT
  /// (project adaptation 1: they are whole-feature APIs here).
  bool get isDomainLike => layer == _Layer.domain;
}

/// Classifies [appRelativePath] (must be normalized, app-relative).
_FileClassification _classifyFile(String appRelativePath) {
  final String path = _normalizePath(appRelativePath);
  String? feature;
  _Layer layer = _Layer.none;
  bool isBarrel = false;

  final RegExpMatch? featureMatch = RegExp(
    r'^lib/features/([^/]+)/(.*)$',
  ).firstMatch(path);
  if (featureMatch != null) {
    feature = featureMatch.group(1);
    final String rest = featureMatch.group(2)!;
    if (rest == '$feature.dart') {
      isBarrel = true;
    } else if (rest.startsWith('data/')) {
      layer = _Layer.data;
    } else if (rest.startsWith('domain/')) {
      layer = _Layer.domain;
    } else if (rest.startsWith('presentation/')) {
      layer = _Layer.presentation;
    }
  }

  // Everything in lib/ outside lib/features/ is infrastructure: lib/core/,
  // root-level files and any other folder (lib/shared/, lib/utils/, ...), so
  // a differently named folder cannot escape the core rules.
  // App state (lib/app_state/) is the one folder outside features that is not
  // core: it may read feature barrels (see [appStatePrefix]).
  final bool isAppState = path.startsWith(appStatePrefix);
  final bool isCoreLike =
      path.startsWith('lib/') &&
      !path.startsWith('lib/features/') &&
      !isAppState &&
      path != 'lib/app.dart' &&
      path != 'lib/main.dart' &&
      path != serviceLocatorPath;

  return _FileClassification(
    path: path,
    layer: layer,
    feature: feature,
    isPublicBarrel: isBarrel,
    isCoreLike: isCoreLike,
    isAppState: isAppState,
  );
}

/// Why a handwritten file under `lib/features/` has no architectural role, or
/// null when it has one (public barrel, feature module, or a file inside the
/// feature's `data/`, `domain/` or `presentation/` layer).
String? _unclassifiedFeatureFileReason(_FileClassification file) {
  if (!file.path.startsWith('lib/features/')) {
    return null;
  }
  if (file.feature == null) {
    return '${file.path} sits directly in lib/features/, which holds only '
        'feature directories — move it into a feature layer or lib/core/';
  }
  if (file.isPublicBarrel ||
      isFeatureModule(file.path) ||
      file.layer != _Layer.none) {
    return null;
  }
  return '${file.path} is outside the ${file.feature} feature\'s layers — '
      'only lib/features/${file.feature}/${file.feature}.dart (barrel), '
      '${file.feature}_module.dart and files under data/, domain/ or '
      'presentation/ are allowed, so the layer rules apply to every file';
}

/// Analysis cache shared by every checker run in this app (the gate and any
/// fixture run), in `.dart_tool/flutterforge_checker_cache` of the package
/// the tests run from (capped at 512 MB, oldest entries evicted).
///
/// Without it every run re-parses and re-links the Flutter SDK and all
/// dependencies from source: on a ~370-file app the gate took 18 s and
/// 1.7 GB; with a warm cache 9.5 s and 0.8 GB. The store is safe for
/// concurrent processes (atomic renames). Falls back to an in-memory store
/// when the directory cannot be created.
ByteStore _persistentByteStore() {
  const int memoryCacheBytes = 64 * 1024 * 1024;
  const int diskCacheBytes = 512 * 1024 * 1024;
  try {
    final Directory cache = Directory(
      '${Directory.current.path}/.dart_tool/flutterforge_checker_cache',
    )..createSync(recursive: true);
    return MemoryCachingByteStore(
      EvictingFileByteStore(cache.path, diskCacheBytes),
      memoryCacheBytes,
    );
  } on FileSystemException {
    return MemoryByteStore();
  }
}

/// Generated-file policy: machine-owned declarations are exempt from standalone
/// rules. Re-export chains reached from handwritten domain files or public
/// barrels still traverse generated libraries and fail on resolution errors.
bool _isGeneratedFile(String path) {
  final String normalized = _normalizePath(path);
  return normalized.endsWith('.g.dart') ||
      normalized.endsWith('.freezed.dart') ||
      normalized.contains('/l10n/generated/');
}

/// Whether [uri] is a Flutter UI / Flutter-dependent library forbidden in
/// domain and public barrels: the Flutter UI libraries, `dart:ui`, and the
/// presentation-state and navigation packages (`flutter_bloc`, `bloc`,
/// `go_router`). `package:flutter/foundation.dart` is the one exception.
bool _isFlutterUiImport(String uri) {
  if (uri == 'package:flutter/foundation.dart') {
    return false;
  }
  return uri == 'dart:ui' ||
      uri.startsWith('package:flutter_bloc/') ||
      uri.startsWith('package:bloc/') ||
      uri.startsWith('package:go_router/') ||
      uri.startsWith('package:flutter/') ||
      uri.startsWith('package:flutter_localizations/') ||
      uri.startsWith('package:material_ui/') ||
      uri.startsWith('package:cupertino_ui/');
}

/// Whether [appPath] is an app-owned file domain must not depend on.
/// The app logger is deliberately absent (project adaptation 2).
bool _isDomainForbiddenAppPath(String appPath) {
  for (final String prefix in domainForbiddenAppPrefixes) {
    if (appPath == prefix || appPath.startsWith('$prefix/')) {
      return true;
    }
  }
  return false;
}

String _normalizePath(String path) {
  String normalized = path.replaceAll(Platform.pathSeparator, '/');
  while (normalized.contains('//')) {
    normalized = normalized.replaceAll('//', '/');
  }
  return normalized;
}

String _normalizeSegments(List<String> parts) {
  final bool isAbsolute = parts.isNotEmpty && parts.first.isEmpty;
  final List<String> stack = <String>[];
  for (final String part in parts) {
    if (part == '.' || part.isEmpty) {
      continue;
    }
    if (part == '..') {
      if (stack.isNotEmpty) {
        stack.removeLast();
      }
    } else {
      stack.add(part);
    }
  }
  final String joined = stack.join('/');
  return isAbsolute ? '/$joined' : joined;
}

/// The Dart SDK of the running toolchain (`.../bin/cache/dart-sdk` inside
/// Flutter). Passed explicitly because the analyzer's SDK auto-detection can
/// pick the wrong directory when running under `flutter test`.
String? _dartSdkPath() {
  final String executable = _normalizePath(Platform.resolvedExecutable);

  // Plain Dart VM: resolvedExecutable ends with <sdk>/bin/dart or <sdk>/bin/dart.exe.
  // `parent.parent` is already normalized (the analyzer rejects `<sdk>/bin/..`).
  final String vmCandidate = _normalizePath(
    File(executable).parent.parent.path,
  );
  if (Directory('$vmCandidate/lib/_internal').existsSync()) {
    return vmCandidate;
  }

  // Flutter tooling (flutter_tester etc.): locate the SDK's dart-sdk directory
  // relative to the marker `<flutter>/bin/cache/artifacts/...`.
  final int cacheMarker = executable.indexOf('/bin/cache/artifacts/');
  if (cacheMarker > 0) {
    final String flutterRoot = executable.substring(0, cacheMarker);
    final String sdkCandidate = '$flutterRoot/bin/cache/dart-sdk';
    if (Directory('$sdkCandidate/lib/_internal').existsSync()) {
      return sdkCandidate;
    }
  }

  final String? flutterRootEnvironment = Platform.environment['FLUTTER_ROOT'];
  if (flutterRootEnvironment != null) {
    final String sdkCandidate = '$flutterRootEnvironment/bin/cache/dart-sdk';
    if (Directory('$sdkCandidate/lib/_internal').existsSync()) {
      return sdkCandidate;
    }
  }
  return null;
}

String _packageNameFromPubspec(String appRoot) {
  final File pubspec = File('$appRoot/pubspec.yaml');
  if (!pubspec.existsSync()) {
    return fixturePackageName;
  }
  final RegExpMatch? match = RegExp(
    r'^name:\s*(\S+)',
    multiLine: true,
  ).firstMatch(pubspec.readAsStringSync());
  return match?.group(1) ?? fixturePackageName;
}

// ---------------------------------------------------------------------------
// Temp-dir fixture project
// ---------------------------------------------------------------------------

/// Fixture project materialized in a disposable system-temp directory.
///
/// Sources stay strings (never live `.dart` files inside the analyzed app
/// tree); the temporary directory is written for the analyzer — which reads
/// the real SDK and pub cache on disk — and deleted after the run. The
/// analyzer's overlay-based in-memory workspace proved nondeterministic on
/// freshly generated apps; a real directory is not.
class _TempDirProject {
  _TempDirProject(this.sources, this.packageName);

  final Map<String, String> sources;
  final String packageName;

  Future<CheckerResult> run() async {
    final Directory root = await Directory.systemTemp.createTemp(
      'flutterforge_arch_fixture-',
    );
    try {
      final List<String> files = <String>[];
      for (final String key in sources.keys) {
        final String normalized = _normalizePath(key);
        if (!normalized.startsWith('lib/') || !normalized.endsWith('.dart')) {
          throw ArgumentError(
            'Fixture sources must be app-relative lib/**.dart paths, got: $key',
          );
        }
        final File file = File('${root.path}/$normalized');
        file.createSync(recursive: true);
        file.writeAsStringSync(sources[key]!);
        if (!_isGeneratedFile(normalized)) {
          files.add(file.path);
        }
      }

      File(
        '${root.path}/pubspec.yaml',
      ).writeAsStringSync('name: $packageName\nenvironment:\n  sdk: ^3.5.0\n');
      final Directory dartTool = Directory('${root.path}/.dart_tool');
      dartTool.createSync(recursive: true);
      File('${dartTool.path}/package_config.json').writeAsStringSync(
        jsonEncode(<String, Object?>{
          'configVersion': 2,
          'packages': <Object?>[
            ..._hostPackages(packageName),
            <String, Object?>{
              'name': packageName,
              'rootUri': root.absolute.uri.toString(),
              'packageUri': 'lib/',
              'languageVersion': '3.5',
            },
          ],
        }),
      );

      files.sort();
      final _AnalyzerRun run = _AnalyzerRun();
      await run.analyze(
        rootPath: '${root.path}/lib',
        files: files,
        packageName: packageName,
      );
      return run.result;
    } finally {
      try {
        root.deleteSync(recursive: true);
      } on FileSystemException {
        // Best effort: a leftover temp fixture directory is harmless.
      }
    }
  }

  /// Packages of the hosting app, as absolute `file:` URIs, so fixture imports
  /// of flutter / flutter_bloc / get_it / fpdart / … resolve to the same
  /// versions the generated app actually uses.
  /// Host packages, excluding any entry named like the fixture package.
  List<Map<String, Object?>> _hostPackages(String fixtureName) {
    final File config = File('.dart_tool/package_config.json');
    if (!config.existsSync()) {
      throw StateError(
        'Cannot locate .dart_tool/package_config.json of the hosting app — '
        'run the checker inside the generated app (flutter test).',
      );
    }
    final Object? decoded =
        (jsonDecode(config.readAsStringSync())
            as Map<String, Object?>)['packages'];
    final Uri base = config.absolute.parent.uri;
    final List<Object?> raw = decoded as List<Object?>;
    return <Map<String, Object?>>[
      for (final Object? entry in raw) ...<Map<String, Object?>>[
        () {
          final Map<String, Object?> package = entry! as Map<String, Object?>;
          if (package['name'] == fixtureName) {
            return const <String, Object?>{};
          }
          return <String, Object?>{
            ...package,
            'rootUri': base.resolve(package['rootUri']! as String).toString(),
          };
        }(),
      ],
    ];
  }
}
