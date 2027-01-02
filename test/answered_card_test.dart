// An answered card replaces the one that was posted: the same words and how
// it ended, no secrets, and one message, the card's own.
import 'dart:convert';
import 'dart:math';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

final _nick = CardPersonName.of('Nick')!;
final _posted = PostedMessage.answering(
  slackEndpoint,
  ServerAssignedMessageId.parse('1712345678.000100')!,
);

AnsweredCardGranting _change({
  AnsweredCardShape? shape,
  ApprovalCardGrant? card,
  PostedMessage? posted,
  CardResult? result,
}) => AnsweredCardGrant.of(
  shape: shape ?? answeredShape,
  card: card ?? grantedCard(),
  posted: posted ?? _posted,
  result: result ?? CardApproved(_nick),
);

AnsweredCardGrant _granted(AnsweredCardGranting granting) => switch (granting) {
  AnsweredCardGranted(:final grant) => grant,
  AnsweredCardNotGranted(:final why) => throw StateError('not granted: $why'),
};

Matcher _notGranted(Matcher why) =>
    isA<AnsweredCardNotGranted>().having((n) => n.why, 'why', why);

ProposedRequest _request(GrantToPost grant) => switch (grant.sending) {
  PostSentAsWebRequests(:final requests) => requests.single.proposed,
  PostBodiesToConversation() => throw StateError('no web request'),
};

Object? _body(GrantToPost grant) => switch (_request(grant).body) {
  TextRequestBody(:final text) => jsonDecode(text),
  BuiltFile() || null => null,
};

/// [json] sent by [method] to an address that names the message, as Teams'
/// change of an activity is.
Map<String, Object?> _byAddress(
  Map<String, Object?> json, {
  String? method = 'put',
  List<Object?>? segments,
}) => {
  ...json,
  'webRequests': {
    'method': ?method,
    'address': {
      'base': {'literal': 'https://teams.example/v3/'},
      'segments':
          segments ??
          [
            {'literal': 'activities'},
            changedMessage,
          ],
    },
    'response': slackReadingRule.toJson(),
  },
};

final _bodyWithoutId = object({
  'channel': {'pinned': 'channel'},
  'blocks': {
    'list': [
      {'result': style()},
      eachField('whatItDoes'),
      eachField('change'),
    ],
  },
});

Outcome<WebResponse> _ok(String body) => Ran(
  SuccessfulResponse(
    ResponseStatus.parse(200)! as SuccessfulStatus, // cast-ok: 200 is a 2xx
    body: TextBody(body),
  ),
);

void main() {
  group('how a card ended', () {
    test('is said in our words, with the name of who answered', () {
      expect(CardApproved(_nick).words.value, 'Approved by Nick');
      expect(CardRefused(_nick).words.value, 'Refused by Nick');
      expect(const CardTimedOut().words.value, 'Timed out');
    });

    test('reads back as it was written', () {
      for (final (result, json) in [
        (CardApproved(_nick), {'approvedBy': 'Nick'}),
        (CardRefused(_nick), {'refusedBy': 'Nick'}),
        (const CardTimedOut(), {'timedOut': <String, Object?>{}}),
      ]) {
        expect(result.toJson(), json);
        expect(CardResult.fromJson(JsonValue.parse(json)), result);
      }
    });

    test('is one of three, never two and never something else', () {
      for (final json in [
        {'approvedBy': 'Nick', 'refusedBy': 'Nick'},
        {
          'timedOut': {'by': 'Nick'},
        },
        {'failed': <String, Object?>{}},
        <String, Object?>{},
        {'approvedBy': ''},
        {'approvedBy': 'a\nb'},
        {'approvedBy': 'a\u200Bb'},
      ]) {
        expect(
          () => CardResult.fromJson(JsonValue.parse(json)),
          throwsA(isA<JsonFieldException>()),
          reason: '$json',
        );
      }
    });

    test('names a person on one line, hidden characters shown, and words in '
        'stored order', () {
      for (final bad in ['', ' ', 'a\nb', '\uFFFE']) {
        expect(CardPersonName.of(bad), isNull);
      }
      final hidden = CardPersonName.of('Ni\u202Eck')!;
      expect(CardApproved(hidden).words.value, 'Approved by Ni⟨U+202E⟩ck');
      expect(CardPersonName.parse(hidden.shown), hidden);
      const alef = '\u05D0\u05D1', mark = '\u200E';
      expect(
        CardApproved(CardPersonName.of(alef)!).words.value,
        '${mark}Approved by $alef$mark',
      );
      expect('$hidden', 'CardPersonName(code points: 12)');
    });
  });

  test('a change says what the card said and how it ended, names the message '
      'and holds no secret', () {
    final granted = _granted(_change());
    expect(_body(granted), {
      'channel': 'C123',
      'ts': '1712345678.000100',
      'blocks': [
        'Approved by Nick',
        'Effect',
        'lets this agency post to WhatsApp',
        'Row',
        'post-whatsapp',
        'Place',
        'any',
        'so I can answer the customer',
      ],
    });
    expect(_request(granted).method, Method.post);
    expect(_request(granted).path.value, '/api/chat.update');
    expect(_request(granted).account, hart);
    expect(granted.driver, cardShape.driver);
    for (final secret in [approveSecret, refuseSecret]) {
      expect(jsonEncode(granted.toJson()), isNot(contains(secret.hex)));
    }
  });

  test('a change may name the message in its address, with another method', () {
    for (final (method, sent) in [
      ('put', Method.put),
      ('patch', Method.patch),
      (null, Method.post),
    ]) {
      final shape = answeredCardShape(
        _byAddress(answeredShapeJson(body: _bodyWithoutId), method: method),
      );
      final posted = PostedMessage.answering(
        slackEndpoint,
        ServerAssignedMessageId.parse('1712-ab_C')!,
      );
      final request = _request(_granted(_change(shape: shape, posted: posted)));
      expect(request.method, sent);
      expect(request.path.value, '/v3/activities/1712-ab_C');
      expect(PostShape.fromJson(shape.toJson()).id, shape.id);
      for (final id in ['a/b', 'a%2Fb', 'a.b', 'a:1', '../17']) {
        expect(
          _change(
            shape: shape,
            posted: PostedMessage.answering(
              slackEndpoint,
              ServerAssignedMessageId.parse(id)!,
            ),
          ),
          _notGranted(isA<CardNotForThisConversation>()),
          reason: '$id, which a server could read as something else',
        );
      }
    }
  });

  group('a change is of the card it is granted from, and', () {
    test('is refused for a message in another conversation', () {
      final elsewhere = PostEndpoint.of(slackEndpoint.platform, {
        ...slackEndpoint.pinMap,
        PinName.parse('channel')!: 'C999',
      })!;
      expect(
        _change(posted: PostedMessage.answering(elsewhere, _posted.id)),
        _notGranted(isA<CardNotForThisConversation>()),
      );
    });

    test('is refused through another driver than the one that posted it', () {
      expect(
        _change(
          shape: answeredCardShape({
            ...answeredShapeJson(),
            'driver': 'other-driver',
          }),
        ),
        _notGranted(isA<CardNotForThisConversation>()),
      );
    });

    test('is refused through a shape of another platform, or one that needs a '
        'pin the conversation lacks', () {
      for (final shape in [
        {...answeredShapeJson(), 'platform': 'teams'},
        answeredShapeJson(
          body: object({
            'ts': changedMessage,
            'team': {'pinned': 'team'},
            'blocks': {
              'list': [
                {'result': style()},
                eachField('whatItDoes'),
                eachField('change'),
              ],
            },
          }),
        ),
      ]) {
        expect(
          _change(shape: answeredCardShape(shape)),
          _notGranted(isA<CardNotForThisConversation>()),
        );
      }
    });

    test('says when it is too long, and which part', () {
      AnsweredCardShape short(Map<String, Object?> result, {int? mostBytes}) =>
          answeredCardShape(
            answeredShapeJson(
              blocks: [
                {'result': result},
                eachField('whatItDoes'),
                eachField('change'),
              ],
              mostBytes: mostBytes,
            ),
          );
      // Longer than any name the rules take.
      final long = CardRefused(CardPersonName.of('N' * 90)!);
      expect(
        _change(shape: short(style(maxLength: 101)), result: long),
        isA<AnsweredCardGranted>(),
      );
      expect(
        _change(shape: short(style(maxLength: 100)), result: long),
        _notGranted(
          isA<CardTooLong>().having(
            (c) => c.what,
            'what',
            isA<ResultIsTooLong>(),
          ),
        ),
      );
      expect(
        _change(shape: short(style(), mostBytes: 50)),
        _notGranted(
          isA<CardTooLong>().having(
            (c) => c.what,
            'what',
            isA<WholeCardIsTooLong>(),
          ),
        ),
      );
    });
  });

  test('a grant reads back, and is never read as the card or the card as '
      'it', () {
    final granted = _granted(_change(result: const CardTimedOut()));
    final json = granted.toJson();
    expect(
      json.keys,
      unorderedEquals([
        'shape',
        'to',
        'asAccount',
        'trajectory',
        'content',
        'changedMessage',
        'result',
      ]),
    );
    final back = GrantToPost.fromJson(readUnder(ConsumerField.granted, json));
    expect(back, isA<AnsweredCardGrant>());
    expect(back.toJson(), json);
    expect(_body(back), _body(granted));
    final card = grantedCard().toJson();
    for (final mixed in [
      {...json, 'shape': cardShapeJson()},
      {...card, 'shape': answeredShapeJson()},
      {...json, 'cardSecrets': cardSecrets.toJson()},
    ]) {
      expect(
        () => GrantToPost.fromJson(JsonValue.parse(mixed)),
        throwsA(isA<JsonFieldException>()),
      );
    }
    expect(
      () => GrantToPost.fromJson(
        readUnder(ConsumerField.granted, {
          ...json,
          'content': card['content'],
          'shape': {...answeredShapeJson(), 'platform': 'teams'},
        }),
      ),
      refusedAs(
        '`granted` is not an answered card its shape has room for, on a '
        'message its shape can change',
      ),
    );
  });

  test('an answer that names another message is not taken for the change', () {
    Outcome<List<PostedMessage>> read(String ts) =>
        switch (_granted(_change()).sending) {
          final PostSentAsWebRequests web => web.outcomeOf([
            _ok('{"ok":true,"ts":"$ts"}'),
          ]),
          PostBodiesToConversation() => throw StateError('no web request'),
        };
    expect(
      read(_posted.id.value),
      isA<Ran<List<PostedMessage>>>().having((r) => r.output, 'output', [
        _posted,
      ]),
    );
    expect(read('1712345678.000200'), isA<StoppedPartway<Object>>());
  });

  test('a 2xx that names no message is the change done, unless the site says '
      'in the body whether it worked', () {
    final byStatus = {
      ...answeredShapeJson(),
      'webRequests': {
        'address': {
          'base': {'literal': 'https://slack.com/api/'},
          'segments': [
            {'literal': 'chat.update'},
          ],
        },
        'response': teamsReadingRule.toJson(),
      },
    };
    Outcome<List<PostedMessage>> read(
      Map<String, Object?> shape,
      String body,
    ) => switch (_granted(_change(shape: answeredCardShape(shape))).sending) {
      final PostSentAsWebRequests web => web.outcomeOf([_ok(body)]),
      PostBodiesToConversation() => throw StateError('no web request'),
    };
    final done = isA<Ran<List<PostedMessage>>>().having(
      (r) => r.output,
      'output',
      [_posted],
    );
    expect(read(byStatus, ''), done);
    expect(read(byStatus, '{}'), done);
    expect(read(byStatus, '{"id":"${_posted.id.value}"}'), done);
    expect(read(byStatus, '{"id":"9"}'), isA<StoppedPartway<Object>>());
    for (final body in [
      '',
      '{}',
      '{"ok":false,"error":"new"}',
      '{"ok":true}',
    ]) {
      expect(
        read(answeredShapeJson(), body),
        isA<StoppedPartway<Object>>(),
        reason: body,
      );
    }
  });

  test('its shape says by name which of the conversation\'s pins it has no use '
      'for, so one that is forgotten fits no conversation', () {
    expect(answeredShape.pinNames, {PinName.parse('channel')!});
    expect(answeredShape.pinsNotUsed, {PinName.parse('thread_ts')!});
    expect(answeredShape.admits(slackEndpoint), isTrue);
    final forgot = answeredCardShape(answeredShapeJson(pinsNotUsed: null));
    expect(forgot.admits(slackEndpoint), isFalse);
    final channelAlone = PostEndpoint.of(slackEndpoint.platform, {
      PinName.parse('channel')!: 'C123',
    })!;
    expect(forgot.admits(channelAlone), isTrue);
    expect(answeredShape.admits(channelAlone), isFalse);
    expect(
      answeredCardShape(answeredShapeJson(pinsNotUsed: ['team']))
          .admits(slackEndpoint),
      isFalse,
    );
    for (final (bad, wanted) in [
      (
        <Object?>[],
        '`answeredCard.pinsNotUsed` is not one or more different pin '
            'names',
      ),
      (
        ['a', 'a'],
        '`answeredCard.pinsNotUsed` is not one or more different pin '
            'names',
      ),
      (['a b'], '`answeredCard.pinsNotUsed[0]` is not a pin name'),
    ]) {
      expect(
        () => answeredCardShape(answeredShapeJson(pinsNotUsed: bad)),
        refusedAs(wanted),
      );
    }
    expect(
      () => answeredCardShape(answeredShapeJson(pinsNotUsed: ['channel'])),
      throwsA(isA<JsonFieldException>()),
      reason: 'a pin it does use',
    );
  });

  test('an address that names the message is refused when any part of it '
      'could be read as more than one', () {
    final shape = answeredCardShape(
      _byAddress(
        answeredShapeJson(body: _bodyWithoutId),
        segments: [
          {'pinned': 'thread_ts'},
          changedMessage,
        ],
      )..update(
        'answeredCard',
        (card) => switch (card) {
          final Map<String, Object?> card => {...card}..remove('pinsNotUsed'),
          _ => card,
        },
      ),
    );
    PostedMessage inThread(String thread) => PostedMessage.answering(
      PostEndpoint.of(slackEndpoint.platform, {
        ...slackEndpoint.pinMap,
        PinName.parse('thread_ts')!: thread,
      })!,
      ServerAssignedMessageId.parse('17')!,
    );
    CardWriting write(String thread) => shape.write(
      posted: inThread(thread),
      trajectory: trajectory,
      content: card(),
      result: const CardTimedOut(),
    );
    expect(write('19:abc@thread.v2'), isA<CardWritten>());
    for (final hostile in ['a?b', 'a/b', r'a\b', 'a#b', '.', '..']) {
      expect(
        write(hostile),
        isA<CardNotForThisConversation>(),
        reason: hostile,
      );
    }
  });

  group('its shape has room for the result of anyone with a name of 64 '
      'characters, as it is written', () {
    PostShape read({
      required int maxLength,
      Map<String, Object?> escapes = const {},
      int? wrapEvery,
    }) {
      final json = answeredShapeJson(
        blocks: [
          {'result': style(maxLength: maxLength, wrapEvery: wrapEvery)},
          eachField('whatItDoes'),
          eachField('change'),
        ],
      );
      return PostShape.fromJson(
        JsonValue.parse({
          ...json,
          'answeredCard': {
            ...?switch (json['answeredCard']) {
              final Map<String, Object?> card => card,
              _ => null,
            },
            'escapeTables': {'slack': escapes},
          },
        }),
      );
    }

    for (final (what, least, escapes, wrapEvery) in [
      // "Approved by " is 12 characters, and a name 64.
      ('as it is', 12 + 64, <String, Object?>{}, null),
      // A place to wrap after the space before "by", then before each.
      ('wrapped', 13 + 64 * 2, <String, Object?>{}, 10),
      ('with each space escaped', 14 + 64 * 2, {' ': ' \u2060'}, null),
      ('with each hyphen escaped', 12 + 64 * 2, {'-': '-\u2060'}, null),
      ('with its widest letter', 12 + 64 * 2, {'q': 'qq'}, null),
      ('with its widest digit', 12 + 64 * 2, {'7': '77'}, null),
      (
        'with two widest letters, one of which ends where it may wrap',
        13 + 64 * 3,
        {'a': 'a\u200B', 'z': 'zz'},
        10,
      ),
    ]) {
      test(what, () {
        int? fits;
        for (var most = 60; most < 400 && fits == null; most++) {
          try {
            read(maxLength: most, escapes: escapes, wrapEvery: wrapEvery);
            fits = most;
          } on JsonFieldException {
            continue;
          }
        }
        expect(fits, least);
      });
    }

    test('so each such name can be said', () {
      // An escape that ends where it may wrap, for the hyphen too.
      const escapes = {
        ' ': '\u00A0\u200B\u200E',
        '-': '-\u200B',
        '1': '\u200E1',
      };
      int? least;
      for (var most = 60; most < 600 && least == null; most++) {
        try {
          read(maxLength: most, escapes: escapes, wrapEvery: 2);
          least = most;
        } on JsonFieldException {
          continue;
        }
      }
      final shape = switch (read(
        maxLength: least!,
        escapes: escapes,
        wrapEvery: 2,
      )) {
        final AnsweredCardShape shape => shape,
        _ => throw StateError('no answered card'),
      };
      final random = Random(5);
      for (var run = 0; run < 3000; run++) {
        final among = [
          'a',
          'Z',
          '1',
          '0',
          if (run.isEven) ' ',
          if (run % 3 == 0) '-',
        ];
        final name = StringBuffer('a');
        while (name.length < 63) {
          final next = among[random.nextInt(among.length)];
          final last = name.toString().substring(name.length - 1);
          if (next == ' ' && last == ' ') continue;
          name.write(next);
        }
        name.write('1');
        expect(
          _change(
            shape: shape,
            result: CardApproved(CardPersonName.of('$name')!),
          ),
          isA<AnsweredCardGranted>(),
          reason: '$name',
        );
      }
    });
  });

  group('its shape is refused', () {
    const wanted =
        'the value is not the shape of an answered card, which pins something '
        'and nothing it says it has no use for, goes by web request, names the message it changes, says the result '
        'once with room for a name of 64 characters, and shows the rest as an approval card does';
    final result = {'result': style()};
    for (final (what, json) in [
      ('when it names no message', answeredShapeJson(body: _bodyWithoutId)),
      (
        'when it says no result',
        answeredShapeJson(
          blocks: [eachField('whatItDoes'), eachField('change')],
        ),
      ),
      (
        'when it says the result twice',
        answeredShapeJson(
          blocks: [
            result,
            result,
            eachField('whatItDoes'),
            eachField('change'),
          ],
        ),
      ),
      (
        'when it leaves out the change',
        answeredShapeJson(blocks: [result, eachField('whatItDoes')]),
      ),
      (
        'when it names an escape table it lacks',
        answeredShapeJson(
          blocks: [
            {'result': style(escape: 'other')},
            eachField('whatItDoes'),
            eachField('change'),
          ],
        ),
      ),
      (
        'when it goes to a pinned conversation',
        {
          ...answeredShapeJson(),
          'toConversation': {'pinned': 'channel'},
        }..remove('webRequests'),
      ),
    ]) {
      test(what, () {
        expect(() => answeredCardShape(json), refusedAs(wanted));
      });
    }

    test('with a secret, or a place for a connector', () {
      for (final part in [cardSecret('approve'), place('x'), sentence]) {
        expect(
          () => answeredCardShape(answeredShapeJson(blocks: [part])),
          throwsA(isA<JsonFieldException>()),
        );
      }
    });

    test('with a method that deletes, or a POST written out', () {
      for (final method in ['delete', 'post', 'PUT']) {
        expect(
          () => answeredCardShape(
            _byAddress(answeredShapeJson(), method: method),
          ),
          refusedAs('`webRequests.method` is not a method: put or patch'),
        );
      }
    });
  });

  test('no other shape changes a message, by its method or its address, nor '
      'says a card\'s result', () {
    for (final json in [
      slackShapeJson(),
      cardShapeJson(),
      {
        ...slackShapeJson(),
        'notice': {
          'body': object({
            'channel': {'pinned': 'channel'},
            'say': sentence,
          }),
        },
      }..remove('post'),
    ]) {
      final plain = [
        {'literal': 'activities'},
      ];
      expect(
        PostShape.fromJson(
          JsonValue.parse(_byAddress(json, method: null, segments: plain)),
        ),
        isA<PostShape>(),
      );
      for (final changing in [
        _byAddress(json, segments: plain),
        _byAddress(json, method: null),
      ]) {
        expect(
          () => PostShape.fromJson(JsonValue.parse(changing)),
          throwsA(isA<JsonFieldException>()),
        );
      }
    }
    for (final part in [
      {'result': style()},
      changedMessage,
    ]) {
      expect(
        () => approvalCardShape(cardShapeJson(blocks: [part])),
        throwsA(isA<JsonFieldException>()),
      );
    }
  });
}
