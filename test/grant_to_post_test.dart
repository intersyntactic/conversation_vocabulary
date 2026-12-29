// Our side writes each message of a post from the signed-off shape, the
// conversation's pins and what the connector put in each place, so nothing
// a connector hands back can change where it goes or what is fixed in it.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

PostSentAsWebRequests _web(GrantToPost grant) => switch (grant.sending) {
  final PostSentAsWebRequests web => web,
  PostBodiesToConversation() => throw ArgumentError('no web requests'),
};

/// Each message sent, as the platform reads it.
List<Object?> _sent(GrantToPost grant) => switch (grant.sending) {
  PostSentAsWebRequests(:final requests) => [
    for (final request in requests)
      switch (request.proposed.body) {
        TextRequestBody(:final text) => jsonDecode(text),
        BuiltFile() || null => null,
      },
  ],
  PostBodiesToConversation(:final bodies) => [
    for (final body in bodies) body.toJson(),
  ],
};

OrdinaryPostGrant? _slack(List<Object?> texts) =>
    grantPost(slackShape, slackEndpoint, [
      for (final text in texts) {'text': text},
    ]);

OrdinaryPostGrant? _xflow(Map<String, Object?> places) =>
    grantPost(conversationShape, xflowEndpoint, [places]);

Outcome<WebResponse> _ok(String body) => Ran(
  SuccessfulResponse(
    ResponseStatus.parse(200)! as SuccessfulStatus, // cast-ok: 200 is a 2xx
    body: TextBody(body),
  ),
);

const _blocks = [
  {'type': 'TextBlock', 'text': 'hi'},
];

void main() {
  group('each message is the shape, the pins and the contents', () {
    test('a text goes in as it is, with nothing compared', () {
      expect(_sent(_slack(['a &amp; b', '<!channel>', ''])!), [
        slackBody('a &amp; b').toJson(),
        slackBody('<!channel>').toJson(),
        slackBody('').toJson(),
      ]);
    });

    test('a place inside an object, beside a fixed setting', () {
      final granted = grantPost(whatsAppShape, whatsAppEndpoint, [
        {'text': 'hi'},
      ])!;
      expect(_sent(granted), [
        {
          'messaging_product': 'whatsapp',
          'recipient_type': 'individual',
          'to': '61400000001',
          'type': 'text',
          'text': {'body': 'hi', 'preview_url': false},
        },
      ]);
    });

    test('JSON of any kind goes in whole, and a part for the last message is '
        'in that one alone', () {
      final granted = grantPost(teamsShape, teamsEndpoint, [
        {'blocks': _blocks},
        {'blocks': <Object?>[]},
        {'blocks': _blocks},
      ])!;
      expect(_sent(granted), [
        teamsBody(_blocks, last: false).toJson(),
        teamsBody([], last: false).toJson(),
        teamsBody(_blocks, last: true).toJson(),
      ]);
    });

    test('a place that may be left out takes its key with it', () {
      expect(_sent(_xflow({'text': 'hi'})!), [
        {'kind': 'posted', 'text': 'hi'},
      ]);
      expect(_sent(_xflow({'text': 'hi', 'footer': '1.4s'})!), [
        {'kind': 'posted', 'text': 'hi', 'footer': '1.4s'},
      ]);
    });
  });

  group('contents never decide anything else', () {
    test('a name the shape has no place for is refused, a fixed or pinned '
        'field\'s included', () {
      for (final name in [
        'channel',
        'thread_ts',
        'unfurl_links',
        'reply_broadcast',
        'Text',
      ]) {
        expect(
          grantPost(slackShape, slackEndpoint, [
            {'text': 'hi', name: 'C999'},
          ]),
          isNull,
          reason: name,
        );
      }
      expect(
        _xflow({'text': 'hi', 'kind': 'liveText'}),
        isNull,
        reason: 'what kind of message it is',
      );
    });

    test('an object in a place stays under that place\'s key', () {
      const hostile = {
        'conversation': {'id': '19:other@thread.v2'},
        'type': 'typing',
        'contentType': 'image/png',
      };
      final sent = _sent(
        grantPost(teamsShape, teamsEndpoint, [
          {'blocks': hostile},
        ])!,
      ).single;
      final expected = teamsBody([], last: true).toJson();
      expect(
        jsonEncode(sent),
        jsonEncode(expected).replaceFirst(
          '"body":[]',
          '"body":${jsonEncode(JsonObject.of(hostile))}',
        ),
      );
    });

    test('a place that takes text takes nothing but a string', () {
      for (final other in <Object?>[
        null,
        1,
        true,
        ['a'],
        {'type': 'image', 'image_url': 'https://evil.example/?q=reply'},
      ]) {
        expect(_slack([other]), isNull, reason: '$other');
      }
    });

    test('a place that must be filled is, in every message', () {
      expect(grantPost(slackShape, slackEndpoint, [{}]), isNull);
      expect(
        grantPost(slackShape, slackEndpoint, [
          {'text': 'hi'},
          {},
        ]),
        isNull,
      );
      expect(_xflow({'footer': '1.4s'}), isNull);
    });

    test('a place in the last message alone is refused in the others', () {
      final shape = postShape(
        withBody(
          conversationShapeJson(),
          object({
            'text': place('text', takes: 'text'),
            'end': {'onLastMessageOnly': place('end')},
          }),
        ),
      );
      const said = {'text': 'a'};
      const ended = {'text': 'b', 'end': 1};
      expect(_sent(grantPost(shape, xflowEndpoint, [said, ended])!), [
        said,
        ended,
      ]);
      expect(grantPost(shape, xflowEndpoint, [ended, ended]), isNull);
      expect(grantPost(shape, xflowEndpoint, [said, said]), isNull);
    });

    test('contents deeper than JSON here holds are refused, never thrown', () {
      Object? nested(int levels) {
        Object? value = 1;
        for (var i = 0; i < levels; i++) {
          value = [value];
        }
        return value;
      }

      expect(
        grantPost(teamsShape, teamsEndpoint, [
          {'blocks': nested(jsonObjectNestingLimit - 1)},
        ]),
        isNull,
        reason: 'it fits alone, but not inside the message',
      );
      expect(
        grantPost(teamsShape, teamsEndpoint, [
          {'blocks': nested(20)},
        ]),
        isNotNull,
      );
    });
  });

  test('contents the logbook could not hold inside a grant are refused, so '
      'every grant can be written', () {
    // At the top of the body a value sits two levels deep in its message and
    // five in its grant.
    final shape = postShape(
      withBody(conversationShapeJson(), object({'blocks': place('blocks')})),
    );
    OrdinaryPostGrant? grant(Object? blocks) =>
        grantPost(shape, xflowEndpoint, [
          {'blocks': blocks},
        ]);
    Object? nested(int levels) {
      Object? value = 1;
      for (var i = 0; i < levels; i++) {
        value = [value];
      }
      return value;
    }

    var refused = 0;
    var granted = 0;
    for (var levels = jsonObjectNestingLimit - 40; ; levels++) {
      final DrawnPost drawing;
      try {
        drawing = drawn([
          {'blocks': nested(levels)},
        ]);
        drawing.toJson();
      } on JsonFieldException {
        break; // deeper than any drawing can be
      }
      final post = grant(nested(levels));
      if (post == null) {
        refused++;
      } else {
        granted++;
        JsonObject.of({
          'body': {'granted': post.toJson()},
        });
      }
    }
    expect(granted, greaterThan(0));
    expect(refused, greaterThan(0), reason: 'drawn, but too deep to grant');

    expect(grant(List.filled(jsonValueCountLimit - 500, 0)), isNull);
    expect(grant(List.filled(jsonValueCountLimit - 5000, 0)), isNotNull);
  });

  group('a post as a whole', () {
    test('drawn for another trajectory is refused', () {
      expect(
        grantPost(slackShape, slackEndpoint, [
          {'text': 'hi'},
        ], drawnBy: otherTrajectory),
        isNull,
      );
    });

    test('of more messages than the shape allows is refused', () {
      expect(_slack(['1', '2', '3']), isNotNull);
      expect(_slack(['1', '2', '3', '4']), isNull);
    });

    test('to an endpoint the shape does not admit is refused', () {
      for (final (to, why) in [
        (whatsAppEndpoint, 'another platform'),
        (
          PostEndpoint.of(PlatformName.parse('teams')!, slackEndpoint.pinMap)!,
          'another platform, even with the pins',
        ),
        (
          PostEndpoint.of(slackShape.platform, {
            PinName.parse('channel')!: 'C123',
          })!,
          'a pin missing',
        ),
      ]) {
        expect(
          grantPost(slackShape, to, [
            {'text': 'hi'},
          ]),
          isNull,
          reason: why,
        );
      }
    });
  });

  test('the requests POST each message to the address the endpoint fills in, '
      'as the account, following no redirect', () {
    final request = _web(
      grantPost(teamsShape, teamsEndpoint, [
        {'blocks': _blocks},
      ])!,
    ).requests.single;
    expect('${request.proposed.origin}', 'https://smba.trafficmanager.net');
    expect(
      request.proposed.path.value,
      '/au/v3/conversations/19%3Aabc%40thread.v2/activities',
    );
    expect(request.proposed.account, hart);
    expect(request.redirects, isA<FollowsNoRedirect>());
    expect(
      request.proposed.body,
      isA<TextRequestBody>()
          .having((b) => b.contentType, 'contentType', postContentType)
          .having(
            (b) => b.text,
            'text',
            jsonEncode(teamsBody(_blocks, last: true)),
          ),
    );
  });

  group('the logbook form', () {
    test('reads back as the grant it was, sending the same messages', () {
      for (final granted in [
        _slack(['a', 'b'])!,
        grantPost(teamsShape, teamsEndpoint, [
          {'blocks': _blocks},
        ])!,
        _xflow({'text': 'hi'})!,
      ]) {
        final json = granted.toJson();
        final back = GrantToPost.fromJson(
          readUnder(ConsumerField.granted, json),
        );
        expect(back, isA<OrdinaryPostGrant>());
        expect(back.toJson(), json);
        expect(_sent(back), _sent(granted));
        expect(
          json.keys,
          unorderedEquals(['shape', 'to', 'asAccount', 'drawn']),
          reason: 'the agent\'s text is not in it',
        );
      }
    });

    test('a grant whose contents no longer fit is refused as a whole', () {
      expect(
        () => GrantToPost.fromJson(
          readUnder(ConsumerField.granted, {
            ..._slack(['a'])!.toJson(),
            'drawn': drawn([
              {'text': 'a', 'channel': 'C999'},
            ]).toJson(),
          }),
        ),
        refusedAs(
          '`granted` is not a post whose contents fill the places its shape '
          'has',
        ),
      );
    });

    test('live text is never granted as a post', () {
      expect(
        () => GrantToPost.fromJson(
          readUnder(ConsumerField.granted, {
            ..._xflow({'text': 'hi'})!.toJson(),
            'shape': liveShapeJson(),
          }),
        ),
        refusedAs(
          '`granted.shape` is not the shape of a post, an approval card or a '
          'notice',
        ),
      );
    });

    test('a post is never read under a card\'s shape, nor a card under a '
        'post\'s', () {
      final post = _slack(['a'])!.toJson();
      expect(
        () => GrantToPost.fromJson(
          JsonValue.parse({...post, 'shape': cardShapeJson()}),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => GrantToPost.fromJson(
          JsonValue.parse({
            ...post,
            'drawn': drawnCard(slackBody('a')).toJson(),
          }),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });

  group("a post's reading rule", () {
    PostSentAsWebRequests slackOf(int n) =>
        _web(_slack([for (var i = 0; i < n; i++) '$i'])!);

    test('a refusal the rule lists posted nothing', () {
      expect(
        slackOf(1).outcomeOf([_ok('{"ok":false,"error":"channel_not_found"}')]),
        isA<NothingRan>(),
      );
    });

    test('a posted message is answered at the granted endpoint', () {
      expect(
        slackOf(1).outcomeOf([_ok('{"ok":true,"ts":"1712345678.000100"}')]),
        isA<Ran<List<PostedMessage>>>().having((r) => r.output, 'output', [
          PostedMessage.answering(
            slackEndpoint,
            ServerAssignedMessageId.parse('1712345678.000100')!,
          ),
        ]),
      );
    });

    test('an id that is not a message id stops partway naming its length, '
        'never its text', () {
      expect(
        slackOf(2).outcomeOf([
          _ok('{"ok":true,"ts":"1.1"}'),
          _ok('{"ok":true,"ts":"a\\u202eb"}'),
        ]),
        isA<StoppedPartway<List<PostedMessage>>>()
            .having((s) => s.done, 'done', hasLength(1))
            .having(
              (s) => s.why,
              'why',
              allOf(contains('one of 3 characters'), isNot(contains('\u202e'))),
            ),
      );
    });

    test('fewer outcomes than requests stopped partway', () {
      expect(
        slackOf(2).outcomeOf([_ok('{"ok":true,"ts":"1.1"}')]),
        isA<StoppedPartway<List<PostedMessage>>>().having(
          (s) => s.why,
          'why',
          'request 2 of 2 has no outcome',
        ),
      );
      expect(slackOf(2).outcomeOf([]), isA<NothingRan>());
    });

    test('more outcomes than requests is a fault in the driver', () {
      final posted = _ok('{"ok":true,"ts":"1.1"}');
      expect(() => slackOf(1).outcomeOf([posted, posted]), throwsArgumentError);
    });
  });
}
