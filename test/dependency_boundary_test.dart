import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:test/test.dart';

/// Every URI a source's directives name, in every branch, as written.
///
/// Read from the parse tree, which knows comments, strings and metadata, so
/// none of them can hide a directive or cut one short. The tree keeps every
/// branch of a conditional import (the element model keeps only the one it
/// picked), and `import 'stub.dart' if (dart.library.io) 'dart:io';` names
/// both.
Iterable<StringLiteral> directiveUris(String source) sync* {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  // Over every directive, unfiltered and exhaustive, so a new kind of
  // directive stops this compiling.
  for (final directive in unit.directives) {
    yield* switch (directive) {
      NamespaceDirective(:final uri, :final configurations) => [
        uri,
        for (final branch in configurations) branch.uri,
      ],
      PartDirective(:final uri) => [uri],
      LibraryDirective() || PartOfDirective() => const <StringLiteral>[],
    };
  }
}

/// A vocabulary may depend only on other vocabularies, `checked_json`, and
/// the leaf type packages `is_content_id`, `is_media_type` and
/// `is_unicode_text`.
bool _allowedPackage(String name) =>
    name.endsWith('_vocabulary') ||
    name == 'checked_json' ||
    name == 'is_content_id' ||
    name == 'is_media_type' ||
    name == 'is_unicode_text';

const _nodeVocabulary = 'is_node_vocabulary';

/// The only names this package takes from [_nodeVocabulary].
const _fromNodeVocabulary = {'ActorId', 'EntryId', 'TrajectoryId'};

/// Every directive in [source] naming [_nodeVocabulary] that takes more than
/// [_fromNodeVocabulary], or isn't narrowed by a `show` at all.
Iterable<String> _wideNodeVocabularyImports(String source) sync* {
  final unit = parseString(content: source, throwIfDiagnostics: false).unit;
  for (final directive in unit.directives.whereType<NamespaceDirective>()) {
    final target = directive.uri.stringValue;
    if (target == null) continue;
    final uri = Uri.parse(target);
    if (uri.scheme != 'package' || uri.pathSegments.first != _nodeVocabulary) {
      continue;
    }
    final shown = {
      for (final combinator in directive.combinators)
        if (combinator is ShowCombinator)
          for (final name in combinator.shownNames) name.name,
    };
    final narrowed =
        directive is ImportDirective &&
        directive.combinators.every((c) => c is ShowCombinator) &&
        shown.isNotEmpty &&
        _fromNodeVocabulary.containsAll(shown);
    if (!narrowed) yield directive.toSource();
  }
}

bool _allowed(String target) {
  final uri = Uri.parse(target);
  return switch (uri.scheme) {
    'dart' => target == 'dart:core' || target == 'dart:convert',
    'package' => _allowedPackage(uri.pathSegments.first),
    '' => !uri.isAbsolute && !uri.pathSegments.contains('..'),
    _ => false,
  };
}

void main() {
  test('the vocabulary imports only dart:core, dart:convert and other '
      'vocabularies', () {
    final violations = <String>[];
    for (final file in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!file.path.endsWith('.dart')) continue;
      for (final literal in directiveUris(file.readAsStringSync())) {
        // Null when the URI is not one plain string, so cannot be checked.
        final target = literal.stringValue;
        if (target == null || !_allowed(target)) {
          violations.add('${file.path}: ${target ?? literal.toSource()}');
        }
      }
    }
    expect(
      violations,
      isEmpty,
      reason: 'a vocabulary holds types and does nothing',
    );
  });

  test('is_node_vocabulary is imported for ActorId, EntryId and TrajectoryId alone, and never '
      're-exported', () {
    final violations = [
      for (final file in Directory(
        'lib',
      ).listSync(recursive: true).whereType<File>())
        if (file.path.endsWith('.dart'))
          for (final wide in _wideNodeVocabularyImports(
            file.readAsStringSync(),
          ))
            '${file.path}: $wide',
    ];
    expect(violations, isEmpty);
  });

  test('a wide or re-exported is_node_vocabulary directive is caught', () {
    expect(
      _wideNodeVocabularyImports(
        "import 'package:is_node_vocabulary/is_node_vocabulary.dart';",
      ),
      hasLength(1),
    );
    expect(
      _wideNodeVocabularyImports(
        "import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId, TurnId;",
      ),
      hasLength(1),
    );
    expect(
      _wideNodeVocabularyImports(
        "import 'package:is_node_vocabulary/is_node_vocabulary.dart' hide TurnId;",
      ),
      hasLength(1),
    );
    expect(
      _wideNodeVocabularyImports(
        "export 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;",
      ),
      hasLength(1),
    );
    expect(
      _wideNodeVocabularyImports(
        "import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;",
      ),
      isEmpty,
    );
  });
}
