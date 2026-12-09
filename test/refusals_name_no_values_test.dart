// A refusal names the field and what was wrong with it, never the value or
// key it refused: those can be any text a sender chose, a token included,
// and an exception's message reaches logs the logbook's readers don't.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_shapes/is_shapes.dart' show ActorId;
import 'package:test/test.dart';

const _secret = 'SECRET';

const _pinned = {
  'mustEqual': {'channel': 'C1'},
};

/// Every `FormatException(...)`, and every `JsonFieldException(...)` with an
/// argument that isn't a plain literal, built in the source it visits, with
/// or without an import prefix.
final class _ExceptionsBuilt extends RecursiveAstVisitor<void> {
  final formatExceptions = <String>[];
  final fieldsNotLiteral = <String>[];

  void _built(String type, ArgumentList arguments, AstNode node) {
    switch (type) {
      case 'FormatException':
        formatExceptions.add(node.toSource());
      case 'JsonFieldException'
          when !arguments.arguments.every((a) => a is SimpleStringLiteral):
        fieldsNotLiteral.add(node.toSource());
    }
  }

  // With `new` or `const` written, a constructor call parses as this.
  // Unresolved, `const JsonFieldException.at(...)` reads the class as an
  // import prefix and `at` as the type, so the prefix is checked too.
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.constructorName.type;
    if (type.importPrefix case final prefix?) {
      _built(prefix.name.lexeme, node.argumentList, node);
    }
    _built(type.name.lexeme, node.argumentList, node);
    super.visitInstanceCreationExpression(node);
  }

  // Without type information, a construction parses as a call:
  // `FormatException('x')`, `core.FormatException('x')` on the prefix,
  // `JsonFieldException.at(...)` on the class, and
  // `checked.JsonFieldException.at(...)` on the prefixed class. So the
  // method's name and the class's are both checked.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    switch (node.target) {
      case null:
        _built(node.methodName.name, node.argumentList, node);
      case SimpleIdentifier(:final name):
        _built(name, node.argumentList, node);
        _built(node.methodName.name, node.argumentList, node);
      case PrefixedIdentifier(:final identifier):
        _built(identifier.name, node.argumentList, node);
    }
    super.visitMethodInvocation(node);
  }
}

/// An object nested one level past what `checked_json` holds, each level
/// under the key [_secret].
Map<String, Object?> _tooDeep() {
  Map<String, Object?> m = {};
  for (var i = 0; i <= jsonObjectNestingLimit; i++) {
    m = {_secret: m};
  }
  return m;
}

final _driverEndpoint = RepliesThroughDriverToAddress(
  AddressInExternalSystem.parse('teams:19:abc@thread.v2')!,
);

final _quote = Quote(
  source: SourceMessageId.parse('1')!,
  author: const UnknownAuthor(null),
);

/// For each decoder, what its encoder wrote for a valid value, and the
/// decoder. Each decodes as it is, so with one key added, that key is the
/// only thing a refusal can be refusing.
final _valid = <String, (JsonObject, void Function(JsonObject))>{
  'an endpoint': (
    encodeReplyEndpoint(_driverEndpoint),
    (j) => decodeReplyEndpoint(j, 'endpoint'),
  ),
  'a posted message': (
    encodePostedMessage(
      PostedThroughDriverToAddress.answering(
        _driverEndpoint,
        SourceMessageId.parse('2')!,
      ),
    ),
    (j) => decodePostedMessage(j, 'posted'),
  ),
  'pinned fields': (
    encodePinnedBodyFields(
      PinnedBodyFields.pinning({
        BodyFieldName.parse('channel')!: 'C1',
      }, textField: BodyFieldName.parse('text')!)!,
    ),
    (j) => decodePinnedBodyFields(j, 'pinned'),
  ),
  'reply content': (
    encodeReplyContent(ReplyContent(text: ReplyText.parse('hi')!)),
    (j) => decodeReplyContent(j, 'content'),
  ),
  'a send': (
    encodeSendToAddress(
      SendToAddress.answering(
        _driverEndpoint,
        GrantedReplyKey.parse('0' * 64)!,
        [ReplyText.parse('hi')!],
      )!,
    ),
    (j) => decodeSendToAddress(j, 'send'),
  ),
  'UserSaid': (
    UserSaid(
      author: ActorId.parse('agent:7f3a9c21')!,
      source: SourceMessageId.parse('3')!,
      text: 'hi',
      quotes: _quote,
    ).toJson(),
    UserSaid.fromJson,
  ),
  'a change': (const Edited(text: 'hi').toJson(), WhatChanged.fromJson),
  'a quoted author': (
    const UnknownAuthor('Peter').toJson(),
    QuotedAuthor.fromJson,
  ),
  'a quote': (_quote.toJson(), Quote.fromJson),
};

void main() {
  group('each valid value decodes as it is:', () {
    for (final MapEntry(key: what, value: (json, decode)) in _valid.entries) {
      test(what, () => decode(json));
    }
  });

  final refusals = <String, void Function()>{
    for (final MapEntry(key: what, value: (json, decode)) in _valid.entries)
      'a key $what never writes': () => decode(json.withFields({_secret: 1})),
    'a key path nested too deep': () =>
        decodeReplyEndpoint(_tooDeep(), 'endpoint'),
    'a key holding no JSON value': () =>
        decodeReplyEndpoint({_secret: DateTime(0)}, 'endpoint'),
    'an unknown endpoint case': () =>
        decodeReplyEndpoint({'case': _secret}, 'endpoint'),
    'an endpoint path': () => decodeReplyEndpoint({
      'case': 'with-pinned-body-fields',
      'origin': 'https://a.example',
      'path': '/a?sig=$_secret',
      'pinned': _pinned,
    }, 'endpoint'),
    'an unknown posted message case': () =>
        decodePostedMessage({'case': _secret}, 'posted'),
    'a field to equal that is not a string': () => decodePinnedBodyFields({
      'mustEqual': {_secret: 1},
    }, 'pinned'),
    'a field to equal whose name is not a body field name': () =>
        decodePinnedBodyFields({
          'mustEqual': {'$_secret.x': 'a'},
        }, 'pinned'),
    'a text field that is not a body field name': () => decodePinnedBodyFields({
      ..._pinned,
      'textField': '$_secret x',
    }, 'pinned'),
    'a text field that is also pinned': () => decodePinnedBodyFields({
      'mustEqual': {_secret: 'a'},
      'textField': _secret,
    }, 'pinned'),
    'an address to send to': () => decodeSendToAddress({
      'address': _secret,
      'key': '0' * 64,
      'pieces': ['hi'],
    }, 'send'),
    'an unknown UserSaid shape': () =>
        UserSaid.fromJson(JsonObject.of({'shape': _secret})),
    'an unknown change': () =>
        WhatChanged.fromJson(JsonObject.of({'shape': _secret})),
    'an unknown quoted author': () =>
        QuotedAuthor.fromJson(JsonObject.of({'shape': _secret})),
    for (final (what, json, decode, key) in [
      ('UserSaid', _valid['UserSaid']!.$1, UserSaid.fromJson, 'author'),
      ('UserSaid', _valid['UserSaid']!.$1, UserSaid.fromJson, 'source'),
      ('a quote', _quote.toJson(), Quote.fromJson, 'source'),
      (
        'a quoted author',
        JsonObject.of({'shape': 'KnownAuthor', 'actor': 'agent:1'}),
        QuotedAuthor.fromJson,
        'actor',
      ),
    ])
      "$what's malformed $key": () =>
          decode(json.withFields({key: '$_secret has a space'})),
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
    final inRefused = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final built = _ExceptionsBuilt();
      parseString(
        content: file.readAsStringSync(),
        throwIfDiagnostics: false,
      ).unit.accept(built);
      final isRefused = file.path.endsWith('/src/refused.dart');
      (isRefused ? inRefused : elsewhere).addAll([
        for (final e in built.formatExceptions) '${file.path}: $e',
      ]);
      elsewhere.addAll([
        for (final e in built.fieldsNotLiteral) '${file.path}: $e',
      ]);
    }
    // The walk sees the one it must, so an empty list below is a finding.
    expect(inRefused, hasLength(1));
    expect(elsewhere, isEmpty);
  });

  test('the walk sees every way an exception can be built', () {
    // Each keyword, prefix and constructor name, in every combination.
    final spellings = [
      for (final keyword in ['', 'new ', 'const '])
        for (final prefix in ['', 'core.'])
          for (final named in ['', '.at']) '$keyword$prefix{type}$named',
    ];
    String built(String type, String spelling, String args) =>
        '${spelling.replaceFirst('{type}', type)}($args);';
    final source = [
      for (final spelling in spellings) ...[
        built('FormatException', spelling, "'$spelling'"),
        built('JsonFieldException', spelling, "path, '$spelling'"),
      ],
      built('JsonFieldException', '{type}', "'literal', 'literal'"),
    ];
    final walk = _ExceptionsBuilt();
    parseString(
      content: 'f() {\n${source.join('\n')}\n}',
      throwIfDiagnostics: false,
    ).unit.accept(walk);
    String spellingIn(String source) => source.split("'")[1];
    expect(walk.formatExceptions.map(spellingIn), spellings);
    expect(walk.fieldsNotLiteral.map(spellingIn), spellings);
  });
}
