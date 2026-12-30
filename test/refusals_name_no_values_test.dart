// A refusal names the path to the fault and what was wanted there, never
// the value or key it refused: those can be any text a sender chose, a
// token included, and an exception's message reaches logs the logbook's
// readers don't.
import 'dart:io';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_conversation_vocabulary/src/refused.dart' show WantedValue;
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart' show Ran;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;
import 'package:test/test.dart';

import 'refusal_guard.dart';
import 'shapes.dart';

ReceivedText _received(String text) =>
    ReceivedText.withBadCharactersReplaced(text);

/// Lower case, so it is also a well-formed address source and a
/// well-formed key; a refusal is checked for it in any case.
const _secret = 'secret';

/// An object nested one level past what `checked_json` holds, each level
/// under the key [_secret].
Map<String, Object?> _tooDeep() {
  Map<String, Object?> m = {};
  for (var i = 0; i <= jsonObjectNestingLimit; i++) {
    m = {_secret: m};
  }
  return m;
}

final _quote = Quote(
  source: SourceMessageId.parse('1')!,
  author: const UnknownAuthor(null),
);

/// For each decoder, what its encoder wrote for a valid value, and the
/// decoder. Each decodes as it is, so with one key added, that key is the
/// only thing a refusal can be refusing.
final _valid = <String, (JsonObject, void Function(JsonObject))>{
  'an endpoint': (encodePostEndpoint(teamsEndpoint), decodePostEndpoint),
  'a posted message': (
    encodePostedMessage(
      PostedMessage.answering(
        teamsEndpoint,
        ServerAssignedMessageId.parse('2')!,
      ),
    ),
    decodePostedMessage,
  ),
  'a post shape': (teamsShape.toJson(), PostShape.fromJson),
  'a card shape': (cardShape.toJson(), PostShape.fromJson),
  'a live text shape': (liveShape.toJson(), PostShape.fromJson),
  'a notice shape': (noticeShape.toJson(), PostShape.fromJson),
  'a granted notice': (
    NoticeGrant.of(
      shape: noticeShape,
      to: xflowEndpoint,
      asAccount: hart,
      trajectory: trajectory,
      notice: RefusalNotice(
        sentence: PostText.parse('hi')!,
        turn: TurnAfterRefusal.ends,
      ),
    )!.toJson(),
    GrantToPost.fromJson,
  ),
  'a granted card': (grantedCard().toJson(), GrantToPost.fromJson),
  'an answered card shape': (answeredShape.toJson(), PostShape.fromJson),
  'how a card ended': (
    CardApproved(CardPersonName.of('Nick')!).toJson(),
    CardResult.fromJson,
  ),
  'a card\'s content': (card().toJson(), ApprovalCardContent.fromJson),
  'a drawn post': (
    drawn([
      {'text': 'hi'},
    ]).toJson(),
    DrawnPost.fromJson,
  ),
  'a refusal to draw': (
    RefusedToDraw(
      trajectory: trajectory,
      drawingRequest: drawingRequest,
      why: const UnknownShape(),
    ).toJson(),
    AnswerToDrawingRequest.fromJson,
  ),
  'a live text outcome': (
    LiveTextOutcome(
      liveTextPermission: drawingRequest,
      result: Ran(ReplacedLiveTexts.of([LiveText.of('hi')!])!),
    ).toJson(),
    LiveTextOutcome.fromJson,
  ),
  'post content': (
    encodePostContent(PostContent(text: PostText.parse('hi')!)),
    decodePostContent,
  ),
  'a granted post': (
    grantPost(slackShape, slackEndpoint, [
      {'text': 'hi'},
    ])!.toJson(),
    GrantToPost.fromJson,
  ),
  'UserSaid': (
    UserSaid(
      author: ActorId.parse('agent:7f3a9c21')!,
      source: SourceMessageId.parse('3')!,
      text: _received('hi'),
      quotes: _quote,
    ).toJson(),
    UserSaid.fromJson,
  ),
  'a change': (Edited(text: _received('hi')).toJson(), WhatChanged.fromJson),
  'a quoted author': (
    UnknownAuthor(_received('Peter')).toJson(),
    QuotedAuthor.fromJson,
  ),
  'a quote': (_quote.toJson(), Quote.fromJson),
  'a proposed correction': (
    ProposedCorrectionVerdict({InputFieldId.parse('level')!: _received('1')})
        .toJson(),
    VerdictOnShownMessage.fromJson,
  ),
};

/// Every spelling of the three things the guard exists to catch, in a
/// file the resolved walk can read: inside the package, so
/// `package:checked_json` resolves, and outside `lib` and `test`.
const _fixture = r'''
import 'package:checked_json/checked_json.dart';
import 'package:checked_json/checked_json.dart' as cj;

void readsAndBuilds(RecordingJsonReader r, JsonValue v, String k, FieldPath p) {
  // Text not chosen by code: ten.
  r.value(k);
  r..value(k);
  r.string('a' 'b');
  r.string('$k!');
  p.named(k);
  v.asParsed((s) => s, WantedPhrase(k));
  v.asParsed((s) => s, const WantedPhrase('outside the boundary'));
  // Torn off: two.
  final read = r.value;
  (r.value)('ok');
  // Built: four, two handing a phrase outside the boundary.
  final a = FormatException('x');
  final b = JsonFieldException.at(p, wanted);
  final c = cj.JsonFieldException.at(p, wanted);
  final make = JsonFieldException.at;
  // Allowed: a literal key, and a key from data named by position.
  r.value('ok');
  v.asObject().valueAtKeyFromData(k);
  print([read, a, b, c, make]);
}

const wanted = WantedPhrase('x');
''';

/// A boundary file: only a `WantedValue`'s phrase may be handed over, and a
/// phrase is written only from a literal.
const _boundaryFixture = r'''
import 'package:checked_json/checked_json.dart';

enum WantedValue {
  a(WantedPhrase('an a')),
  b(WantedPhrase('a ' 'b'));

  const WantedValue(this.phrase);
  final WantedPhrase phrase;
}

void phrases(JsonValue v, WantedValue w) {
  // Phrases: one.
  v.asParsed((s) => s, w.phrase);
  // Text not chosen by code: three.
  v.asParsed((s) => s, const WantedPhrase('a literal'));
  v.asParsed((s) => s, WantedPhrase('${w.phrase.text}!'));
}
''';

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
        decodePostEndpoint(JsonValue.parse(_tooDeep())),
    'a key holding no JSON value, at the door a caller uses': () =>
        decodePostEndpoint(JsonValue.parse({_secret: DateTime(0)})),
    'a reason a post was not drawn': () => AnswerToDrawingRequest.fromJson(
      JsonValue.parse({
        'trajectory': trajectory.hex,
        'drawingRequest': drawingRequest.hex,
        'refused': {_secret: _secret},
      }),
    ),
    'a platform': () => decodePostEndpoint(
      JsonValue.parse({
        'platform': '$_secret!',
        'pinned': {'channel': 'a'},
      }),
    ),
    'a pin name': () => decodePostEndpoint(
      JsonValue.parse({
        'platform': 'slack',
        'pinned': {'$_secret.x': 'a'},
      }),
    ),
    'an escape table name': () => PostShape.fromJson(
      JsonValue.parse(
        cardShapeJson(escapeTables: {'$_secret.x': <String, Object?>{}}),
      ),
    ),
    'an escape table a shape names but does not give': () => PostShape.fromJson(
      JsonValue.parse(cardShapeJson(blocks: [why(style(escape: _secret))])),
    ),
    'an escape table key': () => PostShape.fromJson(
      JsonValue.parse(
        cardShapeJson(
          escapeTables: {
            'slack': {'$_secret$_secret': 'x'},
          },
        ),
      ),
    ),
    'a card\'s part of no known kind': () => PostShape.fromJson(
      JsonValue.parse(
        cardShapeJson(
          blocks: [
            {_secret: 1},
          ],
        ),
      ),
    ),
    'the name of who answered a card': () =>
        CardResult.fromJson(JsonValue.parse({'approvedBy': '$_secret\u200B'})),
    'a method': () => PostShape.fromJson(
      JsonValue.parse({
        ...answeredShapeJson(),
        'webRequests': {
          'method': _secret,
          'address': {
            'base': {'literal': 'https://slack.com/api/'},
            'segments': <Object?>[],
          },
          'response': slackReadingRule.toJson(),
        },
      }),
    ),
    'a card\'s label': () => ApprovalCardContent.fromJson(
      JsonValue.parse({
        ...card().toJson(),
        'change': [
          {'label': '$_secret!', 'value': 'x'},
        ],
      }),
    ),
    'a card\'s value that hides something': () => ApprovalCardContent.fromJson(
      JsonValue.parse({
        ...card().toJson(),
        'change': [
          {'label': 'Text', 'value': '$_secret\u200B'},
        ],
      }),
    ),
    'a part of no known kind': () => PostShape.fromJson(
      JsonValue.parse(
        withBody(
          slackShapeJson(),
          object({
            'a': {_secret: 1},
          }),
        ),
      ),
    ),
    'a place\'s name': () => PostShape.fromJson(
      JsonValue.parse(
        withBody(slackShapeJson(), object({'a': place('$_secret!')})),
      ),
    ),
    'a place a drawing names': () => DrawnPost.fromJson(
      JsonValue.parse({
        ..._valid['a drawn post']!.$1,
        'contents': [
          {'$_secret!': 1},
        ],
      }),
    ),
    'an address prefix': () => PostShape.fromJson(
      JsonValue.parse({
        ...slackShapeJson(),
        'webRequests': {
          'address': {
            'base': {'literal': 'https://$_secret.example'},
            'segments': <Object?>[],
          },
        },
      }),
    ),
    'a drawn post that does not fit': () => GrantToPost.fromJson(
      JsonValue.parse({
        ..._valid['a granted post']!.$1,
        'drawn': drawn([
          {'text': 'hi', _secret: _secret},
        ]).toJson(),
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

  test('a key path nested too deep is refused by position, in checked_json\'s '
      'words', () {
    expect(
      () => decodePostEndpoint(JsonValue.parse(_tooDeep())),
      throwsA(
        isA<JsonFieldException>().having(
          (e) => e.message,
          'message',
          '`${'{0}' * jsonObjectNestingLimit}` is not within '
              '$jsonObjectNestingLimit levels of objects and lists',
        ),
      ),
    );
  });

  test('in lib, only refused.dart builds a refusal and hands checked_json a '
      "phrase, always a WantedValue's, and every other string checked_json "
      'is handed is a literal', () async {
    final sites = await resolvedRefusalSites(
      dartFilesUnder('lib'),
      isBoundary: (path) => path.endsWith('/lib/src/refused.dart'),
    );
    bool inRefused(String site) => site.contains('/lib/src/refused.dart:');
    expect(sites.textNotChosenByCode, isEmpty);
    expect(sites.tornOff, isEmpty);
    expect(sites.built.where((s) => !inRefused(s)), isEmpty);
    // The walk sees the ones it must, so the empty lists above are findings.
    expect(sites.built, hasLength(1));
    expect(sites.phrases, hasLength(2));
    expect(sites.phrasesWritten, hasLength(WantedValue.values.length));
  });

  group('the resolved walk sees', () {
    late RefusalSites sites;
    late Directory dir;

    setUpAll(() async {
      dir = Directory('.dart_tool/refusal_guard_fixture')
        ..createSync(recursive: true);
      final plain = File('${dir.path}/plain.dart')..writeAsStringSync(_fixture);
      final boundary = File('${dir.path}/boundary.dart')
        ..writeAsStringSync(_boundaryFixture);
      sites = await resolvedRefusalSites([
        plain.absolute.path,
        boundary.absolute.path,
      ], isBoundary: (path) => path.endsWith('/boundary.dart'));
    });

    tearDownAll(() => dir.deleteSync(recursive: true));

    List<String> from(List<String> found, String file) => [
      for (final s in found)
        if (s.contains('/$file:')) s.substring(s.indexOf(': ') + 2),
    ];

    test('every string not chosen by code, plain or in a cascade', () {
      expect(from(sites.textNotChosenByCode, 'plain.dart'), [
        'k',
        'k',
        "'a' 'b'",
        "'\$k!'",
        'k',
        'WantedPhrase(k)',
        'k',
        "const WantedPhrase('outside the boundary')",
        "'outside the boundary'",
        'wanted',
        'wanted',
        "'x'",
      ]);
    });

    test('a literal or an interpolated phrase in the boundary file', () {
      expect(from(sites.phrases, 'boundary.dart'), ['w.phrase']);
      expect(from(sites.phrasesWritten, 'boundary.dart'), [
        "'an a'",
        "'a ' 'b'",
        "'a literal'",
      ]);
      expect(from(sites.textNotChosenByCode, 'boundary.dart'), [
        "const WantedPhrase('a literal')",
        "WantedPhrase('\${w.phrase.text}!')",
        "'\${w.phrase.text}!'",
      ]);
    });

    test('a reader torn off, stored or called through parentheses', () {
      expect(from(sites.tornOff, 'plain.dart'), ['r.value', 'r.value']);
    });

    test('a refusal built or torn off, with or without a prefix', () {
      expect(from(sites.built, 'plain.dart'), [
        "FormatException('x')",
        'JsonFieldException.at(p, wanted)',
        'cj.JsonFieldException.at(p, wanted)',
        'JsonFieldException.at',
      ]);
    });
  });
}
