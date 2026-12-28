// A shape names the driver that carries its posts, and either web requests
// or bodies to a pinned conversation; an approval card's slots are each cut
// from the one card text they name, never another.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

JsonObject _posted(String text) =>
    JsonObject.of({'kind': 'posted', 'text': text});

GrantToPost? _toConversation(String text, {String approved = 'all done'}) =>
    GrantToPost.of(
      shape: conversationShape,
      to: xflowEndpoint,
      asAccount: hart,
      trajectory: trajectory,
      content: content(approved),
      drawn: drawn([_posted(text)]),
    );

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

GrantToPost? _card(JsonObject body, {ApprovedText? approved}) => GrantToPost.of(
  shape: cardShape,
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: approved ?? card(),
  drawn: drawn([body]),
  cardSecrets: approved is PostContent ? null : cardSecrets,
);

/// A card whose texts sit in a JSON list, as a Teams Adaptive Card's body
/// does: [body] says which templates the list holds.
Map<String, Object?> _listCardJson(Map<String, Object?> body) => {
  ...cardShapeJson(),
  'templates': {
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
};

const _inOrder = ['what_heading', 'what', 'change_heading', 'change', 'why'];

GrantToPost? _listCard(List<Object?> body) => GrantToPost.of(
  shape: PostShape.fromJson(
    JsonValue.parse(_listCardJson({'listInOrder': _inOrder})),
  ),
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: card(),
  drawn: drawn([
    JsonObject.of({
      'channel': 'C123',
      'thread_ts': '1700000000.000100',
      'body': body,
      'buttons': [cardSecret('approve'), cardSecret('refuse')],
    }),
  ]),
  cardSecrets: cardSecrets,
);

void main() {
  group('a list in order', () {
    const what = 'lets this agency post to WhatsApp';
    const change = '{"row": "post-whatsapp"}';
    const why = {'text': 'so I can answer the customer'};

    test('lets a card keep its texts in a list, each always there', () {
      final json = _listCardJson({'listInOrder': _inOrder});
      final shape = PostShape.fromJson(JsonValue.parse(json));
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

    test('is what a card needs: a list that lets items repeat or go missing '
        'is refused', () {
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
          '`templates{1}.object{0}.listInOrder` is not a list of one or more '
          'places',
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

    test('is drawn from a post\'s shape alone, and the drawing is granted', () {
      final shape = PostShape.fromJson(
        JsonValue.parse({
          ...conversationShapeJson(),
          'templates': {
            'posted': object({
              'blocks': {
                'listInOrder': ['heading', 'said'],
              },
            }),
            'heading': literal('Agent'),
            'said': text('none'),
          },
        }),
      );
      final body = drawFromShape(
        shape: shape,
        to: xflowEndpoint,
        trajectory: trajectory,
        text: PostText.parse('all done')!,
      )!;
      expect(body.toJson(), {
        'blocks': ['Agent', 'all done'],
      });
      expect(
        GrantToPost.of(
          shape: shape,
          to: xflowEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: content('all done'),
          drawn: drawn([body]),
        ),
        isNotNull,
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
      final granted = _toConversation('all done')!;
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
      final sending = _toConversation('all done')!.sending;
      expect(
        (sending as PostBodiesToConversation).postedAs(allow),
        PostedMessage.answering(
          xflowEndpoint,
          ServerAssignedMessageId.parse('e' * 64)!,
        ),
      );
      final shape = PostShape.fromJson(
        JsonValue.parse({...conversationShapeJson(), 'maxRequestsPerPost': 2}),
      );
      final two = GrantToPost.of(
        shape: shape,
        to: xflowEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: content('all done'),
        drawn: drawn([_posted('all'), _posted('done')]),
      )!;
      expect(
        (two.sending as PostBodiesToConversation).postedAs(allow),
        isNull,
        reason: 'two messages can not share one name',
      );
    });

    test('are checked as any post is', () {
      expect(_toConversation('not approved'), isNull);
      expect(
        GrantToPost.of(
          shape: conversationShape,
          to: slackEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: content('all done'),
          drawn: drawn([_posted('all done')]),
        ),
        isNull,
        reason: 'an endpoint of another platform',
      );
    });

    test('read back as the grant they were', () {
      final granted = _toConversation('all done')!;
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
        JsonValue.parse({...cardShapeJson(), 'templates': templates}),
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
        () => read({
          ...cardWith({
            'change': change,
            'more': {
              'list': {
                'of': ['account'],
                'min': 0,
                'max': 1,
              },
            },
          }),
          'account': object({'whatItDoes': whatItDoes}),
        }),
        throwsA(isA<JsonFieldException>()),
        reason: 'a list that may hold no item',
      );
      expect(
        read({
          ...cardWith({
            'change': change,
            'more': {
              'list': {
                'of': ['account'],
                'min': 1,
                'max': 1,
              },
            },
          }),
          'account': object({'whatItDoes': whatItDoes}),
        }),
        isA<PostShape>(),
        reason: 'a list that must hold an item that shows it',
      );
    });

    test('is one message, so a tick names all of it', () {
      expect(cardShape.maxRequestsPerPost, 1);
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...cardShapeJson(), 'maxRequestsPerPost': 2}),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });

    test('goes only under a card shape, never one that shows no text', () {
      final buttonsOnly = PostShape.fromJson(
        JsonValue.parse({
          ...cardShapeJson(),
          'templates': {
            'card': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'buttons': literal(['approve', 'refuse']),
            }),
          },
        }),
      );
      expect(
        GrantToPost.of(
          shape: buttonsOnly,
          to: slackEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: card(),
          cardSecrets: cardSecrets,
          drawn: drawn([
            JsonObject.of({
              'channel': 'C123',
              'thread_ts': '1700000000.000100',
              'buttons': ['approve', 'refuse'],
            }),
          ]),
        ),
        isNull,
      );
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
      PostShape.fromJson(
        JsonValue.parse({...cardShapeJson(), 'templates': templates}),
      );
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
      PostShape.fromJson(
        JsonValue.parse({...cardShapeJson(), 'templates': templates}),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 1)));
    });

    test('whether a card shape shows its texts does not depend on what its '
        'fields are named', () {
      Map<String, Object?> shape(String first, String second) => {
        ...cardShapeJson(),
        'templates': {
          'card': object({
            'channel': {'pinned': 'channel'},
            'thread_ts': {'pinned': 'thread_ts'},
            'approve': cardSecret('approve'),
            'refuse': cardSecret('refuse'),
            first: {
              'list': {
                'of': ['x', 'y'],
                'min': 1,
                'max': 1,
              },
            },
            second: {'template': 't'},
          }),
          'x': object({
            't': {'template': 't'},
            'w': text('slack', source: 'whatItDoes'),
            'c': text('slack', source: 'change'),
          }),
          'y': literal(null),
          't': {
            'list': {
              'of': ['l', 'x'],
              'min': 1,
              'max': 1,
            },
          },
          'l': object({
            'w': text('slack', source: 'whatItDoes'),
            'c': text('slack', source: 'change'),
          }),
        },
      };
      for (final (first, second) in [('a', 'b'), ('b', 'a')]) {
        expect(
          PostShape.fromJson(JsonValue.parse(shape(first, second))),
          isA<PostShape>(),
          reason: 'every value of t shows both, named $first then $second',
        );
      }
    });

    test('needs a card\'s texts, and a post needs a post\'s', () {
      expect(
        _card(_cardBody(), approved: content('so I can answer the customer')),
        isNull,
      );
      expect(
        GrantToPost.of(
          shape: slackShape,
          to: slackEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: card(),
          cardSecrets: cardSecrets,
          drawn: drawn([slackBody('so I can answer the customer')]),
        ),
        isNull,
      );
      expect(textSlotSources(cardShape, content('x'), TextSource.why), isNull);
      expect(textSlotSources(slackShape, card(), TextSource.post), isNull);
      expect(textSlotSources(cardShape, card(), TextSource.change), [
        '{"row": "post-whatsapp"}',
      ]);
    });

    test(
      'a shape is refused when its slots mix a post\'s text and a card\'s',
      () {
        expect(
          () => PostShape.fromJson(
            JsonValue.parse({
              ...cardShapeJson(),
              'templates': {
                'card': object({
                  'channel': {'pinned': 'channel'},
                  'thread_ts': {'pinned': 'thread_ts'},
                  'approve': cardSecret('approve'),
                  'refuse': cardSecret('refuse'),
                  'why': text('slack', source: 'why'),
                  'text': text('slack'),
                }),
              },
            }),
          ),
          refusedAs(
            'the value is not a post shape that pins something, whose every '
            'name resolves, with no loop of bare template names, a '
            'maxRequestsPerPost of 1 or more, and slots of a post\'s text or '
            'a card\'s, a card being one body that always shows whatItDoes and '
            'change and carries each button\'s value exactly once, and a '
            'text part exactly once in each item of a text in parts and '
            'nowhere else',
          ),
        );
        expect(
          () => PostShape.fromJson(
            JsonValue.parse({
              ...cardShapeJson(),
              'templates': {
                'card': object({
                  'channel': {'pinned': 'channel'},
                  'thread_ts': {'pinned': 'thread_ts'},
                  'approve': cardSecret('approve'),
                  'refuse': cardSecret('refuse'),
                  'why': text('slack', source: 'reason'),
                }),
              },
            }),
          ),
          refusedAs(
            '`templates{0}.object{4}.text.source` is not a text source: post, '
            'why, whatItDoes or change',
          ),
        );
      },
    );

    test('lists each slot with its source, and is never drawn from a shape '
        'alone', () {
      expect(
        [for (final s in cardShape.textSlots) s.source],
        unorderedEquals([
          TextSource.why,
          TextSource.whatItDoes,
          TextSource.change,
        ]),
      );
      expect(
        drawFromShape(
          shape: cardShape,
          to: slackEndpoint,
          trajectory: trajectory,
          text: PostText.parse('anything')!,
        ),
        isNull,
      );
    });
  });
}
