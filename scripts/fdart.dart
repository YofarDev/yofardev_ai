// fdart: the one FlutterForge tool that needs the Dart analyzer.
//
// Run it from an app root, with `package:analyzer` (a direct dev dependency of
// every generated app):
//
//   dart run scripts/fdart.dart <command> [arguments]
//
// Commands:
//   l10n-refs <key> --json   Every Dart reference to the localization key
//                            <key>, resolved by the analyzer (used by
//                            `fstr.sh --rename`).
//   api <feature>            A feature's public contracts, from its barrel
//                            (unresolved AST; used by `fmap.sh <f> --api`).
//   feature-check <feature>... --json
//                            Integration facts of features, resolved (used by
//                            `fgen.sh --check`).
//
// Shared helpers below: find the app root, read the package name and
// l10n.yaml, open an AnalysisContextCollection.
//
// stdout carries only the command's result (JSON with --json); diagnostics go
// to stderr. Exit codes: 0 ok, 1 the command failed, 64 usage error.

import 'dart:convert';
import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context.dart';
import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/token.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/dart/element/type.dart';
import 'package:analyzer/diagnostic/diagnostic.dart';
import 'package:analyzer/source/line_info.dart';
import 'package:path/path.dart' as p;

const String _usage = '''
Usage: dart run scripts/fdart.dart <command> [arguments]

Commands:
  l10n-refs <key> --json   resolved references to a localization key
  api <feature>            public contracts of a feature (what its barrel exports)
  feature-check <feature>... --json
                           integration facts of features (fgen.sh --check)
''';

Future<void> main(List<String> args) async {
  exitCode = await _run(args);
}

Future<int> _run(List<String> args) async {
  if (args.isEmpty || args.first == '--help' || args.first == '-h') {
    stderr.write(_usage);
    return args.isEmpty ? 64 : 0;
  }
  try {
    switch (args.first) {
      case 'l10n-refs':
        return await _l10nRefs(args.sublist(1));
      case 'api':
        return await _api(args.sublist(1));
      case 'feature-check':
        return await _featureCheck(args.sublist(1));
      default:
        stderr.writeln('fdart: unknown command "${args.first}"');
        stderr.write(_usage);
        return 64;
    }
  } on FdartException catch (e) {
    stderr.writeln('fdart: ${e.message}');
    return 1;
  }
}

class FdartException implements Exception {
  FdartException(this.message);
  final String message;
}

// --- Shared helpers -----------------------------------------------------------

/// The folders that hold an app's Dart code, in the order they are analyzed.
const List<String> searchableFolders = <String>[
  'lib',
  'test',
  'integration_test',
  'test_driver',
];

/// An app: its root folder and Dart package name.
class AppContext {
  AppContext._(this.root, this.packageName);

  final String root;
  final String packageName;

  /// Finds the app root by walking up from [from] to the first `pubspec.yaml`.
  factory AppContext.discover([String? from]) {
    Directory dir = Directory(p.normalize(p.absolute(from ?? '.')));
    while (true) {
      final File pubspec = File(p.join(dir.path, 'pubspec.yaml'));
      if (pubspec.existsSync()) {
        final RegExpMatch? name = RegExp(
          r'^name:\s*([A-Za-z0-9_]+)\s*$',
          multiLine: true,
        ).firstMatch(pubspec.readAsStringSync());
        if (name == null) {
          throw FdartException('${pubspec.path} has no "name:".');
        }
        return AppContext._(dir.path, name.group(1)!);
      }
      if (dir.parent.path == dir.path) {
        throw FdartException(
          'No pubspec.yaml above ${p.absolute(from ?? '.')}.',
        );
      }
      dir = dir.parent;
    }
  }

  String path(String relative) => p.normalize(p.join(root, relative));

  /// The folders among [candidates] that exist in the app.
  List<String> existingFolders(List<String> candidates) =>
      candidates.where((String f) => Directory(path(f)).existsSync()).toList();

  /// Opens an analysis context over the given folders (relative to the root).
  AnalysisContextCollection openCollection(List<String> folders) {
    if (!File(path('.dart_tool/package_config.json')).existsSync()) {
      throw FdartException(
        '.dart_tool/package_config.json is missing: run `flutter pub get`.',
      );
    }
    return AnalysisContextCollection(
      includedPaths: <String>[
        for (final String folder in folders)
          if (Directory(path(folder)).existsSync()) path(folder),
      ],
    );
  }
}

/// The top-level `key: value` pairs of `l10n.yaml` (no nesting there).
Map<String, String> readL10nYaml(String root) {
  final File file = File(p.join(root, 'l10n.yaml'));
  final Map<String, String> out = <String, String>{};
  if (!file.existsSync()) return out;
  for (final String line in file.readAsLinesSync()) {
    final RegExpMatch? m = RegExp(
      r'^([A-Za-z0-9_-]+):\s*(.*)$',
    ).firstMatch(line);
    if (m == null) continue;
    String value = m.group(2)!.trim();
    if (value.startsWith('"') || value.startsWith("'")) {
      final String quote = value[0];
      final int end = value.indexOf(quote, 1);
      value = end > 0 ? value.substring(1, end) : value.substring(1);
    } else {
      final int hash = value.indexOf(' #');
      if (hash >= 0) value = value.substring(0, hash).trim();
    }
    out[m.group(1)!] = value;
  }
  return out;
}

Map<String, Object?> _location(
  ResolvedUnitResult unit,
  String root,
  int offset,
) {
  final CharacterLocation location = unit.lineInfo.getLocation(offset);
  return <String, Object?>{
    'file': p.relative(unit.path, from: root).replaceAll(r'\', '/'),
    'offset': offset,
    'line': location.lineNumber,
    'col': location.columnNumber,
  };
}

// --- l10n-refs ----------------------------------------------------------------

Future<int> _l10nRefs(List<String> args) async {
  final List<String> positional = args
      .where((String a) => !a.startsWith('--'))
      .toList();
  if (positional.length != 1) {
    stderr.writeln('fdart: l10n-refs takes exactly one key.');
    return 64;
  }
  final String key = positional.single;
  final AppContext app = AppContext.discover();
  final List<String> searchFolders = app.existingFolders(searchableFolders);
  final Map<String, String> l10n = readL10nYaml(app.root);

  // The target class is identified by its library URI and its name, both from
  // l10n.yaml. A class with the same name in another library never matches.
  final String outputDir = l10n['output-dir'] ?? l10n['arb-dir'] ?? 'lib/l10n';
  final String outputFile =
      l10n['output-localization-file'] ?? 'app_localizations.dart';
  final String outputClass = l10n['output-class'] ?? 'AppLocalizations';
  final String generatedPath = app.path(p.join(outputDir, outputFile));
  final String generatedDir = app.path(outputDir);
  // gen-l10n writes `<file>` and `<stem>_<locale>.dart` into the output folder;
  // hand-written Dart that shares the folder (output-dir == arb-dir) is searched.
  final String generatedStem = p.basenameWithoutExtension(outputFile);
  bool isGenerated(String file) =>
      p.dirname(file) == generatedDir &&
      (p.basename(file) == outputFile ||
          (p.basename(file).startsWith('${generatedStem}_') &&
              file.endsWith('.dart')));
  final String libPrefix = '${app.path('lib')}${p.separator}';
  final String targetUri = generatedPath.startsWith(libPrefix)
      ? 'package:${app.packageName}/${p.relative(generatedPath, from: app.path('lib')).replaceAll(r'\', '/')}'
      : Uri.file(generatedPath).toString();
  if (!File(generatedPath).existsSync()) {
    throw FdartException(
      '${p.relative(generatedPath, from: app.root)} does not exist: run `flutter gen-l10n`.',
    );
  }

  final AnalysisContextCollection collection = app.openCollection(
    searchFolders,
  );
  try {
    final _TargetMatcher matcher = _TargetMatcher(targetUri, outputClass);

    // The generated class must declare the key (as a getter or a method);
    // resolving the library directly also proves the class exists, whether or
    // not any code uses the key.
    final SomeLibraryElementResult library = await collection
        .contextFor(generatedPath)
        .currentSession
        .getLibraryByUri(targetUri);
    final ClassElement? targetClass = library is LibraryElementResult
        ? library.element.getClass(outputClass)
        : null;
    if (targetClass == null) {
      throw FdartException(
        'the generated class $outputClass was not found in $targetUri: '
        'run ./scripts/fcodegen.sh --l10n first.',
      );
    }
    if (targetClass.getGetter(key) == null &&
        targetClass.getMethod(key) == null) {
      throw FdartException(
        '$outputClass has no getter or method "$key": the generated code is out of '
        'date with the ARB files. Run ./scripts/fcodegen.sh --l10n first.',
      );
    }
    final List<Map<String, Object?>> edits = <Map<String, Object?>>[];
    final List<Map<String, Object?>> manual = <Map<String, Object?>>[];

    for (final AnalysisContext context in collection.contexts) {
      final List<String> files =
          context.contextRoot
              .analyzedFiles()
              .where((String f) => f.endsWith('.dart'))
              .where((String f) => !isGenerated(f))
              .where(
                (String f) =>
                    searchFolders.any((String d) => p.isWithin(app.path(d), f)),
              )
              .toList()
            ..sort();
      for (final String file in files) {
        final SomeResolvedUnitResult result = await context.currentSession
            .getResolvedUnit(file);
        if (result is! ResolvedUnitResult) continue;
        final _RefVisitor visitor = _RefVisitor(key, matcher, result, app.root);
        result.unit.accept(visitor);
        edits.addAll(visitor.edits);
        manual.addAll(visitor.manual);
      }
    }

    final Map<String, Object?> output = <String, Object?>{
      'key': key,
      'target': <String, Object?>{'uri': targetUri, 'class': outputClass},
      'edits': edits,
      'manual': manual,
    };
    stdout.writeln(const JsonEncoder.withIndent('  ').convert(output));
    return 0;
  } finally {
    await collection.dispose();
  }
}

/// Decides whether an element is a member of the generated localization class,
/// or an override of it in any class that extends or implements it: the
/// generated subclasses (AppLocalizationsEn, ...) and test doubles such as
/// `class FakeL10n extends AppLocalizationsEn`.
class _TargetMatcher {
  _TargetMatcher(this.uri, this.className);

  final String uri;
  final String className;

  bool _isTargetClass(InterfaceElement e) =>
      e.name == className && e.library.uri.toString() == uri;

  bool isTargetOrSubtype(InterfaceElement e) =>
      _isTargetClass(e) ||
      e.allSupertypes.any((InterfaceType t) => _isTargetClass(t.element));

  bool isTargetMember(Element? element) {
    if (element == null) return false;
    final Element? owner = element.baseElement.enclosingElement;
    return owner is InterfaceElement && isTargetOrSubtype(owner);
  }
}

class _RefVisitor extends RecursiveAstVisitor<void> {
  _RefVisitor(this.key, this.matcher, this.unit, this.root);

  final String key;
  final _TargetMatcher matcher;
  final ResolvedUnitResult unit;
  final String root;

  final List<Map<String, Object?>> edits = <Map<String, Object?>>[];
  final List<Map<String, Object?>> manual = <Map<String, Object?>>[];

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    if (node.name == key && !node.inDeclarationContext()) {
      final Element? element = node.element;
      if (matcher.isTargetMember(element)) {
        edits.add(<String, Object?>{
          ..._location(unit, root, node.offset),
          'length': node.length,
        });
      } else if (element == null && _isMemberAccess(node)) {
        manual.add(<String, Object?>{
          ..._location(unit, root, node.offset),
          'kind': 'dynamic-receiver',
          'text': _lineText(node.offset),
        });
      }
    }
    super.visitSimpleIdentifier(node);
  }

  /// `@override String get key => ...` / `String key(int n) => ...` in a class
  /// that extends or implements the localization class (a test double).
  @override
  void visitMethodDeclaration(MethodDeclaration node) {
    if (node.name.lexeme == key &&
        matcher.isTargetMember(node.declaredFragment?.element)) {
      _addToken(node.name);
    }
    super.visitMethodDeclaration(node);
  }

  /// `final String key = ...;` in such a class.
  @override
  void visitVariableDeclaration(VariableDeclaration node) {
    if (node.name.lexeme == key &&
        matcher.isTargetMember(node.declaredFragment?.element)) {
      _addToken(node.name);
    }
    super.visitVariableDeclaration(node);
  }

  void _addToken(Token name) {
    edits.add(<String, Object?>{
      ..._location(unit, root, name.offset),
      'length': name.length,
    });
  }

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    if (node.value == key) {
      manual.add(<String, Object?>{
        ..._location(unit, root, node.offset),
        'kind': 'string-literal',
        'text': _lineText(node.offset),
      });
    }
    super.visitSimpleStringLiteral(node);
  }

  /// `x.key` / `x.key(...)`, whatever the receiver. Only called for an
  /// identifier the analyzer could not resolve, so the receiver is `dynamic`,
  /// unresolved, or a type that lacks the member.
  bool _isMemberAccess(SimpleIdentifier node) {
    final AstNode? parent = node.parent;
    if (parent is PrefixedIdentifier) return parent.identifier == node;
    if (parent is PropertyAccess) return parent.propertyName == node;
    if (parent is MethodInvocation) {
      return parent.methodName == node && parent.realTarget != null;
    }
    return false;
  }

  String _lineText(int offset) {
    final int line = unit.lineInfo.getLocation(offset).lineNumber;
    final int start = unit.lineInfo.getOffsetOfLine(line - 1);
    final int end = line < unit.lineInfo.lineCount
        ? unit.lineInfo.getOffsetOfLine(line)
        : unit.content.length;
    return unit.content.substring(start, end).trim();
  }
}

// ---- api ----------------------------------------------------------------------
//
// `api <feature>`: the public contracts of a feature, i.e. what its barrel
// `lib/features/<f>/<f>.dart` exports (transitively, honouring show/hide).
// Works on the unresolved AST (parseString): fast, no analysis context.

/// A feature's barrel, followed through its exports. [chains] holds, per file,
/// every combinator path it was reached by; a name is public if any path lets it
/// through.
class _ApiFile {
  _ApiFile(this.path);

  final String path;
  final List<List<Combinator>> chains = <List<Combinator>>[];

  bool allows(String name) => chains.any(
    (List<Combinator> chain) => chain.every((Combinator c) {
      if (c is ShowCombinator) {
        return c.shownNames.any((SimpleIdentifier n) => n.name == name);
      }
      if (c is HideCombinator) {
        return !c.hiddenNames.any((SimpleIdentifier n) => n.name == name);
      }
      return true;
    }),
  );
}

Future<int> _api(List<String> args) async {
  final List<String> positional = args
      .where((String a) => !a.startsWith('--'))
      .toList();
  if (positional.length != 1) {
    stderr.writeln('fdart: api takes exactly one feature name.');
    return 64;
  }
  final String feature = positional.single;
  final AppContext app = AppContext.discover();
  final Directory featuresDir = Directory(app.path('lib/features'));
  final List<String> known = featuresDir.existsSync()
      ? (featuresDir
            .listSync()
            .whereType<Directory>()
            .map((Directory d) => p.basename(d.path))
            .toList()
          ..sort())
      : <String>[];
  if (!known.contains(feature)) {
    stderr.writeln(
      "fdart: unknown feature '$feature'. Features: ${known.join(' ')}",
    );
    return 2;
  }
  final String barrel = app.path('lib/features/$feature/$feature.dart');
  if (!File(barrel).existsSync()) {
    stdout.writeln(
      'no barrel: nothing in $feature is public outside the feature',
    );
    return 0;
  }

  final Map<String, _ApiFile> files = <String, _ApiFile>{};
  final List<String> notes = <String>[];
  void collect(String path, List<Combinator> chain, List<String> stack) {
    if (stack.contains(path)) return; // a cycle of exports ends here
    final _ApiFile entry = files.putIfAbsent(path, () => _ApiFile(path));
    final String signature = chain
        .map((Combinator c) => c.toSource())
        .join(',');
    if (entry.chains.any(
      (List<Combinator> c) =>
          c.map((Combinator x) => x.toSource()).join(',') == signature,
    )) {
      return;
    }
    entry.chains.add(chain);
    final CompilationUnit? unit = _parseApiFile(path);
    if (unit == null) return;
    for (final Directive d in unit.directives) {
      if (d is! ExportDirective) continue;
      final String? target = _resolveExport(d.uri.stringValue, path, app);
      if (target == null) continue;
      if (!File(target).existsSync()) {
        notes.add(
          '// ${p.relative(path, from: app.root)}: export ${d.uri.stringValue} not found',
        );
        continue;
      }
      collect(
        target,
        <Combinator>[...chain, ...d.combinators],
        <String>[...stack, path],
      );
    }
  }

  collect(barrel, <Combinator>[], <String>[]);

  final List<String> blocks = <String>[];
  int shown = 0;
  final List<String> paths =
      files.keys.where((String f) => f != barrel).toList()..sort();
  for (final String path in paths) {
    final String rel = p.relative(path, from: app.root).replaceAll(r'\', '/');
    if (_isApiGenerated(path) || path.endsWith('_module.dart')) continue;
    final CompilationUnit? unit = _parseApiFile(path);
    if (unit == null) {
      shown++;
      blocks.add('// $rel\n// could not be parsed: skipped');
      continue;
    }
    final List<String> declarations = _apiDeclarations(unit, files[path]!);
    if (declarations.isEmpty) continue;
    shown++;
    blocks.add('// $rel\n${declarations.join('\n\n')}');
  }

  stdout.writeln('$feature — public API ($shown files via $feature.dart)');
  for (final String block in blocks) {
    stdout.writeln('');
    stdout.writeln(block);
  }
  for (final String note in notes.toSet()) {
    stdout.writeln('');
    stdout.writeln(note);
  }
  return 0;
}

bool _isApiGenerated(String path) =>
    path.endsWith('.g.dart') ||
    path.endsWith('.freezed.dart') ||
    path.contains('/generated/');

/// Parses [path]; null when it has syntax errors.
CompilationUnit? _parseApiFile(String path) {
  try {
    final ParseStringResult result = parseString(
      content: File(path).readAsStringSync(),
      path: path,
      throwIfDiagnostics: false,
    );
    if (result.errors.isEmpty) return result.unit;
  } on Object {
    // Falls through: reported as unparsable.
  }
  return null;
}

String? _resolveExport(String? uri, String fromFile, AppContext app) {
  if (uri == null || uri.startsWith('dart:')) return null;
  final String prefix = 'package:${app.packageName}/';
  if (uri.startsWith(prefix)) {
    return app.path('lib/${uri.substring(prefix.length)}');
  }
  if (uri.contains(':')) return null;
  return p.normalize(p.join(p.dirname(fromFile), uri));
}

bool _isVisibleForTesting(List<Annotation> metadata) =>
    metadata.any((Annotation a) => a.name.name == 'visibleForTesting');

bool _isModuleFunction(String name) =>
    RegExp(r'^register\w+Feature$').hasMatch(name) ||
    RegExp(r'^\w+Routes$').hasMatch(name);

String _joinApi(Iterable<String?> parts) =>
    parts.where((String? s) => s != null && s.isNotEmpty).join(' ');

List<String> _apiDeclarations(CompilationUnit unit, _ApiFile file) {
  final List<String> out = <String>[];
  for (final CompilationUnitMember member in unit.declarations) {
    if (member is ClassDeclaration) {
      final String name = member.namePart.typeName.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      out.add(_apiClass(member));
    } else if (member is EnumDeclaration) {
      final String name = member.namePart.typeName.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      final String values = member.body.constants
          .map((EnumConstantDeclaration c) => c.name.lexeme)
          .where((String v) => !v.startsWith('_'))
          .join(', ');
      out.add('enum $name { $values }');
    } else if (member is FunctionDeclaration) {
      final String name = member.name.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata) ||
          _isModuleFunction(name)) {
        continue;
      }
      out.add(
        '${_apiSignature(member.returnType, member.isGetter ? 'get' : (member.isSetter ? 'set' : null), name, member.functionExpression.typeParameters, member.functionExpression.parameters)};',
      );
    } else if (member is TopLevelVariableDeclaration) {
      if (_isVisibleForTesting(member.metadata)) continue;
      out.addAll(_apiVariables(member.variables, allows: file.allows));
    } else if (member is TypeAlias) {
      final String name = member.name.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      if (member is GenericTypeAlias) {
        out.add(
          'typedef $name${member.typeParameters?.toSource() ?? ''} = ${member.type.toSource()};',
        );
      } else if (member is FunctionTypeAlias) {
        out.add(
          'typedef ${_apiSignature(member.returnType, null, name, member.typeParameters, member.parameters)};',
        );
      }
    } else if (member is MixinDeclaration) {
      final String name = member.name.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      final String header = _joinApi(<String?>[
        member.baseKeyword == null ? null : 'base',
        'mixin',
        '$name${member.typeParameters?.toSource() ?? ''}',
        member.onClause?.toSource(),
        member.implementsClause?.toSource(),
      ]);
      out.add(_apiBlock(header, _apiMembers(member.body.members, name)));
    } else if (member is ExtensionDeclaration) {
      final String? name = member.name?.lexeme;
      // Without a name an extension is private to its library.
      if (name == null ||
          name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      final String header = _joinApi(<String?>[
        'extension',
        '$name${member.typeParameters?.toSource() ?? ''}',
        member.onClause?.toSource(),
      ]);
      out.add(_apiBlock(header, _apiMembers(member.body.members, name)));
    } else if (member is ExtensionTypeDeclaration) {
      final String name = member.namePart.typeName.lexeme;
      if (name.startsWith('_') ||
          !file.allows(name) ||
          _isVisibleForTesting(member.metadata)) {
        continue;
      }
      final String header = _joinApi(<String?>[
        'extension type',
        member.namePart.toSource(),
        member.implementsClause?.toSource(),
      ]);
      out.add(_apiBlock(header, _apiMembers(member.body.members, name)));
    }
  }
  return out;
}

/// The public variables of [list], one declaration each, without initializers.
List<String> _apiVariables(
  VariableDeclarationList list, {
  bool isStatic = false,
  bool Function(String name)? allows,
}) {
  final String keyword = _joinApi(<String?>[
    list.lateKeyword == null ? null : 'late',
    list.isFinal ? 'final' : (list.isConst ? 'const' : null),
  ]);
  final String type = list.type?.toSource() ?? (keyword.isEmpty ? 'var' : '');
  return <String>[
    for (final VariableDeclaration v in list.variables)
      if (!v.name.lexeme.startsWith('_') &&
          (allows == null || allows(v.name.lexeme)))
        '${_joinApi(<String?>[isStatic ? 'static' : null, keyword, type, v.name.lexeme])};',
  ];
}

String _apiBlock(String header, List<String> lines, {String tag = ''}) =>
    lines.isEmpty
    ? '$header {}$tag'
    : '$header {$tag\n${lines.map((String l) => '  $l').join('\n')}\n}';

String _apiSignature(
  TypeAnnotation? returnType,
  String? kind,
  String name,
  TypeParameterList? typeParameters,
  FormalParameterList? parameters,
) {
  final String head = _joinApi(<String?>[returnType?.toSource(), kind]);
  final String params = parameters == null ? '' : parameters.toSource();
  return '${head.isEmpty ? '' : '$head '}$name${typeParameters?.toSource() ?? ''}$params';
}

String _apiClass(ClassDeclaration node) {
  final String className = node.namePart.typeName.lexeme;
  final bool freezed = node.metadata.any(
    (Annotation a) => a.name.name == 'freezed' || a.name.name == 'Freezed',
  );
  final String withClause = node.withClause == null
      ? ''
      : node.withClause!.mixinTypes
            .where((NamedType t) => !t.name.lexeme.startsWith('_'))
            .map((NamedType t) => t.toSource())
            .join(', ');
  final String header = _joinApi(<String?>[
    node.abstractKeyword == null ? null : 'abstract',
    node.baseKeyword == null ? null : 'base',
    node.interfaceKeyword == null ? null : 'interface',
    node.finalKeyword == null ? null : 'final',
    node.sealedKeyword == null ? null : 'sealed',
    node.mixinKeyword == null ? null : 'mixin',
    'class',
    '$className${node.namePart.typeParameters?.toSource() ?? ''}',
    node.extendsClause?.toSource(),
    withClause.isEmpty ? null : 'with $withClause',
    node.implementsClause?.toSource(),
  ]);

  return _apiBlock(
    header,
    _apiMembers(node.body.members, className, freezed: freezed),
    tag: freezed ? '  // freezed' : '',
  );
}

/// The public members of a class, mixin or extension, without bodies.
List<String> _apiMembers(
  List<ClassMember> members,
  String className, {
  bool freezed = false,
}) {
  final List<String> lines = <String>[];
  for (final ClassMember m in members) {
    if (_isVisibleForTesting(m.metadata)) continue;
    if (m is FieldDeclaration) {
      lines.addAll(_apiVariables(m.fields, isStatic: m.isStatic));
    } else if (m is ConstructorDeclaration) {
      final String? ctorName = m.name?.lexeme;
      if (ctorName != null && ctorName.startsWith('_')) continue;
      if (freezed &&
          m.factoryKeyword != null &&
          m.redirectedConstructor != null) {
        // Freezed: the unnamed redirecting factory declares the fields; named
        // ones are union cases (not shown in the MVP).
        if (ctorName == null) {
          for (final FormalParameter param in m.parameters.parameters) {
            final String? fieldName = param.name?.lexeme;
            if (fieldName == null) continue;
            final String type = param.type?.toSource() ?? 'dynamic';
            lines.add('final $type $fieldName;');
          }
        }
        continue;
      }
      lines.add(
        '${_joinApi(<String?>[m.constKeyword == null ? null : 'const', m.factoryKeyword == null ? null : 'factory'])}'
        '${m.constKeyword != null || m.factoryKeyword != null ? ' ' : ''}'
        '$className${ctorName == null ? '' : '.$ctorName'}${m.parameters.toSource()};',
      );
    } else if (m is MethodDeclaration) {
      final String name = m.name.lexeme;
      if (name.startsWith('_')) continue;
      if (name == 'toString' || name == '==' || name == 'hashCode') continue;
      final String kind = m.isGetter
          ? 'get'
          : (m.isSetter ? 'set' : (m.isOperator ? 'operator' : ''));
      final String head = _joinApi(<String?>[
        m.isStatic ? 'static' : null,
        m.returnType?.toSource(),
        kind.isEmpty ? null : kind,
      ]);
      lines.add(
        '${head.isEmpty ? '' : '$head '}$name${m.typeParameters?.toSource() ?? ''}'
        '${m.parameters?.toSource() ?? ''};',
      );
    }
  }
  return lines;
}

// ---- feature-check ----------------------------------------------------------
//
// `feature-check <feature>... --json` gathers, from resolved elements, the facts
// that `fgen.sh --check` (scripts/internal/feature_check.py) judges:
//
//   * the module's register function and routes function (declared in
//     `<f>_module.dart`, or re-exported by it);
//   * every invocation of them under lib/: whether the register call is
//     reachable from `setupServiceLocator`, whether the routes call is spread or
//     passed on;
//   * the `Routes.x` constants used by the feature, with their values, and the
//     `GoRoute(path: ...)` values;
//   * the members used on the generated localization class under the feature
//     (resolved or not) and whether each is in the template ARB;
//   * `part` files and the analyzer errors that point at generated code.
//
// Output: {"features": [{...}, ...]}, one object per requested feature. Nothing
// here decides what is an error: that is the caller's job.

/// Members of the generated localization class that are not messages.
const Set<String> _fcNonKeys = <String>{
  'localeName',
  'of',
  'delegate',
  'supportedLocales',
  'localizationsDelegates',
  'hashCode',
  'runtimeType',
  'toString',
  'noSuchMethod',
};

/// Analyzer diagnostics that, in a file that has a generated `part`, follow from
/// that generated code being out of date (a model whose redirected constructor
/// no longer matches the generated class, a missing generated member).
const Set<String> _fcGeneratedCodes = <String>{
  'redirect_to_invalid_function_type',
  'redirect_to_invalid_return_type',
  'redirect_to_missing_constructor',
  'redirect_to_non_class',
  'non_abstract_class_inherits_abstract_member',
  'mixin_application_not_implemented_interface',
  'mixin_of_non_class',
};

class _FcFacts {
  _FcFacts(this.feature);

  final String feature;
  String? moduleRel;
  bool moduleExists = false;
  String? moduleFile;
  String? registerName;
  String? routesName;
  final List<String> registerNames = <String>[];
  final List<String> registerKeys = <String>[];
  String? routesKey;
  bool reexported = false;
  final List<Map<String, Object?>> registerCalls = <Map<String, Object?>>[];
  final List<Map<String, Object?>> routesUses = <Map<String, Object?>>[];
  final Set<String> routePaths = <String>{};
  final List<Map<String, Object?>> routeConstants = <Map<String, Object?>>[];
  final Map<String, Map<String, Object?>> l10nKeys =
      <String, Map<String, Object?>>{};
  final List<Map<String, Object?>> parts = <Map<String, Object?>>[];
  final List<Map<String, Object?>> generatedErrors = <Map<String, Object?>>[];
  final List<String> files = <String>[];
}

class _FcState {
  final Map<String, _FcFacts> byFeature = <String, _FcFacts>{};
  final Map<String, Set<String>> callEdges = <String, Set<String>>{};
  final List<_FcCall> registerCalls = <_FcCall>[];
  String? setupKey;
}

class _FcCall {
  _FcCall(this.facts, this.entry, this.callerKey);
  final _FcFacts facts;
  final Map<String, Object?> entry;
  final String? callerKey;
}

String _fcKey(Element element) => '${element.library?.uri}#${element.name}';

/// A call-graph key for a function or method: top-level functions as
/// `uri#name`, methods (static, instance, extension) as `uri#Owner.name`.
String? _fcExecKey(Element? element) {
  if (element is TopLevelFunctionElement) {
    return _fcKey(element);
  }
  if (element is MethodElement) {
    final Element base = element.baseElement;
    return '${base.library?.uri}#${base.enclosingElement?.name ?? '<extension>'}.${base.name}';
  }
  return null;
}

Future<int> _featureCheck(List<String> args) async {
  final List<String> features = args
      .where((String a) => !a.startsWith('--'))
      .toList();
  if (features.isEmpty) {
    stderr.writeln('fdart: feature-check takes at least one feature name.');
    return 64;
  }
  final AppContext app = AppContext.discover();
  final String featuresDir = app.path('lib/features');
  final _FcState state = _FcState();
  for (final String feature in features) {
    if (!Directory(p.join(featuresDir, feature)).existsSync()) {
      throw FdartException('lib/features/$feature does not exist.');
    }
    state.byFeature[feature] = _FcFacts(feature);
  }

  final Map<String, String> l10n = readL10nYaml(app.root);
  final String arbDirRel = l10n['arb-dir'] ?? 'lib/l10n';
  final String templateName = l10n['template-arb-file'] ?? 'app_en.arb';
  final String outputDir = l10n['output-dir'] ?? arbDirRel;
  final String outputFile =
      l10n['output-localization-file'] ?? 'app_localizations.dart';
  final String outputClass = l10n['output-class'] ?? 'AppLocalizations';
  final String generatedPath = app.path(p.join(outputDir, outputFile));
  final String generatedDir = app.path(outputDir);
  final String generatedStem = p.basenameWithoutExtension(outputFile);
  bool isL10nGenerated(String file) =>
      p.dirname(file) == generatedDir &&
      (p.basename(file) == outputFile ||
          (p.basename(file).startsWith('${generatedStem}_') &&
              file.endsWith('.dart')));
  final String libPrefix = '${app.path('lib')}${p.separator}';
  final String targetUri = generatedPath.startsWith(libPrefix)
      ? 'package:${app.packageName}/${p.relative(generatedPath, from: app.path('lib')).replaceAll(r'\', '/')}'
      : Uri.file(generatedPath).toString();
  final bool l10nGenerated = File(generatedPath).existsSync();
  final _TargetMatcher matcher = _TargetMatcher(targetUri, outputClass);
  final _FcArb arb = _FcArb.read(app.path(arbDirRel), templateName);

  final AnalysisContextCollection collection = app.openCollection(<String>[
    'lib',
  ]);
  try {
    final List<String> files = <String>{
      for (final AnalysisContext context in collection.contexts)
        ...context.contextRoot.analyzedFiles().where(
          (String f) =>
              f.endsWith('.dart') &&
              p.isWithin(app.path('lib'), f) &&
              !isL10nGenerated(f),
        ),
    }.toList()..sort();

    // Pass 1: each module's register and routes functions.
    InterfaceType? routeBaseType;
    bool routeBaseLooked = false;
    for (final _FcFacts facts in state.byFeature.values) {
      final String module = p.join(
        featuresDir,
        facts.feature,
        '${facts.feature}_module.dart',
      );
      facts.moduleRel = _fcRel(app, module);
      facts.moduleFile = module;
      facts.moduleExists = File(module).existsSync();
      if (!facts.moduleExists) continue;
      final SomeResolvedUnitResult result = await collection
          .contextFor(module)
          .currentSession
          .getResolvedUnit(module);
      if (result is! ResolvedUnitResult) continue;
      final LibraryElement library = result.libraryElement;
      final List<TopLevelFunctionElement> own = library.topLevelFunctions
          .where(
            (TopLevelFunctionElement f) => !(f.name ?? '_').startsWith('_'),
          )
          .toList();
      final List<TopLevelFunctionElement> exported = <TopLevelFunctionElement>[
        for (final LibraryElement other in library.exportedLibraries)
          ...other.topLevelFunctions.where(
            (TopLevelFunctionElement f) => !(f.name ?? '_').startsWith('_'),
          ),
      ];
      final Set<String> seen = <String>{};
      final List<TopLevelFunctionElement> all = <TopLevelFunctionElement>[
        for (final TopLevelFunctionElement f in <TopLevelFunctionElement>[
          ...own,
          ...exported,
        ])
          if (seen.add(_fcKey(f))) f,
      ];
      if (!routeBaseLooked) {
        routeBaseLooked = true;
        final SomeLibraryElementResult found = await library.session
            .getLibraryByUri('package:go_router/go_router.dart');
        if (found is LibraryElementResult) {
          final Element? routeBase = found.element.exportNamespace.get2(
            'RouteBase',
          );
          if (routeBase is ClassElement) routeBaseType = routeBase.thisType;
        }
      }
      // A routes function returns something assignable to RouteBase or to
      // Iterable<RouteBase> (a GoRoute, a StatefulShellRoute, a List<ShellRoute>).
      bool isRoutes(TopLevelFunctionElement f) {
        final DartType type = f.returnType;
        final InterfaceType? routeBase = routeBaseType;
        if (routeBase == null) {
          final String text = type.getDisplayString();
          return text.contains('RouteBase') || text.contains('GoRoute');
        }
        if (type is! InterfaceType) {
          return false;
        }
        return library.typeSystem.isAssignableTo(type, routeBase) ||
            library.typeSystem.isAssignableTo(
              type,
              library.typeProvider.iterableType(routeBase),
            );
      }

      // A register function takes the service locator first.
      bool isRegister(TopLevelFunctionElement f) {
        if (f.formalParameters.isEmpty) {
          return false;
        }
        final DartType first = f.formalParameters.first.type;
        return first is InterfaceType && first.element.name == 'GetIt';
      }

      final String camel = _fcCamel(facts.feature);
      final String pascal = _fcPascal(facts.feature);
      final List<TopLevelFunctionElement> routeFns = all
          .where(isRoutes)
          .toList();
      final List<TopLevelFunctionElement> registerFns = all
          .where((TopLevelFunctionElement f) => !isRoutes(f) && isRegister(f))
          .toList();
      TopLevelFunctionElement? pick(
        List<TopLevelFunctionElement> fns,
        String preferred,
      ) {
        for (final TopLevelFunctionElement f in fns) {
          if (f.name == preferred) {
            return f;
          }
        }
        return fns.isEmpty ? null : fns.first;
      }

      final TopLevelFunctionElement? routes = pick(routeFns, '${camel}Routes');
      final TopLevelFunctionElement? register = pick(
        registerFns,
        'register${pascal}Feature',
      );
      if (routes != null) {
        facts.routesName = routes.name;
        facts.routesKey = _fcKey(routes);
        if (!own.contains(routes)) facts.reexported = true;
      }
      if (register != null) {
        facts.registerName = register.name;
        // The preferred function first, then the others in declaration order.
        for (final TopLevelFunctionElement f in <TopLevelFunctionElement>[
          register,
          ...registerFns.where((TopLevelFunctionElement f) => f != register),
        ]) {
          facts.registerNames.add(f.name ?? '');
          facts.registerKeys.add(_fcKey(f));
          if (!own.contains(f)) facts.reexported = true;
        }
      }
    }

    // Pass 2: every file under lib/.
    // A function can belong to several features (a module that re-exports
    // another feature's module): every one of them is credited.
    final Map<String, List<_FcFacts>> byRegisterKey =
        <String, List<_FcFacts>>{};
    final Map<String, List<_FcFacts>> byRoutesKey = <String, List<_FcFacts>>{};
    for (final _FcFacts f in state.byFeature.values) {
      for (final String key in f.registerKeys) {
        byRegisterKey.putIfAbsent(key, () => <_FcFacts>[]).add(f);
      }
      final String? routesKey = f.routesKey;
      if (routesKey != null) {
        byRoutesKey.putIfAbsent(routesKey, () => <_FcFacts>[]).add(f);
      }
    }
    bool analyzed = true;
    for (final String file in files) {
      final SomeResolvedUnitResult result = await collection
          .contextFor(file)
          .currentSession
          .getResolvedUnit(file);
      if (result is! ResolvedUnitResult) {
        analyzed = false;
        continue;
      }
      final String rel = _fcRel(app, file);
      _FcFacts? owner;
      final String inFeatures = p.relative(file, from: featuresDir);
      if (!inFeatures.startsWith('..')) {
        owner = state.byFeature[p.split(inFeatures).first];
      }
      owner?.files.add(rel);
      final _FcVisitor visitor = _FcVisitor(
        unit: result,
        root: app.root,
        rel: rel,
        state: state,
        owner: owner,
        byRegisterKey: byRegisterKey,
        byRoutesKey: byRoutesKey,
        matcher: matcher,
        arb: arb,
        isModuleFile: owner != null && file == owner.moduleFile,
      );
      result.unit.accept(visitor);
      if (owner != null) {
        _fcPartsAndErrors(app, result, file, rel, owner);
      }
    }

    // The register calls that setupServiceLocator reaches, through any chain of
    // top-level functions.
    final Set<String> reachable = <String>{};
    final String? setup = state.setupKey;
    if (setup != null) {
      final List<String> queue = <String>[setup];
      while (queue.isNotEmpty) {
        final String key = queue.removeLast();
        if (!reachable.add(key)) continue;
        queue.addAll(state.callEdges[key] ?? const <String>{});
      }
    }
    for (final _FcCall call in state.registerCalls) {
      call.entry['fromSetup'] =
          call.callerKey != null && reachable.contains(call.callerKey);
    }

    final List<Map<String, Object?>> out = <Map<String, Object?>>[
      for (final String feature in features)
        _fcFeatureJson(
          state.byFeature[feature]!,
          app,
          l10nGenerated,
          outputClass,
          arb,
          analyzed,
        ),
    ];
    stdout.writeln(
      const JsonEncoder.withIndent(
        '  ',
      ).convert(<String, Object?>{'features': out}),
    );
    return 0;
  } finally {
    await collection.dispose();
  }
}

String _fcRel(AppContext app, String file) =>
    p.relative(file, from: app.root).replaceAll(r'\', '/');

String _fcPascal(String snake) => snake
    .split('_')
    .where((String w) => w.isNotEmpty)
    .map((String w) => w[0].toUpperCase() + w.substring(1))
    .join();

String _fcCamel(String snake) {
  final String pascal = _fcPascal(snake);
  return pascal.isEmpty
      ? pascal
      : pascal[0].toLowerCase() + pascal.substring(1);
}

Map<String, Object?> _fcFeatureJson(
  _FcFacts f,
  AppContext app,
  bool l10nGenerated,
  String outputClass,
  _FcArb arb,
  bool analyzed,
) {
  final List<Map<String, Object?>> keys = f.l10nKeys.values.toList()
    ..sort(
      (Map<String, Object?> a, Map<String, Object?> b) =>
          (a['name']! as String).compareTo(b['name']! as String),
    );
  return <String, Object?>{
    'feature': f.feature,
    'analyzed': analyzed,
    'module': <String, Object?>{
      'file': f.moduleRel,
      'exists': f.moduleExists,
      'registerFunction': f.registerName,
      'registerFunctions': f.registerNames,
      'routesFunction': f.routesName,
      'reexported': f.reexported,
    },
    'registerCalls': f.registerCalls,
    'routesUses': f.routesUses,
    'routePaths': f.routePaths.toList()..sort(),
    'routeConstants': f.routeConstants,
    'l10n': <String, Object?>{
      'class': outputClass,
      'generated': l10nGenerated,
      'templateFound': arb.templateFound,
      'locales': arb.locales,
      'fallbacks': arb.fallbacks,
      'keys': keys,
    },
    'parts': f.parts,
    'generatedErrors': f.generatedErrors,
    'files': f.files,
  };
}

/// The ARB files of the app: the keys of the template and of every locale.
class _FcArb {
  _FcArb(this.templateFound, this.templateKeys, this.byLocale, this.fallbacks);

  final bool templateFound;
  final Set<String> templateKeys;
  final Map<String, Set<String>> byLocale;

  /// For each locale with a country or script part (`fr_CA`, `zh_Hant_TW`), the
  /// locales of the app it falls back to, most specific first (`zh_Hant`, `zh`).
  /// gen-l10n resolves a regional message through them, so an override-only
  /// regional file is complete. An empty list: only the template is behind it.
  final Map<String, List<String>> fallbacks;

  List<String> get locales => byLocale.keys.toList()..sort();

  static _FcArb read(String dir, String templateName) {
    final Directory directory = Directory(dir);
    final Map<String, Set<String>> byLocale = <String, Set<String>>{};
    Set<String> template = <String>{};
    bool found = false;
    if (directory.existsSync()) {
      final List<File> arbs =
          directory
              .listSync()
              .whereType<File>()
              .where((File f) => f.path.endsWith('.arb'))
              .toList()
            ..sort((File a, File b) => a.path.compareTo(b.path));
      final Map<File, Set<String>> keysOf = <File, Set<String>>{};
      final Map<File, String?> declaredOf = <File, String?>{};
      for (final File file in arbs) {
        Set<String> keys = <String>{};
        String? declared;
        try {
          final Object? json = jsonDecode(file.readAsStringSync());
          if (json is Map<String, Object?>) {
            keys = json.keys.where((String k) => !k.startsWith('@')).toSet();
            final Object? locale = json['@@locale'];
            if (locale is String && locale.isNotEmpty) declared = locale;
          }
        } on FormatException {
          // An unreadable ARB file is farb's concern, not this check's.
        }
        keysOf[file] = keys;
        declaredOf[file] = declared;
      }
      // The template's file name minus its locale (`app_localizations_en` ->
      // `app_localizations_`): what is left of another file's name is its locale.
      final String templateStem = p.basenameWithoutExtension(templateName);
      String? templateLocale;
      for (final File file in arbs) {
        if (p.basename(file.path) == templateName) {
          templateLocale = declaredOf[file];
        }
      }
      String prefix = '';
      if (templateLocale != null && templateStem.endsWith('_$templateLocale')) {
        prefix = templateStem.substring(
          0,
          templateStem.length - templateLocale.length,
        );
      } else if (templateStem.contains('_')) {
        prefix = templateStem.substring(0, templateStem.lastIndexOf('_') + 1);
      }
      for (final File file in arbs) {
        final String stem = p.basenameWithoutExtension(file.path);
        String locale = declaredOf[file] ?? '';
        if (locale.isEmpty) {
          if (stem.startsWith(prefix) && stem.length > prefix.length) {
            locale = stem.substring(prefix.length);
          } else {
            final int underscore = stem.lastIndexOf('_');
            locale = underscore >= 0 ? stem.substring(underscore + 1) : stem;
          }
        }
        final Set<String> keys = keysOf[file]!;
        byLocale[locale] = keys;
        if (p.basename(file.path) == templateName) {
          template = keys;
          found = true;
        }
      }
    }
    final Map<String, List<String>> fallbacks = <String, List<String>>{};
    for (final String locale in byLocale.keys) {
      final List<String> parts = locale.split(RegExp('[_-]'));
      if (parts.length < 2) continue;
      final List<String> chain = <String>[];
      for (int length = parts.length - 1; length >= 1; length--) {
        final String base = parts.sublist(0, length).join('_');
        for (final String candidate in byLocale.keys) {
          if (candidate != locale && candidate.replaceAll('-', '_') == base) {
            chain.add(candidate);
          }
        }
      }
      fallbacks[locale] = chain;
    }
    return _FcArb(found, template, byLocale, fallbacks);
  }
}

/// `part` directives (is the file there?) and analyzer errors that follow from
/// out-of-date generated code, for one file of a feature.
void _fcPartsAndErrors(
  AppContext app,
  ResolvedUnitResult result,
  String file,
  String rel,
  _FcFacts owner,
) {
  for (final Directive directive in result.unit.directives) {
    if (directive is! PartDirective) continue;
    final String? uri = directive.uri.stringValue;
    if (uri == null || uri.startsWith('dart:')) continue;
    final String? path = uri.startsWith('package:')
        ? null
        : p.normalize(p.join(p.dirname(file), uri));
    owner.parts.add(<String, Object?>{
      'file': rel,
      'uri': uri,
      'exists': path == null ? true : File(path).existsSync(),
      'generated': RegExp(r'\.[a-z_]+\.dart$').hasMatch(uri),
    });
  }
  final bool inGeneratedFile = RegExp(r'\.[a-z_]+\.dart$').hasMatch(rel);
  final bool hasGeneratedPart = owner.parts.any(
    (Map<String, Object?> part) =>
        part['file'] == rel && part['generated'] == true,
  );
  for (final Diagnostic d in result.diagnostics) {
    if (d.severity != Severity.error) continue;
    final String code = d.diagnosticCode.lowerCaseName;
    final bool mentionsGenerated =
        d.message.contains(r'_$') ||
        d.message.contains('.freezed.dart') ||
        d.message.contains('.g.dart');
    if (!(inGeneratedFile ||
        mentionsGenerated ||
        (hasGeneratedPart && _fcGeneratedCodes.contains(code)))) {
      continue;
    }
    owner.generatedErrors.add(<String, Object?>{
      'file': rel,
      'line': result.lineInfo.getLocation(d.offset).lineNumber,
      'code': code,
      'message': d.message,
    });
  }
}

class _FcVisitor extends RecursiveAstVisitor<void> {
  _FcVisitor({
    required this.unit,
    required this.root,
    required this.rel,
    required this.state,
    required this.owner,
    required this.byRegisterKey,
    required this.byRoutesKey,
    required this.matcher,
    required this.arb,
    required this.isModuleFile,
  });

  final ResolvedUnitResult unit;
  final String root;
  final String rel;
  final _FcState state;
  final _FcFacts? owner;
  final Map<String, List<_FcFacts>> byRegisterKey;
  final Map<String, List<_FcFacts>> byRoutesKey;
  final _TargetMatcher matcher;
  final _FcArb arb;
  final bool isModuleFile;

  bool get _inFeatureSource =>
      owner != null && !RegExp(r'\.[a-z_]+\.dart$').hasMatch(rel);

  int _line(int offset) => unit.lineInfo.getLocation(offset).lineNumber;

  /// The top-level function or method that contains [node], as a call-graph key.
  String? _callerKey(AstNode node) {
    for (AstNode? n = node; n != null; n = n.parent) {
      if (n is FunctionDeclaration && n.parent is CompilationUnit) {
        return '${unit.libraryElement.uri}#${n.name.lexeme}';
      }
      if (n is MethodDeclaration) {
        return _fcExecKey(n.declaredFragment?.element);
      }
    }
    return null;
  }

  /// Doc comments are text: `[Routes.settings]` there is not a use.
  @override
  void visitComment(Comment node) {}

  @override
  void visitFunctionDeclaration(FunctionDeclaration node) {
    if (node.parent is CompilationUnit &&
        node.name.lexeme == 'setupServiceLocator' &&
        rel == 'lib/core/di/service_locator.dart') {
      state.setupKey = '${unit.libraryElement.uri}#setupServiceLocator';
    }
    super.visitFunctionDeclaration(node);
  }

  bool _inRoutesArgument(AstNode node) {
    for (AstNode? n = node.parent; n != null; n = n.parent) {
      if (n is NamedArgument && n.name.lexeme == 'routes') {
        return true;
      }
    }
    return false;
  }

  /// A call, or a tear-off that is later called, of [key] from [node].
  void _recordUse(String key, AstNode node, {required bool tearOff}) {
    final String? caller = _callerKey(node);
    if (caller != null) {
      state.callEdges.putIfAbsent(caller, () => <String>{}).add(key);
    }
    if (caller == key) return;
    final List<_FcFacts>? registers = byRegisterKey[key];
    if (registers != null) {
      for (final _FcFacts register in registers) {
        final Map<String, Object?> entry = <String, Object?>{
          'function': key.split('#').last,
          'file': rel,
          'line': _line(node.offset),
          'caller': caller?.split('#').last,
          'fromSetup': false,
          if (tearOff) 'tearOff': true,
        };
        register.registerCalls.add(entry);
        state.registerCalls.add(_FcCall(register, entry, caller));
      }
    }
    final List<_FcFacts>? routesFeatures = byRoutesKey[key];
    if (routesFeatures != null) {
      final AstNode? parent = node.parent;
      // A call whose result is dropped does not put the routes anywhere.
      final bool used =
          tearOff || (parent != null && parent is! ExpressionStatement);
      for (final _FcFacts routes in routesFeatures) {
        // The feature's own files do not place its routes anywhere.
        if (routes == owner) continue;
        routes.routesUses.add(<String, Object?>{
          'file': rel,
          'line': _line(node.offset),
          'spread': parent is SpreadElement,
          'used': used,
          'inRoutesArgument': _inRoutesArgument(node),
          if (tearOff) 'tearOff': true,
        });
      }
    }
  }

  @override
  void visitMethodInvocation(MethodInvocation node) {
    final String? key = _fcExecKey(node.methodName.element);
    if (key != null) _recordUse(key, node, tearOff: false);
    super.visitMethodInvocation(node);
  }

  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    if (_inFeatureSource &&
        node.constructorName.type.name.lexeme == 'GoRoute') {
      for (final Argument argument in node.argumentList.arguments) {
        if (argument is NamedArgument && argument.name.lexeme == 'path') {
          final String? value = _stringValue(argument.argumentExpression);
          if (value != null) owner!.routePaths.add(value);
        }
      }
    }
    super.visitInstanceCreationExpression(node);
  }

  String? _stringValue(Expression expression) {
    if (expression is StringLiteral) {
      return expression.stringValue;
    }
    final Element? element = expression is PrefixedIdentifier
        ? expression.identifier.element
        : expression is SimpleIdentifier
        ? expression.element
        : null;
    if (element is GetterElement) {
      return element.variable.computeConstantValue()?.toStringValue();
    }
    if (element is VariableElement) {
      return element.computeConstantValue()?.toStringValue();
    }
    return null;
  }

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (_inFeatureSource && node.prefix.name == 'Routes') {
      final Element? prefix = node.prefix.element;
      final bool routesClass =
          prefix == null || (prefix is ClassElement && prefix.name == 'Routes');
      if (routesClass) {
        final Element? member = node.identifier.element;
        String? value;
        if (member is GetterElement) {
          value = member.variable.computeConstantValue()?.toStringValue();
        } else if (member is VariableElement) {
          value = member.computeConstantValue()?.toStringValue();
        }
        owner!.routeConstants.add(<String, Object?>{
          'name': node.identifier.name,
          'file': rel,
          'line': _line(node.offset),
          'prefixResolved': prefix != null,
          'exists': member != null,
          'value': value,
        });
      }
    }
    super.visitPrefixedIdentifier(node);
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    // A register or routes function referenced without being invoked here (in a
    // list that is iterated, as a callback): a tear-off, a use from this function.
    final Element? referenced = node.element;
    if (referenced is TopLevelFunctionElement && !node.inDeclarationContext()) {
      final AstNode? parent = node.parent;
      final bool invoked =
          parent is MethodInvocation && parent.methodName == node;
      final String key = _fcKey(referenced);
      if (!invoked &&
          (byRegisterKey.containsKey(key) || byRoutesKey.containsKey(key)) &&
          node.thisOrAncestorOfType<Directive>() == null) {
        _recordUse(key, node, tearOff: true);
      }
    }
    if (_inFeatureSource &&
        !node.inDeclarationContext() &&
        !_fcNonKeys.contains(node.name)) {
      final Element? element = node.element;
      if (element != null) {
        if (matcher.isTargetMember(element) &&
            (element is GetterElement || element is MethodElement) &&
            !((element as ExecutableElement).isStatic)) {
          _addKey(node, resolved: true);
        }
      } else if (_receiverIsTarget(node)) {
        _addKey(node, resolved: false);
      }
    }
    super.visitSimpleIdentifier(node);
  }

  void _addKey(SimpleIdentifier node, {required bool resolved}) {
    final String name = node.name;
    final Map<String, Object?>? seen = owner!.l10nKeys[name];
    if (seen != null) {
      // A key that resolves anywhere is resolved; an unresolved use is kept
      // when no resolved use exists.
      if (resolved) seen['resolved'] = true;
      return;
    }
    final List<String> missingIn = <String>[
      for (final MapEntry<String, Set<String>> locale in arb.byLocale.entries)
        if (!locale.value.contains(name)) locale.key,
    ]..sort();
    owner!.l10nKeys[name] = <String, Object?>{
      'name': name,
      'resolved': resolved,
      'inTemplate': arb.templateKeys.contains(name),
      'missingIn': missingIn,
      'file': rel,
      'line': _line(node.offset),
    };
  }

  /// `x.key`, `x.key(...)` where x has the localization class (or a subtype of
  /// it) as its static type: a member the class does not have. A `dynamic`
  /// receiver proves nothing and is skipped.
  bool _receiverIsTarget(SimpleIdentifier node) {
    final AstNode? parent = node.parent;
    DartType? type;
    if (parent is PrefixedIdentifier && parent.identifier == node) {
      type = parent.prefix.staticType;
    } else if (parent is PropertyAccess && parent.propertyName == node) {
      type = parent.realTarget.staticType;
    } else if (parent is MethodInvocation && parent.methodName == node) {
      type = parent.realTarget?.staticType;
    }
    if (type is! InterfaceType) {
      return false;
    }
    return matcher.isTargetOrSubtype(type.element);
  }
}
