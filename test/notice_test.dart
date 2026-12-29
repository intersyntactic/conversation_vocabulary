// A notice that something was refused is all our side's: a shape of its own
// kind, which holds nothing a connector or an agent fills in.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

const _refused =
    'That reply would take 140 messages, and the limit here is 20.';

NoticeGrant? _grant({
  TurnAfterRefusal turn = TurnAfterRefusal.ends,
  String says = _refused,
  NoticeShape? shape,
  PostEndpoint? to,
}) => NoticeGrant.of(
  shape: shape ?? noticeShape,
  to: to ?? xflowEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  notice: RefusalNotice(sentence: PostText.parse(says)!, turn: turn),
);

List<Object?> _sent(NoticeGrant grant) => switch (grant.sending) {
  PostBodiesToConversation(:final bodies) => [
    for (final body in bodies) body.toJson(),
  ],
  PostSentAsWebRequests() => throw ArgumentError('sent by web request'),
};

NoticeShape _shape(Map<String, Object?> body) =>
    noticeShapeOf(withBody(noticeShapeJson(), body));

void main() {
  test('is one message holding the sentence whole and the shape\'s own word '
      'for whether the turn ends', () {
    expect(_sent(_grant()!), [
      {'kind': 'posted', 'text': _refused},
    ]);
    expect(_sent(_grant(turn: TurnAfterRefusal.goesOn)!), [
      {'kind': 'refusedAlongTheWay', 'text': _refused},
    ]);
  });

  test('needs no word for whether the turn ends, and holds fixed parts, pins '
      'and the trajectory\'s id like any message', () {
    final shape = _shape(
      object({
        'type': fixed('message'),
        'to': {'pinned': 'conversation'},
        'in': {
          'list': [
            object({
              'say': sentence,
              'id': {'trajectory': <String, Object?>{}},
            }),
          ],
        },
      }),
    );
    expect(_sent(_grant(shape: shape)!), [
      {
        'type': 'message',
        'to': xflowEndpoint.pinned(PinName.parse('conversation')!),
        'in': [
          {'say': _refused, 'id': trajectory.hex},
        ],
      },
    ]);
  });

  test('may be told in JSON of any kind that the turn ends', () {
    final shape = _shape(
      object({
        'say': sentence,
        'done': {
          'whetherTurnEnds': {'ends': true, 'goesOn': null},
        },
      }),
    );
    expect(_sent(_grant(shape: shape, turn: TurnAfterRefusal.goesOn)!), [
      {'say': _refused, 'done': null},
    ]);
  });

  test('is escaped as its shape says, so none of it is read as markup', () {
    expect(_sent(_grant(says: 'a & <!channel>')!), [
      {'kind': 'posted', 'text': 'a &amp; &lt;!channel&gt;'},
    ]);
  });

  test('is refused when, once escaped, it is longer than its shape takes', () {
    expect(_grant(says: 'x' * 200), isNotNull);
    expect(_grant(says: 'x' * 201), isNull);
    expect(_grant(says: '&${'x' * 196}'), isNull, reason: 'it is 201 escaped');
    expect(_grant(says: '&${'x' * 195}'), isNotNull);
  });

  test('has a part only with room for something, and escapes JSON carries', () {
    expect(SentencePart.of(EscapeTable.none, maxLength: 0), isNull);
    expect(SentencePart.of(EscapeTable.none, maxLength: 1), isNotNull);
    expect(
      SentencePart.of(EscapeTable.of({'a': '\uFFFE'})!, maxLength: 1),
      isNull,
    );
    expect(
      () => _shape(
        object({
          'a': {
            'sentence': {'escape': <String, Object?>{}, 'maxLength': 0},
          },
        }),
      ),
      refusedAs(
        '`notice.body.object{0}.sentence` is not a notice\'s sentence with a '
        'maxLength of 1 or more',
      ),
    );
  });

  group('when the agent stopped', () {
    const again = 'Press <Close>, then ask me again.';
    Map<String, Object?> json(Object? toStartAgain) => {
      ...noticeShapeJson(),
      'notice': {
        'body': object({'text': sentence}),
        'toStartAgain': toStartAgain,
      },
    };
    final shape = noticeShapeOf(json(again));

    test('says how to start again, in the shape\'s words, escaped too', () {
      expect(
        _sent(
          _grant(
            shape: shape,
            says: 'I <stopped>.',
            turn: TurnAfterRefusal.agentStopped,
          )!,
        ),
        [
          {
            'text':
                'I &lt;stopped&gt;. Press &lt;Close&gt;, then ask me again.',
          },
        ],
      );
    });

    test('and only then', () {
      expect(_sent(_grant(shape: shape, says: 'No.')!), [
        {'text': 'No.'},
      ]);
      expect(
        _sent(_grant(says: 'I stopped.', turn: TurnAfterRefusal.agentStopped)!),
        [
          {'kind': 'posted', 'text': 'I stopped.'},
        ],
        reason: 'its shape has no way to start again',
      );
    });

    test('counts those words towards the most the sentence may be', () {
      final escaped = again
          .replaceAll('<', '&lt;')
          .replaceAll('>', '&gt;')
          .length;
      final fits = 'x' * (200 - 1 - escaped);
      expect(
        _grant(shape: shape, says: fits, turn: TurnAfterRefusal.agentStopped),
        isNotNull,
      );
      expect(
        _grant(
          shape: shape,
          says: '${fits}x',
          turn: TurnAfterRefusal.agentStopped,
        ),
        isNull,
      );
      expect(_grant(shape: shape, says: '${fits}x'), isNotNull);
    });

    test('its shape is refused when those words leave no room for a '
        'sentence, so nobody would be told', () {
      expect(noticeShapeOf(json('x' * 198)), isNotNull);
      for (final long in ['x' * 199, 'x' * 300, '&${'x' * 194}']) {
        expect(
          () => noticeShapeOf(json(long)),
          throwsA(isA<JsonFieldException>()),
        );
      }
      expect(noticeShapeOf(json('&${'x' * 193}')), isNotNull);
    });

    test('its shape reads back, and never has blank words for it', () {
      expect(shape.toJson(), json(again));
      expect(shape.toStartAgain, PostText.parse(again));
      expect(noticeShape.toStartAgain, isNull);
      for (final bad in [' ', '', null]) {
        expect(
          () => noticeShapeOf(json(bad)),
          throwsA(isA<JsonFieldException>()),
          reason: '$bad',
        );
      }
    });

    test('its app is told the turn ends', () {
      expect(_sent(_grant(turn: TurnAfterRefusal.agentStopped)!), [
        {'kind': 'posted', 'text': _refused},
      ]);
    });

    test('its grant says so, and reads back', () {
      final granted = _grant(
        shape: shape,
        turn: TurnAfterRefusal.agentStopped,
      )!;
      expect(granted.notice.toJson().toJson(), {
        'sentence': _refused,
        'turn': 'agentStopped',
      });
      final back = GrantToPost.fromJson(granted.toJson());
      expect(back.toJson(), granted.toJson());
      expect(
        () => RefusalNotice.fromJson(
          JsonValue.parse({'sentence': 'a', 'turn': 'stopped'}),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });

  test('goes nowhere its shape does not admit', () {
    expect(_grant(to: slackEndpoint), isNull);
  });

  test('its grant reads back, and holds no drawing', () {
    final json = _grant(turn: TurnAfterRefusal.goesOn)!.toJson();
    expect(
      json.keys,
      unorderedEquals(['shape', 'to', 'asAccount', 'trajectory', 'notice']),
    );
    final back = GrantToPost.fromJson(readUnder(ConsumerField.granted, json));
    expect(back, isA<NoticeGrant>());
    expect(back.toJson(), json);
    expect(back.trajectory, trajectory);
    expect(back.driver.name, 'xflow-driver');
  });

  test('its grant is never read under a post\'s shape, nor a post under a '
      'notice\'s', () {
    final notice = _grant()!.toJson();
    final post = grantPost(conversationShape, xflowEndpoint, [
      {'text': _refused},
    ])!.toJson();
    for (final (json, shape) in [
      (notice, conversationShapeJson()),
      (post, noticeShapeJson()),
    ]) {
      expect(
        () => GrantToPost.fromJson(JsonValue.parse({...json, 'shape': shape})),
        throwsA(isA<JsonFieldException>()),
      );
    }
  });

  test('is never blank', () {
    expect(
      () => RefusalNotice.fromJson(
        readUnder(ConsumerField.granted, {'sentence': ' ', 'turn': 'ends'}),
      ),
      refusedAs('`granted.sentence` is not a post text, which is never blank'),
    );
  });

  group('its shape is refused', () {
    const notANotice =
        'the value is not the shape of a notice, which pins something, says '
        'its sentence exactly once, with room for any words to start again, '
        'and whether the turn ends at most once';
    const ends = {
      'whetherTurnEnds': {'ends': 1, 'goesOn': 2},
    };
    for (final (what, body, wanted) in [
      ('with no sentence', object({'a': fixed(_refused)}), notANotice),
      (
        'saying it twice',
        object({
          'a': sentence,
          'b': {
            'list': [sentence],
          },
        }),
        notANotice,
      ),
      (
        'telling twice whether the turn ends',
        object({'a': sentence, 'b': ends, 'c': ends}),
        notANotice,
      ),
      (
        'when both words are the same',
        object({
          'a': sentence,
          'b': {
            'whetherTurnEnds': {'ends': 1, 'goesOn': 1},
          },
        }),
        '`notice.body.object{1}.whetherTurnEnds` is not two different values, '
            'one for a turn that ends',
      ),
      for (final (what, part) in [
        ('a place for a connector', place('text')),
        ('a place that may be left out', place('text', mayBeLeftOut: true)),
        ('a part for a post\'s last message', {'onLastMessageOnly': fixed(1)}),
        ('a card\'s text', why()),
        ('a card\'s secret', cardSecret('approve')),
      ])
        (
          'holding $what',
          object({'a': sentence, 'b': part}),
          '`notice.body.object{1}` is not a part of a message: an object with '
              'one known field',
        ),
    ]) {
      test(what, () => expect(() => _shape(body), refusedAs(wanted)));
    }

    test('pinning nothing', () {
      expect(
        () => noticeShapeOf(
          {...noticeShapeJson(), 'webRequests': slackShapeJson()['webRequests']}
            ..remove('toConversation'),
        ),
        refusedAs(notANotice),
      );
    });
  });
}
