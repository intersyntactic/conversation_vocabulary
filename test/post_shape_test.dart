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

Map<String, Object?> _withTemplates(
  Map<String, Object?> templates, {
  String body = 'message',
}) => {...slackShapeJson(), 'templates': templates, 'body': body};

void main() {
  test('every shape reads back to the same JSON and the same id', () {
    for (final shape in [slackShape, whatsAppShape, teamsShape]) {
      final back = PostShape.fromJson(
        JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
      );
      expect(back.toJson(), shape.toJson());
      expect(back.id, shape.id);
    }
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

  test('a shape names its platform as data: any well-formed name, and '
      'only a malformed one is refused', () {
    expect(slackShape.platform, PlatformName.parse('slack')!);
    expect(teamsShape.platform, PlatformName.parse('teams')!);
    expect(
      PostShape.fromJson(
        JsonValue.parse({...slackShapeJson(), 'platform': 'irc'}),
      ).platform,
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

  test('a footer join reads back, names a different shape, and is refused '
      'when empty, holding a carriage return, or text JSON can not carry', () {
    final joined = _read({...whatsAppShapeJson(), 'footerJoin': '\n\n'});
    expect(joined.footerJoin, FooterJoin.parse('\n\n'));
    expect(joined.toJson().raw('footerJoin'), '\n\n');
    expect(
      PostShape.fromJson(
        JsonValue.parse(jsonDecode(jsonEncode(joined.toJson()))),
      ).id,
      joined.id,
    );
    expect(joined.id, isNot(whatsAppShape.id));
    expect(whatsAppShape.footerJoin, isNull);
    expect(whatsAppShape.toJson().has('footerJoin'), isFalse);
    for (final bad in ['', 'a\rb', '\r\n', '\ufffe']) {
      expect(FooterJoin.parse(bad), isNull, reason: jsonEncode(bad));
    }
    for (final bad in ['', '\r\n']) {
      expect(
        () => _read({...whatsAppShapeJson(), 'footerJoin': bad}),
        refusedAs(
          '`footerJoin` is not a footer join: text, never empty, with no '
          'carriage return',
        ),
      );
    }
  });

  test('text slots are every slot a body can hold, each once, with its '
      'table and limits, whatever nodes hold them', () {
    expect(
      [
        for (final slot in slackShape.textSlots)
          (slot.escape.escape('<').text, slot.maxLength, slot.nonEmpty),
      ],
      [('&lt;', 4000, true)],
    );
    expect(
      [for (final slot in whatsAppShape.textSlots) slot.maxLength],
      [4096],
      reason: 'nested in an object',
    );
    expect(
      teamsShape.textSlots,
      hasLength(2),
      reason: 'prose and heading, reached through lists and templates',
    );
    expect(pieceShape.textSlots.single.maxLength, 20);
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
  });

  group('an incomplete shape is refused', () {
    for (final (what, json) in [
      ('a body template not given', {...slackShapeJson(), 'body': 'missing'}),
      (
        'a template named but not given',
        _withTemplates({
          'message': {'template': 'missing'},
        }),
      ),
      (
        'an escape table named but not given',
        _withTemplates({'message': text('missing')}),
      ),
      (
        'a loop of bare template names',
        _withTemplates({
          'message': {'template': 'other'},
          'other': {'template': 'message'},
        }),
      ),
      ('no requests a post', {...slackShapeJson(), 'maxRequestsPerPost': 0}),
    ]) {
      test(what, () {
        expect(
          () => PostShape.fromJson(readUnder(ConsumerField.granted, json)),
          refusedAs(
            '`granted` is not a post shape that pins something, whose every '
            'name resolves, with no loop of bare template names, a '
            'maxRequestsPerPost of 1 or more, and slots of a post\'s text or '
            'a card\'s, a card being one body that always shows whatItDoes and '
            'change and carries each button\'s value exactly once, and a '
            'text part exactly once in each item of a text in parts and '
            'nowhere else',
          ),
        );
      });
    }

    test('a shape that pins nothing, which would send every conversation\'s '
        'posts to one place', () {
      expect(
        () => _read({
          ...slackShapeJson(),
          'templates': {
            'message': object({'text': text('slack')}),
          },
        }),
        throwsA(isA<JsonFieldException>()),
      );
    });

    test('a string JSON can not carry, built in code', () {
      PostShape? withTable(Map<String, String> table) => PostShape.of(
        platform: PlatformName.parse('slack')!,
        driver: DriverName.parse(webDriver)!,
        delivery: PostAsWebRequests.of(
          base: LiteralBase.of(
            addressPrefixFromText('https://slack.com/api/')!,
          )!,
          segments: [LiteralSegment.of('chat.postMessage')!],
          response: slackReadingRule,
        )!,
        escapeTables: {EscapeTableName.parse('t')!: EscapeTable.of(table)!},
        templates: {
          TemplateName.parse('m')!: ObjectNode({
            'channel': PinnedNode(PinName.parse('channel')!),
          }),
        },
        body: TemplateName.parse('m')!,
        maxRequestsPerPost: 1,
      );
      expect(withTable({'<': '&lt;'}), isNotNull);
      expect(withTable({'<': '\uD800'}), isNull);
      expect(
        PostShape.of(
          platform: PlatformName.parse('slack')!,
          driver: DriverName.parse(webDriver)!,
          delivery: PostAsWebRequests.of(
            base: LiteralBase.of(
              addressPrefixFromText('https://slack.com/api/')!,
            )!,
            segments: [],
            response: slackReadingRule,
          )!,
          escapeTables: {},
          templates: {
            TemplateName.parse('m')!: ObjectNode({
              '\uFFFE': PinnedNode(PinName.parse('channel')!),
            }),
          },
          body: TemplateName.parse('m')!,
          maxRequestsPerPost: 1,
        ),
        isNull,
      );
    });

    test('a template that refers to itself inside an object is allowed', () {
      expect(
        _withTemplates({
          'message': object({
            'inner': {
              'list': {
                'of': ['message'],
                'min': 0,
                'max': 1,
              },
            },
          }),
        }),
        isNotNull,
      );
    });
  });

  group('a malformed part is refused where it is', () {
    for (final (what, templates, wanted) in [
      (
        'a node with two fields',
        {
          'message': {'literal': 1, 'pinned': 'channel'},
        },
        '`templates{0}` is not a body node: an object with one known field',
      ),
      (
        'a node of no known kind',
        {
          'message': {'regex': '.*'},
        },
        '`templates{0}` is not a body node: an object with one known field',
      ),
      (
        'a list whose min is above its max',
        {
          'message': {
            'list': {
              'of': ['message'],
              'min': 2,
              'max': 1,
            },
          },
        },
        '`templates{0}.list` is not a list node: one or more templates, '
            '0 <= min <= max',
      ),
      (
        'a text slot with no room',
        {'message': text('slack', maxLength: 0)},
        '`templates{0}.text` is not a text node with a maxLength of 1 or more',
      ),
      (
        'a trajectory node with fields',
        {
          'message': {
            'trajectory': {'x': 1},
          },
        },
        '`templates{0}.trajectory` is not a body node: an object with one '
            'known field',
      ),
    ]) {
      test(what, () {
        expect(
          () => PostShape.fromJson(JsonValue.parse(_withTemplates(templates))),
          refusedAs(wanted),
        );
      });
    }

    test('an escape table key that is not one character', () {
      expect(
        () => _read({
          ...slackShapeJson(),
          'escapeTables': {
            'slack': {'&&': '&amp;&amp;'},
          },
        }),
        refusedAs(
          '`escapeTables{0}` is not an escape table, each key exactly one '
          'character',
        ),
      );
    });

    test('a base that is not https, or a pinned base with nowhere to be', () {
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
