// A refusal names the field and what was wrong with it, never the value or
// key it refused: those can be any text a sender chose, a token included,
// and an exception's message reaches logs the logbook's readers don't.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

const _secret = 'SECRET';

const _pinned = {
  'mustEqual': {'channel': 'C1'},
};

/// Every `FormatException(...)` and every `JsonFieldException(...)` whose
/// field isn't a plain literal, built in the source it visits.
final class _ExceptionsBuilt extends RecursiveAstVisitor<void> {
  final formatExceptions = <String>[];
  final fieldsNotLiteral = <String>[];

  void _built(String type, ArgumentList arguments, AstNode node) {
    switch (type) {
      case 'FormatException':
        formatExceptions.add(node.toSource());
      case 'JsonFieldException'
          when arguments.arguments.first is! SimpleStringLiteral:
        fieldsNotLiteral.add(node.toSource());
    }
  }

  // With `new` or `const` written, a constructor call parses as this.
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    _built(node.constructorName.type.name.lexeme, node.argumentList, node);
    super.visitInstanceCreationExpression(node);
  }

  // Without type information, `FormatException('x')` parses as a call.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    if (node.target == null) {
      _built(node.methodName.name, node.argumentList, node);
    }
    super.visitMethodInvocation(node);
  }
}

void main() {
  final refusals = <String, void Function()>{
    'an unknown endpoint case': () =>
        decodeReplyEndpoint({'case': _secret}, 'endpoint'),
    'a key an endpoint never writes': () => decodeReplyEndpoint({
      'case': 'through-driver-to-address',
      'address': 'x',
      _secret: 1,
    }, 'endpoint'),
    'an endpoint path': () => decodeReplyEndpoint({
      'case': 'with-pinned-body-fields',
      'origin': 'https://a.example',
      'path': '/a?sig=$_secret',
      'pinned': _pinned,
    }, 'endpoint'),
    'an unknown posted message case': () =>
        decodePostedMessage({'case': _secret}, 'posted'),
    'a key a posted message never writes': () => decodePostedMessage({
      'case': 'with-pinned-body-fields',
      'pinned': _pinned,
      'id': '1',
      _secret: 1,
    }, 'posted'),
    'a field to equal that is not a string': () => decodePinnedBodyFields({
      'mustEqual': {_secret: 1},
    }, 'pinned'),
    'a key pinned fields never write': () =>
        decodePinnedBodyFields({..._pinned, _secret: 1}, 'pinned'),
    'names out of order': () => decodePinnedBodyFields({
      ..._pinned,
      'mustBeAbsent': ['${_secret}b', '${_secret}a'],
    }, 'pinned'),
    'a key reply content never writes': () =>
        decodeReplyContent({'text': 'hi', _secret: 1}, 'content'),
    'a key a send never writes': () =>
        decodeSendToAddress({_secret: 1}, 'send'),
    'an address to send to': () => decodeSendToAddress({
      'address': _secret,
      'key': 'k',
      'pieces': ['hi'],
    }, 'send'),
    'an unknown UserSaid shape': () =>
        UserSaid.fromJson(JsonObject.of({'shape': _secret})),
    'a key UserSaid never writes': () => UserSaid.fromJson(
      JsonObject.of({'shape': UserSaid.shapeName, _secret: 1}),
    ),
    'an unknown change': () =>
        WhatChanged.fromJson(JsonObject.of({'shape': _secret})),
    'a key a change never writes': () => WhatChanged.fromJson(
      JsonObject.of({'shape': Deleted.shapeName, _secret: 1}),
    ),
    'an unknown quoted author': () =>
        QuotedAuthor.fromJson(JsonObject.of({'shape': _secret})),
    'a key a quoted author never writes': () => QuotedAuthor.fromJson(
      JsonObject.of({'shape': 'UnknownAuthor', _secret: 1}),
    ),
    'a key a quote never writes': () =>
        Quote.fromJson(JsonObject.of({_secret: 1})),
  };

  group('a refusal never repeats what it refused:', () {
    for (final MapEntry(key: what, value: refuse) in refusals.entries) {
      test(what, () {
        expect(
          refuse,
          throwsA(
            isA<FormatException>()
                .having((e) => e.toString(), 'text', isNot(contains(_secret)))
                .having((e) => e.source, 'source', isNull),
          ),
        );
      });
    }
  });

  test('only refused.dart builds a FormatException, and every '
      'JsonFieldException names its field with a literal', () {
    final elsewhere = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final built = _ExceptionsBuilt();
      parseString(
        content: file.readAsStringSync(),
        throwIfDiagnostics: false,
      ).unit.accept(built);
      elsewhere.addAll([
        if (!file.path.endsWith('/src/refused.dart'))
          for (final e in built.formatExceptions) '${file.path}: $e',
        for (final e in built.fieldsNotLiteral) '${file.path}: $e',
      ]);
    }
    expect(elsewhere, isEmpty);
  });
}
