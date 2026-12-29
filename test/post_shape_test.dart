// A post shape is data: it reads back as it was written, is named by its
// canonical bytes, and is refused when it is incomplete.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

PostShape _read(Map<String, Object?> json) =>
    PostShape.fromJson(JsonValue.parse(json));

Map<String, Object?> _slackWith(Map<String, Object?> body) =>
    withBody(slackShapeJson(), body);

const _notAPost =
    '`granted` is not the shape of a post, which pins something, has one or '
    'more places, each named once, and a maxRequestsPerPost of 1 or more';

const _notACard =
    '`granted` is not the shape of an approval card that pins something, '
    'whose every name resolves, with no loop of bare template names, that '
    'always shows whatItDoes and change and carries each button\'s value '
    'exactly once';

void main() {
  test('every kind of shape reads back to the same JSON, id and kind', () {
    for (final shape in [
      slackShape,
      whatsAppShape,
      teamsShape,
      conversationShape,
      liveShape,
      noticeShape,
      cardShape,
    ]) {
      final back = PostShape.fromJson(
        JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
      );
      expect(back.toJson(), shape.toJson());
      expect(back.id, shape.id);
      expect(back.runtimeType, shape.runtimeType);
    }
  });

  test('is written as the JSON it was read from', () {
    expect(teamsShape.toJson(), teamsShapeJson());
    expect(conversationShape.toJson(), conversationShapeJson());
    expect(liveShape.toJson(), liveShapeJson());
    expect(noticeShape.toJson(), noticeShapeJson());
    expect(cardShape.toJson(), cardShapeJson());
  });

  test('the id is the sha256 of the canonical JSON, whatever order it was '
      'written in', () {
    final reordered = Map.fromEntries(
      slackShapeJson().entries.toList().reversed,
    );
    expect(_read(reordered).id, slackShape.id);
    expect(slackShape.id, isNot(whatsAppShape.id));
    expect(PostShapeId.parse(slackShape.id.hex), slackShape.id);
  });

  test('is of one kind, never two and never none', () {
    for (final json in [
      {...slackShapeJson(), 'approvalCard': cardShapeJson()['approvalCard']},
      {...conversationShapeJson(), 'liveText': liveShapeJson()['liveText']},
      {...conversationShapeJson(), 'notice': noticeShapeJson()['notice']},
      {...slackShapeJson()}..remove('post'),
    ]) {
      expect(() => _read(json), throwsA(isA<JsonFieldException>()));
    }
  });

  test('a shape names its platform as data: any well-formed name, and '
      'only a malformed one is refused', () {
    expect(slackShape.platform, PlatformName.parse('slack')!);
    expect(
      _read({...slackShapeJson(), 'platform': 'irc'}).platform,
      PlatformName.parse('irc'),
    );
    expect(
      () => PostShape.fromJson(
        readUnder(ConsumerField.granted, {
          ...slackShapeJson(),
          'platform': 'IRC!',
        }),
      ),
      refusedAs('`granted.platform` is not a platform name'),
    );
  });

  test('pin names are every pinned base, segment and body value', () {
    expect(
      {for (final n in teamsShape.pinNames) n.value},
      {'serviceUrl', 'conversation'},
    );
    expect(
      {for (final n in whatsAppShape.pinNames) n.value},
      {'phone_number_id', 'recipient_type', 'to'},
    );
    final nested = postShape(
      _slackWith(
        object({
          'text': place('text'),
          'a': {
            'list': [
              object({
                'b': {
                  'onLastMessageOnly': {'pinned': 'channel'},
                },
              }),
            ],
          },
        }),
      ),
    );
    expect({for (final n in nested.pinNames) n.value}, {'channel'});
  });

  group('an incomplete shape is refused', () {
    final pinned = {
      'channel': {'pinned': 'channel'},
    };
    for (final (what, json, wanted) in [
      (
        'a post with nothing pinned, which would send every conversation\'s '
            'posts to one place',
        _slackWith(object({'text': place('text')})),
        _notAPost,
      ),
      ('a post with no place', _slackWith(object(pinned)), _notAPost),
      (
        'a post with one place twice',
        _slackWith(
          object({
            ...pinned,
            'text': place('text'),
            'in': {
              'list': [
                object({'fallback': place('text', mayBeLeftOut: true)}),
              ],
            },
          }),
        ),
        _notAPost,
      ),
      (
        'a post of no messages',
        {
          ...slackShapeJson(),
          'post': {
            'body': object({...pinned, 'text': place('text')}),
            'maxRequestsPerPost': 0,
          },
        },
        _notAPost,
      ),
      (
        'a card whose body template is not given',
        cardShapeJson(body: 'missing'),
        _notACard,
      ),
      (
        'a card naming a template not given',
        cardShapeJson(
          templates: {
            'card': {'template': 'missing'},
          },
        ),
        _notACard,
      ),
      (
        'a card naming an escape table not given',
        cardShapeJson(templates: {'card': text('missing', source: 'why')}),
        _notACard,
      ),
      (
        'a card that is a loop of bare template names',
        cardShapeJson(
          templates: {
            'card': {'template': 'other'},
            'other': {'template': 'card'},
          },
        ),
        _notACard,
      ),
    ]) {
      test(what, () {
        expect(
          () => PostShape.fromJson(readUnder(ConsumerField.granted, json)),
          refusedAs(wanted),
        );
      });
    }

    test('a string JSON can not carry, built in code', () {
      expect(
        ObjectPart.of<InAPost>({'\uFFFE': const TrajectoryPart()}),
        isNull,
      );
      expect(ObjectPart.of<InAPost>({'a': const TrajectoryPart()}), isNotNull);
      ApprovalCardShape? withTable(String replacement) => ApprovalCardShape.of(
        platform: cardShape.platform,
        driver: DriverName.parse(webDriver)!,
        delivery: cardShape.delivery,
        escapeTables: {
          ...cardShape.escapeTables,
          EscapeTableName.parse('t')!: EscapeTable.of({'<': replacement})!,
        },
        templates: cardShape.templates,
        body: cardShape.body,
      );
      expect(withTable('&lt;'), isNotNull);
      expect(withTable('\uD800'), isNull);
    });
  });

  group('a malformed part of a post is refused where it is', () {
    const notAPart =
        'is not a part of a message: an object with one known field';
    for (final (what, body, wanted) in [
      (
        'two fields',
        object({
          'a': {'fixed': 1, 'pinned': 'channel'},
        }),
        '`post.body.object{0}` $notAPart',
      ),
      (
        'no known kind, such as a card\'s',
        object({
          'a': {'literal': 1},
        }),
        '`post.body.object{0}` $notAPart',
      ),
      (
        'a notice\'s sentence',
        object({'a': sentence}),
        '`post.body.object{0}` $notAPart',
      ),
      (
        'a notice\'s word for whether the turn ends',
        object({
          'a': {
            'whetherTurnEnds': {'ends': 1, 'goesOn': 2},
          },
        }),
        '`post.body.object{0}` $notAPart',
      ),
      (
        'a trajectory with fields',
        object({
          'a': {
            'trajectory': {'x': 1},
          },
        }),
        '`post.body.object{0}.trajectory` $notAPart',
      ),
      (
        'a body that is a place, so a connector would write the message',
        place('all'),
        '`post.body` is not a message body, which is an object',
      ),
      (
        'a body that is a list',
        {'list': <Object?>[]},
        '`post.body` is not a message body, which is an object',
      ),
      (
        'a list item that may be left out',
        object({
          'a': {
            'list': [place('x', mayBeLeftOut: true)],
          },
        }),
        '`post.body.object{0}.list[0]` is not a part that is in every message',
      ),
      (
        'a part for the last message alone inside another',
        object({
          'a': {
            'onLastMessageOnly': {'onLastMessageOnly': fixed(1)},
          },
        }),
        '`post.body.object{0}.onLastMessageOnly` is not a part that is in '
            'every message',
      ),
      (
        'a place that takes something else',
        object({'a': place('x', takes: 'markdown')}),
        '`post.body.object{0}.place.takes` is not what a place takes: json or '
            'text',
      ),
      (
        'a place whose name is not one',
        object({'a': place('x y')}),
        '`post.body.object{0}.place.name` is not a place name',
      ),
    ]) {
      test(what, () {
        expect(() => _read(_slackWith(body)), refusedAs(wanted));
      });
    }
  });

  group('a malformed part of a card is refused where it is', () {
    for (final (what, node, wanted) in [
      (
        'a node with two fields',
        {'literal': 1, 'pinned': 'channel'},
        '`approvalCard.templates{0}` is not a card body node: an object with '
            'one known field',
      ),
      (
        'a text slot with no room',
        text('slack', source: 'why', maxLength: 0),
        '`approvalCard.templates{0}.text` is not a text node with a maxLength '
            'of 1 or more',
      ),
      (
        'a trajectory node with fields',
        {
          'trajectory': {'x': 1},
        },
        '`approvalCard.templates{0}.trajectory` is not a card body node: an '
            'object with one known field',
      ),
    ]) {
      test(what, () {
        expect(
          () => _read(cardShapeJson(templates: {'card': node})),
          refusedAs(wanted),
        );
      });
    }

    test('an escape table key that is not one character', () {
      expect(
        () => _read({
          ...cardShapeJson(),
          'approvalCard': {
            'escapeTables': {
              'slack': {'&&': '&amp;&amp;'},
            },
            'templates': <String, Object?>{},
            'body': 'card',
          },
        }),
        refusedAs(
          '`approvalCard.escapeTables{0}` is not an escape table, each key '
          'exactly one character',
        ),
      );
    });
  });

  test('a base that is not https, or a pinned base with nowhere to be, is '
      'refused', () {
    expect(
      () => _read({
        ...slackShapeJson(),
        'webRequests': {
          'address': {
            'base': {'literal': 'http://slack.com/api/'},
            'segments': <Object?>[],
          },
          'response': slackReadingRule.toJson(),
        },
      }),
      refusedAs(
        '`webRequests.address.base.literal` is not an https address prefix',
      ),
    );
    expect(
      () => _read({
        ...teamsShapeJson(),
        'webRequests': {
          'address': {
            'base': {'pinned': 'serviceUrl', 'within': <Object?>[]},
            'segments': <Object?>[],
          },
          'response': teamsReadingRule.toJson(),
        },
      }),
      refusedAs(
        '`webRequests.address.base.within` is not one or more https '
        'address prefixes',
      ),
    );
  });

  test('an address prefix is written as text and read back', () {
    for (final text in [
      'https://slack.com/api/',
      'https://smba.trafficmanager.net/',
      'https://smba.trafficmanager.net/au/',
    ]) {
      expect(addressPrefixText(addressPrefixFromText(text)!), text);
    }
    for (final text in [
      'https://slack.com',
      'https://slack.com/api',
      'slack.com/api/',
      'https://slack.com/a?b/',
    ]) {
      expect(addressPrefixFromText(text), isNull, reason: text);
    }
  });
}
