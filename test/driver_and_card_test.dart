// A shape names the driver that carries its posts, and either web requests
// or bodies to a pinned conversation; an approval card's slots are each cut
// from the one card text they name, never another.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

JsonObject _posted(String text) =>
    JsonObject.of({'kind': 'posted', 'text': text});

OrdinaryPostGrant _toConversation(String text) =>
    grantPost(conversationShape, xflowEndpoint, [
      {'text': text},
    ])!;

JsonObject _cardBody({
  String why = 'so I can answer the customer',
  String whatItDoes = 'lets this agency post to WhatsApp',
  String change = '{"row": "post-whatsapp"}',
}) => JsonObject.of({
  'channel': 'C123',
  'thread_ts': '1700000000.000100',
  'why': why,
  'whatItDoes': whatItDoes,
  'change': change.replaceAll('<', '&lt;'),
  'approve': cardSecret('approve'),
  'refuse': cardSecret('refuse'),
});

ApprovalCardGrant? _card(JsonObject body) => ApprovalCardGrant.of(
  shape: cardShape,
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: card(),
  drawn: drawnCard(body),
  cardSecrets: cardSecrets,
);

/// A card whose texts sit in a JSON list, as a Teams Adaptive Card's body
/// does: [body] says which templates the list holds.
Map<String, Object?> _listCardJson(Map<String, Object?> body) => cardShapeJson(
  templates: {
    'card': object({
      'channel': {'pinned': 'channel'},
      'thread_ts': {'pinned': 'thread_ts'},
      'body': body,
      'buttons': {
        'listInOrder': ['approve', 'refuse'],
      },
    }),
    'approve': cardSecret('approve'),
    'refuse': cardSecret('refuse'),
    'what_heading': literal('What it does'),
    'what': text('slack', source: 'whatItDoes'),
    'change_heading': literal('The change'),
    'change': text('slack', source: 'change'),
    'why': object({'text': text('slack', source: 'why')}),
  },
);

const _inOrder = ['what_heading', 'what', 'change_heading', 'change', 'why'];

ApprovalCardGrant? _listCard(List<Object?> body) => ApprovalCardGrant.of(
  shape: approvalCardShape(_listCardJson({'listInOrder': _inOrder})),
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: card(),
  drawn: drawnCard(
    JsonObject.of({
      'channel': 'C123',
      'thread_ts': '1700000000.000100',
      'body': body,
      'buttons': [cardSecret('approve'), cardSecret('refuse')],
    }),
  ),
  cardSecrets: cardSecrets,
);

void main() {
  group('a list in order', () {
    const what = 'lets this agency post to WhatsApp';
    const change = '{"row": "post-whatsapp"}';
    const why = {'text': 'so I can answer the customer'};

    test('lets a card keep its texts in a list, each always there', () {
      final json = _listCardJson({'listInOrder': _inOrder});
      final shape = approvalCardShape(json);
      final back = PostShape.fromJson(
        JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
      );
      expect(back.toJson(), shape.toJson());
      expect(back.id, shape.id);
      expect(
        [for (final s in shape.textSlots) s.source],
        [TextSource.whatItDoes, TextSource.change, TextSource.why],
      );
      expect(
        _listCard(['What it does', what, 'The change', change, why]),
        isNotNull,
      );
    });

    test('fits only that many items, each its own template, in order', () {
      for (final (body, reason) in [
        ([why, 'What it does', what, 'The change', change], 'why first'),
        (['What it does', change, 'The change', what, why], 'texts swapped'),
        (['What it does', what, 'The change', change], 'one short'),
        (['What it does', what, 'The change', change, why, why], 'one extra'),
        (<Object?>[], 'none'),
      ]) {
        expect(_listCard(body), isNull, reason: reason);
      }
    });

    test('is the only list a card has, and one that shows no change is '
        'refused', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse(
            _listCardJson({
              'list': {'of': _inOrder, 'min': 5, 'max': 5},
            }),
          ),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse(
            _listCardJson({
              'listInOrder': ['what_heading', 'what', 'why'],
            }),
          ),
        ),
        throwsA(isA<JsonFieldException>()),
        reason: 'the change is not in it',
      );
    });

    test('is refused empty or naming a template the shape lacks', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse(_listCardJson({'listInOrder': <Object?>[]})),
        ),
        refusedAs(
          '`approvalCard.templates{1}.object{0}.listInOrder` is not a list of one or more '
          'template names',
        ),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse(
            _listCardJson({
              'listInOrder': [..._inOrder, 'missing'],
            }),
          ),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });

  group('a shape names its driver', () {
    test('and reads back with it, for both kinds of delivery', () {
      for (final shape in [slackShape, conversationShape, cardShape]) {
        final back = PostShape.fromJson(
          JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
        );
        expect(back.toJson(), shape.toJson());
        expect(back.id, shape.id);
      }
      expect(slackShape.driver.name, 'web-driver');
      expect(conversationShape.driver.name, 'xflow-driver');
      expect(
        PostShape.fromJson(
          JsonValue.parse({...conversationShapeJson(), 'driver': 'other'}),
        ).id,
        isNot(conversationShape.id),
        reason: 'the driver is signed off with the shape',
      );
    });

    test('and is refused without one, or with one that is no name', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson()}..remove('driver')),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson(), 'driver': 'no spaces'}),
        ),
        refusedAs('`driver` is not a driver name'),
      );
    });

    test('a shape delivers one way: web requests or a pinned conversation, '
        'never both or neither', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({
            ...slackShapeJson(),
            'toConversation': {'pinned': 'channel'},
          }),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson()}..remove('webRequests')),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });

  group('bodies to a pinned conversation', () {
    test('the conversation pin is one the shape needs', () {
      expect(conversationShape.pinNames, {PinName.parse('conversation')!});
      expect(
        conversationShape.delivery,
        isA<BodiesToPinnedConversation>().having(
          (d) => d.conversation,
          'conversation',
          PinName.parse('conversation')!,
        ),
      );
    });

    test('are granted as the checked bodies for the pinned conversation, '
        'with no web request, to the shape\'s driver', () {
      final granted = _toConversation('all done');
      expect(granted.driver.name, 'xflow-driver');
      expect(
        granted.sending,
        isA<PostBodiesToConversation>()
            .having(
              (s) => s.conversation.value,
              'conversation',
              '7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
            )
            .having((s) => s.bodies, 'bodies', [_posted('all done')]),
      );
    });

    test('become the message named by the entry that allowed them, when '
        'the post is one body', () {
      final allow = EntryId.parse('e' * 64)!;
      final sending = _toConversation('all done').sending;
      expect(
        (sending as PostBodiesToConversation).postedAs(allow),
        PostedMessage.answering(
          xflowEndpoint,
          ServerAssignedMessageId.parse('e' * 64)!,
        ),
      );
      final two = grantPost(
        postShape(
          withBody(
            conversationShapeJson(),
            object({'text': place('text', takes: 'text')}),
          ),
        ),
        xflowEndpoint,
        [
          {'text': 'all'},
          {'text': 'done'},
        ],
      )!;
      expect(
        (two.sending as PostBodiesToConversation).postedAs(allow),
        isNull,
        reason: 'two messages can not share one name',
      );
    });

    test('read back as the grant they were', () {
      final granted = _toConversation('all done');
      final json = granted.toJson();
      final back = GrantToPost.fromJson(readUnder(ConsumerField.granted, json));
      expect(back.toJson(), json);
      expect(back.sending, isA<PostBodiesToConversation>());
    });
  });

  group('an approval card', () {
    test('is granted when each slot is a run of the text its source names', () {
      final granted = _card(_cardBody());
      expect(granted, isNotNull);
      final json = granted!.toJson();
      expect(
        GrantToPost.fromJson(readUnder(ConsumerField.granted, json)).toJson(),
        json,
      );
    });

    test('is refused when drawn for another trajectory, or to an endpoint its '
        'shape does not admit', () {
      ApprovalCardGrant? grant({PostEndpoint? to, TrajectoryId? by}) =>
          ApprovalCardGrant.of(
            shape: cardShape,
            to: to ?? slackEndpoint,
            asAccount: hart,
            trajectory: trajectory,
            content: card(),
            drawn: drawnCard(_cardBody(), by: by),
            cardSecrets: cardSecrets,
          );
      expect(grant(), isNotNull);
      expect(grant(by: otherTrajectory), isNull);
      expect(
        grant(
          to: PostEndpoint.of(
            PlatformName.parse('teams')!,
            slackEndpoint.pinMap,
          ),
        ),
        isNull,
        reason: 'another platform, whose pins are the same',
      );
    });

    test('is refused when a text is empty, once escaped, in a slot that may '
        'not be', () {
      ApprovalCardGrant? grant({required bool nonEmpty}) {
        final json = cardShapeJson(
          templates: {
            'card': object({
              'channel': {'pinned': 'channel'},
              'why': text('gone', source: 'why', nonEmpty: nonEmpty),
              'whatItDoes': text('slack', source: 'whatItDoes'),
              'change': text('slack', source: 'change'),
              'approve': cardSecret('approve'),
              'refuse': cardSecret('refuse'),
            }),
          },
          escapeTables: {
            'slack': <String, Object?>{},
            'gone': {'x': ''},
          },
        );
        return ApprovalCardGrant.of(
          shape: approvalCardShape(json),
          to: PostEndpoint.of(slackEndpoint.platform, {
            PinName.parse('channel')!: 'C123',
          })!,
          asAccount: hart,
          trajectory: trajectory,
          content: card(why: 'x'),
          drawn: drawnCard(
            JsonObject.of({
              ...{..._cardBody(why: '')}..remove('thread_ts'),
            }),
          ),
          cardSecrets: cardSecrets,
        );
      }

      expect(grant(nonEmpty: false), isNotNull);
      expect(grant(nonEmpty: true), isNull);
    });

    test('is refused when a text is longer than its slot, counted in UTF-16 '
        'code units', () {
      ApprovalCardGrant? grant(int maxLength) => ApprovalCardGrant.of(
        shape: approvalCardShape(
          cardShapeJson(
            templates: {
              'card': object({
                'channel': {'pinned': 'channel'},
                'thread_ts': {'pinned': 'thread_ts'},
                'why': text('slack', source: 'why', maxLength: maxLength),
                'whatItDoes': text('slack', source: 'whatItDoes'),
                'change': text('slack', source: 'change'),
                'approve': cardSecret('approve'),
                'refuse': cardSecret('refuse'),
              }),
            },
          ),
        ),
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: card(why: '\u{1f600}&'),
        drawn: drawnCard(_cardBody(why: '\u{1f600}&amp;')),
        cardSecrets: cardSecrets,
      );
      expect(grant(7), isNotNull, reason: 'escaped, it is 7 code units');
      expect(grant(6), isNull);
    });

    test('never lets one card text stand in another\'s slot', () {
      expect(
        _card(_cardBody(whatItDoes: 'so I can answer the customer')),
        isNull,
        reason: "the agent's `why` in the flight director's slot",
      );
      expect(
        _card(_cardBody(why: 'lets this agency post to WhatsApp')),
        isNull,
      );
      expect(_card(_cardBody(change: 'so I can answer')), isNull);
    });

    test('shows each text whole, never a run of it', () {
      expect(
        _card(_cardBody(whatItDoes: 'lets this agency post')),
        isNull,
        reason: 'part of the account could say the opposite of it',
      );
      expect(_card(_cardBody(change: '{"row":')), isNull);
      expect(_card(_cardBody(why: 'so I can answer')), isNull);
    });

    test('a card shape must show a non-empty whatItDoes and change in every '
        'body', () {
      PostShape read(Map<String, Object?> templates) => PostShape.fromJson(
        JsonValue.parse(cardShapeJson(templates: templates)),
      );
      Map<String, Object?> cardWith(Map<String, Object?> fields) => {
        'card': object({
          'channel': {'pinned': 'channel'},
          'thread_ts': {'pinned': 'thread_ts'},
          'approve': cardSecret('approve'),
          'refuse': cardSecret('refuse'),
          ...fields,
        }),
      };
      final why = text('slack', source: 'why');
      final whatItDoes = text('slack', source: 'whatItDoes');
      final change = text('slack', source: 'change');
      Map<String, Object?> optional(String source) => {
        'text': {
          'escape': 'slack',
          'maxLength': 4000,
          'nonEmpty': false,
          'source': source,
        },
      };
      expect(
        () => read(cardWith({'why': why})),
        throwsA(isA<JsonFieldException>()),
        reason: 'the agent\'s words alone',
      );
      expect(
        () => read(cardWith({'why': why, 'change': change})),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => read(
          cardWith({'whatItDoes': optional('whatItDoes'), 'change': change}),
        ),
        throwsA(isA<JsonFieldException>()),
        reason: 'a slot that may be empty',
      );
      expect(
        read({
          ...cardWith({
            'change': change,
            'more': {'template': 'account'},
          }),
          'account': object({'whatItDoes': whatItDoes}),
        }),
        isA<ApprovalCardShape>(),
        reason: 'shown through another template',
      );
    });

    test('is one message, so a tick names all of it', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...cardShapeJson(), 'maxRequestsPerPost': 2}),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });

    test('has no place for a connector\'s contents, nor any list whose items '
        'may repeat or go missing', () {
      for (final node in [
        place('anything'),
        place('anything', takes: 'text'),
        {'onLastMessageOnly': literal(1)},
        {
          'list': {
            'of': ['card'],
            'min': 0,
            'max': 1,
          },
        },
      ]) {
        expect(
          () => PostShape.fromJson(
            JsonValue.parse(
              cardShapeJson(
                templates: {
                  'card': object({
                    'channel': {'pinned': 'channel'},
                    'thread_ts': {'pinned': 'thread_ts'},
                    'whatItDoes': text('slack', source: 'whatItDoes'),
                    'change': text('slack', source: 'change'),
                    'approve': cardSecret('approve'),
                    'refuse': cardSecret('refuse'),
                    'x': node,
                  }),
                },
              ),
            ),
          ),
          refusedAs(
            '`approvalCard.templates{0}.object{6}` is not a card body node: an '
            'object with one known field',
          ),
          reason: '$node',
        );
      }
    });

    test('a card shape whose templates are used in many places is read '
        'quickly', () {
      final templates = <String, Object?>{
        'card': object({
          'channel': {'pinned': 'channel'},
          'thread_ts': {'pinned': 'thread_ts'},
          'approve': cardSecret('approve'),
          'refuse': cardSecret('refuse'),
          'whatItDoes': text('slack', source: 'whatItDoes'),
          'change': text('slack', source: 'change'),
          'more': {'template': 't0'},
        }),
        for (var i = 0; i < 40; i++)
          't$i': object({
            'a': {'template': 't${i + 1}'},
            'b': {'template': 't${i + 1}'},
          }),
        't40': literal(null),
      };
      final watch = Stopwatch()..start();
      PostShape.fromJson(JsonValue.parse(cardShapeJson(templates: templates)));
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('the longest chain of templates JSON holds, declared users first, is read quickly', () {
      const length = 510; // with `card` and the last, checked_json's 512
      final templates = <String, Object?>{
        'card': object({
          'channel': {'pinned': 'channel'},
          'thread_ts': {'pinned': 'thread_ts'},
          'approve': cardSecret('approve'),
          'refuse': cardSecret('refuse'),
          'whatItDoes': text('slack', source: 'whatItDoes'),
          'change': text('slack', source: 'change'),
          'more': {'template': 't0'},
        }),
        for (var i = 0; i < length; i++)
          't$i': object({
            'a': {'template': 't${i + 1}'},
          }),
        't$length': literal(null),
      };
      final watch = Stopwatch()..start();
      PostShape.fromJson(JsonValue.parse(cardShapeJson(templates: templates)));
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('whether a card shape shows its texts does not depend on what its '
        'fields are named', () {
      for (final (first, second) in [('a', 'b'), ('b', 'a')]) {
        final shape = cardShapeJson(
          templates: {
            'card': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'approve': cardSecret('approve'),
              'refuse': cardSecret('refuse'),
              first: {'template': 'x'},
              second: {'template': 't'},
            }),
            'x': object({
              't': {'template': 't'},
            }),
            't': object({
              'w': text('slack', source: 'whatItDoes'),
              'c': text('slack', source: 'change'),
            }),
          },
        );
        expect(
          PostShape.fromJson(JsonValue.parse(shape)),
          isA<ApprovalCardShape>(),
          reason: 't shows both, named $first then $second',
        );
      }
    });

    test('gives each text with its line ends read as \\n', () {
      final texts = card(why: 'a\nb');
      expect(cardText(texts, TextSource.why), 'a\nb');
      expect(cardText(card(), TextSource.change), '{"row": "post-whatsapp"}');
    });

    test('a text source a card has none of is refused', () {
      for (final source in ['post', 'reason']) {
        expect(
          () => PostShape.fromJson(
            JsonValue.parse(
              cardShapeJson(
                templates: {
                  'card': object({'why': text('slack', source: source)}),
                },
              ),
            ),
          ),
          refusedAs(
            '`approvalCard.templates{0}.object{0}.text.source` is not a text '
            'source: why, whatItDoes or change',
          ),
        );
      }
    });

    test('lists each slot with its source', () {
      expect(
        [for (final s in cardShape.textSlots) s.source],
        unorderedEquals([
          TextSource.why,
          TextSource.whatItDoes,
          TextSource.change,
        ]),
      );
    });
  });
}
