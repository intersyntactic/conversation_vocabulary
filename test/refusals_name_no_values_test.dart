// A refusal names the path to the fault and what was wanted there, never
// the value or key it refused: those can be any text a sender chose, a
// token included, and an exception's message reaches logs the logbook's
// readers don't.
import 'dart:io';

import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_shapes/is_shapes.dart' show ActorId;
import 'package:test/test.dart';

/// Lower case, so it is also a well-formed address source and a
/// well-formed key; a refusal is checked for it in any case.
const _secret = 'secret';

const _pinned = {
  'mustEqual': {'channel': 'C1'},
};

/// The refusal types, whose construction is counted.
const _refusals = {'FormatException', 'JsonFieldException'};

/// checked_json's readers that take the phrase a refusal says as a
/// `String`. Only refused.dart calls them, handing each a `WantedValue`'s.
const _takesWantedText = {'asParsed', 'parsed', 'parsedOrNull', 'oneOf'};

/// checked_json's readers that take the key they read first, which a
/// refusal's path then names.
const _readsByKey = {
  'value',
  'valueOrNull',
  'has',
  'raw',
  'string',
  'stringOrNull',
  'integer',
  'integerOrNull',
  'number',
  'numberOrNull',
  'boolean',
  'booleanOrNull',
  'object',
  'objectOrNull',
  'list',
  'listOrNull',
  'strings',
  'stringsOrNull',
  'objects',
  'objectsOrNull',
  'decoded',
  'decodedOrNull',
  'decodedList',
  'named',
  'parsed',
  'parsedOrNull',
  'oneOf',
};

/// What a source builds or calls that could put a sender's text in a
/// refusal, each as its source text.
final class _RefusalSites extends RecursiveAstVisitor<void> {
  /// Each `FormatException` or `JsonFieldException` built.
  final built = <String>[];

  /// Each call to a reader in [_takesWantedText].
  final wantedText = <String>[];

  /// Each call to a reader in [_readsByKey] whose key is not a literal.
  final keyNotLiteral = <String>[];

  void _construction(String type, AstNode node) {
    if (_refusals.contains(type)) built.add(node.toSource());
  }

  // With `new` or `const` written, a constructor call parses as this.
  // Unresolved, `const JsonFieldException.at(...)` reads the class as an
  // import prefix and `at` as the type, so the prefix is checked too.
  @override
  void visitInstanceCreationExpression(InstanceCreationExpression node) {
    final type = node.constructorName.type;
    final prefix = type.importPrefix?.name.lexeme;
    if (_refusals.contains(prefix) || _refusals.contains(type.name.lexeme)) {
      built.add(node.toSource());
    }
    super.visitInstanceCreationExpression(node);
  }

  // Without type information, a construction parses as a call:
  // `FormatException('x')`, `core.FormatException('x')` on the prefix,
  // `JsonFieldException.at(...)` on the class, and
  // `checked.JsonFieldException.at(...)` on the prefixed class.
  @override
  void visitMethodInvocation(MethodInvocation node) {
    final name = node.methodName.name;
    switch (node.target) {
      case null:
        _construction(name, node);
      case SimpleIdentifier(name: final target):
        _construction(_refusals.contains(target) ? target : name, node);
      case PrefixedIdentifier(:final identifier):
        _construction(identifier.name, node);
      case _:
        break;
    }
    if (node.target != null) {
      if (_takesWantedText.contains(name)) wantedText.add(node.toSource());
      final key = node.argumentList.arguments.firstOrNull;
      if (_readsByKey.contains(name) && key is! SimpleStringLiteral) {
        keyNotLiteral.add(node.toSource());
      }
    }
    super.visitMethodInvocation(node);
  }
}

_RefusalSites _sitesIn(String source) {
  final sites = _RefusalSites();
  parseString(content: source, throwIfDiagnostics: true).unit.accept(sites);
  return sites;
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
  'an endpoint': (encodeReplyEndpoint(_driverEndpoint), decodeReplyEndpoint),
  'a posted message': (
    encodePostedMessage(
      PostedThroughDriverToAddress.answering(
        _driverEndpoint,
        SourceMessageId.parse('2')!,
      ),
    ),
    decodePostedMessage,
  ),
  'pinned fields': (
    encodePinnedBodyFields(
      PinnedBodyFields.pinning({
        BodyFieldName.parse('channel')!: 'C1',
      }, textField: BodyFieldName.parse('text')!)!,
    ),
    decodePinnedBodyFields,
  ),
  'reply content': (
    encodeReplyContent(ReplyContent(text: ReplyText.parse('hi')!)),
    decodeReplyContent,
  ),
  'a send': (
    encodeSendToAddress(
      SendToAddress.answering(
        _driverEndpoint,
        GrantedReplyKey.parse('0' * 64)!,
        [ReplyText.parse('hi')!],
      )!,
    ),
    decodeSendToAddress,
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
    'a key path nested too deep, at the door a caller uses': () =>
        decodeReplyEndpoint(JsonValue.parse(_tooDeep())),
    'a key holding no JSON value, at the door a caller uses': () =>
        decodeReplyEndpoint(JsonValue.parse({_secret: DateTime(0)})),
    'an unknown endpoint case': () =>
        decodeReplyEndpoint(JsonValue.parse({'case': _secret})),
    'an endpoint path': () => decodeReplyEndpoint(
      JsonValue.parse({
        'case': 'with-pinned-body-fields',
        'origin': 'https://a.example',
        'path': '/a?sig=$_secret',
        'pinned': {..._pinned, 'textField': 'text'},
      }),
    ),
    'an unknown posted message case': () =>
        decodePostedMessage(JsonValue.parse({'case': _secret})),
    'a field to equal that is not a string': () => decodePinnedBodyFields(
      JsonValue.parse({
        'mustEqual': {_secret: 1},
      }),
    ),
    'a field to equal whose name is not a body field name': () =>
        decodePinnedBodyFields(
          JsonValue.parse({
            'mustEqual': {'$_secret.x': 'a'},
          }),
        ),
    'a text field that is not a body field name': () => decodePinnedBodyFields(
      JsonValue.parse({..._pinned, 'textField': '$_secret x'}),
    ),
    'a text field that is also pinned': () => decodePinnedBodyFields(
      JsonValue.parse({
        'mustEqual': {_secret: 'a'},
        'textField': _secret,
      }),
    ),
    'an address to send to': () => decodeSendToAddress(
      JsonValue.parse({
        'address': '$_secret:x',
        'key': '0' * 64,
        'pieces': ['hi'],
      }),
    ),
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
                .having(
                  (e) => e.toString().toLowerCase(),
                  'text',
                  isNot(contains(_secret)),
                )
                .having((e) => e.source, 'source', isNull),
          ),
        );
      });
    }
  });

  test('only refused.dart builds a refusal or hands one a phrase, and every '
      'key read is a literal', () {
    final inRefused = _RefusalSites();
    final elsewhere = <String>[];
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final sites = _sitesIn(file.readAsStringSync());
      if (file.path.endsWith('/src/refused.dart')) {
        inRefused.built.addAll(sites.built);
        inRefused.wantedText.addAll(sites.wantedText);
      } else {
        elsewhere.addAll([
          for (final e in [...sites.built, ...sites.wantedText])
            '${file.path}: $e',
        ]);
      }
      elsewhere.addAll([
        for (final e in sites.keyNotLiteral) '${file.path}: $e',
      ]);
    }
    // The walk sees the ones it must, so an empty list below is a finding.
    expect(inRefused.built, hasLength(1));
    expect(inRefused.wantedText, hasLength(1));
    expect(elsewhere, isEmpty);
  });

  test('the walk sees every way a refusal can be built', () {
    final spellings = [
      for (final keyword in ['', 'new ', 'const '])
        for (final prefix in ['', 'core.'])
          for (final named in ['', '.at'])
            for (final type in _refusals) '$keyword$prefix$type$named',
    ];
    final sites = _sitesIn(
      'f() {\n${[for (final s in spellings) "$s('$s');"].join('\n')}\n}',
    );
    expect(sites.built.map((s) => s.split("'")[1]), spellings);
  });

  test('the walk sees a phrase handed over and a key that is not a '
      'literal', () {
    final sites = _sitesIn('''
f(r, v, k) {
  v.asParsed(p, 'x');
  r.parsed('id', p, 'x');
  r.value('ok');
  r.value(k);
  r.string('a' 'b');
  v.path.named(k);
}
''');
    expect(sites.wantedText, hasLength(2));
    expect(sites.keyNotLiteral, [
      "r.value(k)",
      "r.string('a' 'b')",
      'v.path.named(k)',
    ]);
  });
}
