import 'dart:io';

import 'package:analyzer/dart/analysis/analysis_context_collection.dart';
import 'package:analyzer/dart/analysis/results.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/dart/element/element.dart';
import 'package:analyzer/diagnostic/diagnostic.dart' show Severity;

/// What the resolved walk of a file found that could put a sender's text
/// into a refusal, each as `<file>:<offset>: <source>`.
final class RefusalSites {
  /// Each construction or tear-off of a `FormatException` or a subtype,
  /// `JsonFieldException` included.
  final built = <String>[];

  /// Each `String` handed to checked_json that is not a plain literal; each
  /// `WantedPhrase` handed to it that is not a `WantedValue`'s phrase in the
  /// boundary file; and each `WantedPhrase` written outside the boundary
  /// file, or in it from anything but a literal.
  final textNotChosenByCode = <String>[];

  /// Each checked_json function or method torn off rather than called, so
  /// that what it is later handed can't be seen here.
  final tornOff = <String>[];

  /// Each phrase the boundary file hands checked_json from a `WantedValue`.
  final phrases = <String>[];

  /// Each literal the boundary file writes a `WantedPhrase` from.
  final phrasesWritten = <String>[];
}

/// [paths], each an absolute path to a Dart file inside this package,
/// walked with full type resolution. [isBoundary] says which file may build
/// a refusal and hand checked_json a `WantedValue`'s phrase. It and every
/// site recorded see a path in its URI form, separated by `/` on any
/// platform.
Future<RefusalSites> resolvedRefusalSites(
  List<String> paths, {
  required bool Function(String path) isBoundary,
}) async {
  final sites = RefusalSites();
  final collection = AnalysisContextCollection(includedPaths: paths);
  for (final path in paths) {
    final result = await collection
        .contextFor(path)
        .currentSession
        .getResolvedUnit(path);
    if (result is! ResolvedUnitResult) {
      throw StateError('$path did not resolve');
    }
    final errors = [
      for (final d in result.diagnostics)
        if (d.severity == Severity.error) d.message,
    ];
    if (errors.isNotEmpty) throw StateError('$path has errors: $errors');
    final slashed = Uri.file(path).path;
    result.unit.accept(_Walk(slashed, isBoundary(slashed), sites));
  }
  return sites;
}

/// checked_json's functions that read text and return a value, never a
/// refusal, so what they are handed can't reach a refusal's message.
const _neverRefuses = {'isInterchangeText', 'replaceNonInterchangeCharacters'};

/// checked_json's readers that take a key from data and name it in a
/// refusal by its position among the fields, never by its text.
const _namesKeyByPosition = {'valueAtKeyFromData'};

bool _fromCheckedJson(Element? e) {
  final uri = e?.library?.uri;
  return uri != null &&
      uri.scheme == 'package' &&
      uri.pathSegments.first == 'checked_json';
}

bool _isFormatException(InterfaceElement? c) =>
    c != null &&
    (c.name == 'FormatException' ||
        c.allSupertypes.any((t) => t.element.name == 'FormatException'));

final class _Walk extends RecursiveAstVisitor<void> {
  _Walk(this.path, this.isBoundary, this.sites);

  final String path;
  final bool isBoundary;
  final RefusalSites sites;

  String _at(AstNode node) => '$path:${node.offset}: ${node.toSource()}';

  // Every construction and constructor tear-off names its constructor here,
  // however it is spelled: with or without `new` or `const`, an import
  // prefix, or a named constructor.
  @override
  void visitConstructorName(ConstructorName node) {
    if (_isFormatException(node.element?.enclosingElement)) {
      sites.built.add(_at(node.parent ?? node));
    }
    super.visitConstructorName(node);
  }

  @override
  void visitArgumentList(ArgumentList node) {
    for (final argument in node.arguments) {
      final parameter = argument.correspondingParameter;
      if (!_fromCheckedJson(parameter) ||
          parameter == null ||
          _neverRefuses.contains(parameter.enclosingElement?.name) ||
          _namesKeyByPosition.contains(parameter.enclosingElement?.name)) {
        continue;
      }
      final value = argument.argumentExpression;
      if (parameter.type.element?.name == 'WantedPhrase') {
        if (isBoundary && _isWantedPhrase(value)) {
          sites.phrases.add(_at(value));
        } else {
          sites.textNotChosenByCode.add(_at(value));
        }
      } else if (parameter.type.isDartCoreString) {
        final writesPhrase =
            parameter.enclosingElement?.enclosingElement?.name ==
            'WantedPhrase';
        final literal =
            value is SimpleStringLiteral ||
            value is AdjacentStrings &&
                value.strings.every((s) => s is SimpleStringLiteral);
        if (writesPhrase && isBoundary && literal) {
          sites.phrasesWritten.add(_at(value));
        } else if (writesPhrase ||
            isBoundary ||
            value is! SimpleStringLiteral) {
          sites.textNotChosenByCode.add(_at(value));
        }
      }
    }
    super.visitArgumentList(node);
  }

  /// Whether [e] is `<a WantedValue>.phrase`.
  static bool _isWantedPhrase(Expression e) {
    final (target, name) = switch (e) {
      PrefixedIdentifier(:final prefix, :final identifier) => (
        prefix,
        identifier.name,
      ),
      PropertyAccess(:final target?, :final propertyName) => (
        target,
        propertyName.name,
      ),
      _ => (null, null),
    };
    return name == 'phrase' &&
        target?.staticType?.element?.name == 'WantedValue';
  }

  @override
  void visitSimpleIdentifier(SimpleIdentifier node) {
    final element = node.element;
    final called = switch (node.parent) {
      MethodInvocation(:final methodName) => methodName == node,
      _ => false,
    };
    if (!called &&
        _fromCheckedJson(element) &&
        !_neverRefuses.contains(element?.name) &&
        (element is MethodElement || element is TopLevelFunctionElement)) {
      sites.tornOff.add(_at(node.parent ?? node));
    }
    super.visitSimpleIdentifier(node);
  }
}

/// Every Dart file under [dir], as an absolute path.
List<String> dartFilesUnder(String dir) => [
  for (final f in Directory(dir).absolute.listSync(recursive: true))
    if (f is File && f.path.endsWith('.dart')) f.absolute.path,
];
