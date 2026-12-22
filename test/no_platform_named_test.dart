// No platform is named in this package's code, so a program built on it
// knows nothing about any platform when it is compiled: a platform's name
// is data, from a relay or a signed-off shape.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:test/test.dart';

/// Every platform a connector exists for, or is planned, as its name is
/// written.
const _platforms = {
  'github',
  'share-point',
  'slack',
  'teams',
  'whatsapp',
  'whatsapp-linked',
  'xflow',
};

final class _Literals extends RecursiveAstVisitor<void> {
  final found = <String>[];

  @override
  void visitSimpleStringLiteral(SimpleStringLiteral node) {
    found.add(node.value);
    super.visitSimpleStringLiteral(node);
  }
}

void main() {
  test('no string in lib names a platform', () {
    final named = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final literals = _Literals();
      parseString(
        content: file.readAsStringSync(),
        throwIfDiagnostics: false,
      ).unit.accept(literals);
      for (final literal in literals.found) {
        if (_platforms.contains(literal.toLowerCase())) {
          named.add('${file.path}: $literal');
        }
      }
    }
    expect(named, isEmpty);
  });
}
