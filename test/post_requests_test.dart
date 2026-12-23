// A granted post sends exactly what its writer drew, to the endpoint on
// record, and reads each response by the writer's rule; the logbook holds
// only what was drawn, and reading it back rebuilds the same requests.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart';
import 'package:is_node_vocabulary/testing.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';

final _hart = Account.parse('hart-bot')!;

final _teams = Origin.parse('https://smba.trafficmanager.net')!;
final _conversation = WebPath.parse('/v3/conversations/c/activities')!;

final _teamsEndpoint = PostsUnderWebAddress(
  AddressPrefix.of(_teams, PathPrefix.parse('/v3/conversations/c/')!),
);

final _slackEndpoint = PostsWithPinnedBodyFields.at(
  origin: Origin.parse('https://slack.com')!,
  path: WebPath.parse('/api/chat.postMessage')!,
  pinned: PinnedBodyFields.pinning({
    BodyFieldName.parse('channel')!: 'C123',
  }, textField: BodyFieldName.parse('text')!)!,
)!;

final _whatsAppEndpoint = PostsThroughDriverToAddress(
  AddressInExternalSystem.parse('whatsapp-linked:61400000001@g.us')!,
);

JsonPath _pathOf(String key) => JsonPath([JsonKey(JsonFieldName.parse(key)!)]);

/// How Teams' posts are read: every 4xx a refusal, the id at `id`.
final _teamsReadingRule = CreationReadingRule.of(
  refusingStatuses: [
    for (var code = 400; code < 500; code++) RefusingStatus.parse(code)!,
  ],
  createdAt: _pathOf('id'),
)!;

/// How Slack's posts are read: only 429 a refusal, a 2xx `"ok": false`
/// a refusal only for `channel_not_found` or `not_in_channel`, the id at
/// `ts`.
final _slackReadingRule = CreationReadingRule.of(
  refusingStatuses: [RefusingStatus.parse(429)!],
  okField: OkField(
    _pathOf('ok'),
    reason: ReasonField(
      _pathOf('error'),
      refusedWhen: [
        SiteReason.parse('channel_not_found')!,
        SiteReason.parse('not_in_channel')!,
      ],
    ),
  ),
  createdAt: _pathOf('ts'),
)!;

/// A POST of the Teams message [text] to the conversation, as a writer
/// draws one: no account, keeping nothing.
ProposedRequest _teamsPost(String text) => ProposedRequest.change(
  _teams,
  method: ChangingMethod.post,
  path: _conversation,
  body: _teamsBody(text),
);

/// The body of a Teams message saying [text].
TextRequestBody _teamsBody(String text) => TextRequestBody.of(
  jsonEncode({'type': 'message', 'text': text}),
  ContentType.json,
)!;

PostText _text(String text) => PostText.parse(text)!;

final _teamsGrant = GrantToPostUnderWebAddress.of(
  _teamsEndpoint,
  asAccount: _hart,
  drawn: [_teamsPost('a'), _teamsPost('b')],
  readingRule: _teamsReadingRule,
)!;

final _slackGrant = GrantToPostWithPinnedBody.of(
  _slackEndpoint,
  asAccount: _hart,
  pieces: [_text('a'), _text('b')],
  readingRule: _slackReadingRule,
)!;

/// A Slack grant of [n] pieces, so an outcome can hold one per request.
GrantToPostWithPinnedBody _slackOf(int n) => GrantToPostWithPinnedBody.of(
  _slackEndpoint,
  asAccount: _hart,
  pieces: [for (var i = 0; i < n; i++) _text('$i')],
  readingRule: _slackReadingRule,
)!;

/// A Teams grant of [n] requests, so an outcome can hold one per request.
GrantToPostUnderWebAddress _teamsOf(int n) => GrantToPostUnderWebAddress.of(
  _teamsEndpoint,
  asAccount: _hart,
  drawn: [for (var i = 0; i < n; i++) _teamsPost('$i')],
  readingRule: _teamsReadingRule,
)!;

final _whatsAppGrant = GrantToPostThroughDriver.of(
  _whatsAppEndpoint,
  asAccount: _hart,
  pieces: [_text('a')],
)!;

/// A pinned-body writer as a module outside this package would write one,
/// from the public library alone: it draws text, never a request.
final class _OnePiece implements WritesPinnedBodyPostRequests {
  @override
  Set<({Origin origin, WebPath path})> get addresses => {
    (
      origin: Origin.parse('https://slack.com')!,
      path: WebPath.parse('/api/chat.postMessage')!,
    ),
  };

  @override
  List<PostText> draw(
    PostsWithPinnedBodyFields to,
    TrajectoryId trajectory,
    PostContent content,
  ) => [content.text];

  @override
  CreationReadingRule get readingRule => _slackReadingRule;
}

Outcome<WebResponse> _ok(String body) => Ran(
  SuccessfulResponse(
    ResponseStatus.parse(200)! as SuccessfulStatus, // cast-ok: 200 is a 2xx
    body: TextBody(body),
  ),
);

Outcome<WebResponse> _failed(int code) => Ran(
  UnsuccessfulResponse(
    ResponseStatus.parse(code)!
        as UnsuccessfulStatus, // cast-ok: the tests pass a 4xx or 5xx
  ),
);

/// [granted]'s JSON, as the logbook holds it, with [changes] laid over.
JsonValue _rewritten(GrantToPost granted, Map<String, Object?> changes) =>
    readUnder(ConsumerField.granted, {
      ...granted.toJson().toJson(),
      ...changes,
    });

void main() {
  test('a pinned-body writer draws only the text of each message', () {
    final pieces = _OnePiece().draw(
      _slackEndpoint,
      TrajectoryId.startedBy(fixtureEntryId('a trajectory')),
      PostContent(text: _text('done')),
    );
    expect(pieces.map((piece) => piece.value), ['done']);
    expect(
      _slackEndpoint.pinned.postBody(pieces.single),
      JsonObject.of({'channel': 'C123', 'text': 'done'}),
    );
  });

  group('a grant is built only from what its writer drew', () {
    test('a Teams writer whose requests keep no text still has them keep '
        'text, so the rule can read the id', () {
      expect(
        [for (final r in _teamsGrant.requests) r.proposed.keep],
        [BodyToKeep.text, BodyToKeep.text],
      );
      expect(
        _teamsGrant.requests.map((r) => r.keeps),
        everyElement(_teamsReadingRule.keeps),
      );
      expect(
        _teamsGrant.requests.map((r) => r.proposed.account),
        everyElement(_hart),
        reason: 'the account is the grant\'s, never the writer\'s',
      );
    });

    test('nothing drawn, a request that is not a POST, one naming its own '
        'account or one outside the prefix is no grant', () {
      GrantToPostUnderWebAddress? grantOf(List<ProposedRequest> drawn) =>
          GrantToPostUnderWebAddress.of(
            _teamsEndpoint,
            asAccount: _hart,
            drawn: drawn,
            readingRule: _teamsReadingRule,
          );
      expect(grantOf([]), isNull);
      expect(
        grantOf([ProposedRequest.get(_teams, path: _conversation)]),
        isNull,
      );
      for (final method in [
        ChangingMethod.put,
        ChangingMethod.patch,
        ChangingMethod.delete,
      ]) {
        expect(
          grantOf([
            _teamsPost('a'),
            ProposedRequest.change(
              _teams,
              method: method,
              path: _conversation,
              body: _teamsBody('a'),
            ),
          ]),
          isNull,
          reason: '$method is not a post, even after a POST',
        );
      }
      expect(
        grantOf([
          ProposedRequest.change(
            _teams,
            method: ChangingMethod.post,
            path: _conversation,
            body: BuiltFile(ObjectId.parse('ab' * 32)!, ContentType.json),
          ),
        ]),
        isNull,
        reason: 'a post says text, never a built file',
      );
      expect(
        grantOf([
          _teamsPost('a'),
          ProposedRequest.changeWithNoBody(
            _teams,
            method: ChangingMethod.post,
            path: _conversation,
          ),
        ]),
        isNull,
        reason: 'a post with no body says nothing',
      );
      expect(
        grantOf([
          ProposedRequest.change(
            _teams,
            method: ChangingMethod.post,
            path: _conversation,
            account: Account.parse('other-bot')!,
            body: _teamsBody('a'),
          ),
        ]),
        isNull,
      );
      expect(
        grantOf([
          ProposedRequest.change(
            _teams,
            method: ChangingMethod.post,
            path: WebPath.parse('/v3/conversations/d/activities')!,
            body: _teamsBody('a'),
          ),
        ]),
        isNull,
      );
    });

    test('a pinned-body piece is sent as the endpoint\'s post body, as '
        'JSON with its charset, following no redirect', () {
      expect(
        [
          for (final r in _slackGrant.requests)
            jsonDecode((r.proposed.body! as TextRequestBody).text),
        ],
        [
          {'channel': 'C123', 'text': 'a'},
          {'channel': 'C123', 'text': 'b'},
        ],
      );
      expect(
        _slackGrant.requests.map((r) => r.proposed.body!.contentType),
        everyElement(pinnedPostContentType),
      );
      expect(
        _slackGrant.requests.map((r) => r.redirects),
        everyElement(isA<FollowsNoRedirect>()),
      );
    });

    test('no pieces is no grant', () {
      expect(
        GrantToPostWithPinnedBody.of(
          _slackEndpoint,
          asAccount: _hart,
          pieces: [],
          readingRule: _slackReadingRule,
        ),
        isNull,
      );
      expect(
        GrantToPostThroughDriver.of(
          _whatsAppEndpoint,
          asAccount: _hart,
          pieces: [],
        ),
        isNull,
      );
    });
  });

  group('the logbook form', () {
    test('every case reads back as the grant it was, to the same JSON', () {
      for (final granted in [_teamsGrant, _slackGrant, _whatsAppGrant]) {
        final json = granted.toJson();
        final back = GrantToPost.fromJson(
          readUnder(ConsumerField.granted, json),
        );
        expect(back.toJson(), json);
        expect(back.to, granted.to);
        expect(back.asAccount, granted.asAccount);
      }
    });

    test('a read-back grant sends the same requests, read by the same '
        'rule', () {
      for (final granted in [_teamsGrant, _slackGrant]) {
        final back = GrantToPost.fromJson(
          readUnder(ConsumerField.granted, granted.toJson()),
        );
        (List<GrantedRequest>, CreationReadingRule) sentAndRead(
          GrantToPost g,
        ) => switch (g) {
          GrantToPostAsWebRequests(:final requests, :final readingRule) => (
            requests,
            readingRule,
          ),
          GrantToPostThroughDriver() => fail('not sent as web requests'),
        };
        final (requests, rule) = sentAndRead(back);
        final (wantRequests, wantRule) = sentAndRead(granted);
        expect(rule, wantRule);
        expect(
          [for (final r in requests) encodeGrantedRequest(r)],
          [for (final r in wantRequests) encodeGrantedRequest(r)],
        );
      }
    });

    test('holds what was drawn, never the requests built from it', () {
      final json = _teamsGrant.toJson();
      expect(
        json.keys,
        unorderedEquals(['to', 'asAccount', 'drawn', 'readingRule']),
      );
      expect(
        _slackGrant.toJson().keys,
        unorderedEquals(['to', 'asAccount', 'pieces', 'readingRule']),
      );
      expect(
        _whatsAppGrant.toJson().keys,
        unorderedEquals(['to', 'asAccount', 'pieces']),
      );
    });

    test('a grant with no reading rule, or one that does not read, is '
        'refused under its own field', () {
      final noRule = {..._slackGrant.toJson().toJson()}..remove('readingRule');
      expect(
        () => GrantToPost.fromJson(readUnder(ConsumerField.granted, noRule)),
        refusedUnder('granted'),
      );
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_slackGrant, {
            'readingRule': {
              ..._slackReadingRule.toJson().toJson(),
              'refusingStatuses': [500],
            },
          }),
        ),
        refusedUnder('granted.readingRule'),
      );
    });

    test('a drawn request that can not be read is refused by its whole '
        'path, never repeating what it held', () {
      final drawn =
          encodeProposedRequest(_teamsPost('a'))!
              as Map<
                String,
                Object?
              >; // cast-ok: a request encodes as an object
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_teamsGrant, {
            'drawn': [
              {...drawn, 'method': 'marker-SENTINEL'},
            ],
          }),
        ),
        throwsA(
          isA<JsonFieldException>().having(
            (e) => e.message,
            'message',
            allOf(
              startsWith('`granted.drawn[0].method`'),
              isNot(contains('SENTINEL')),
            ),
          ),
        ),
      );
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_teamsGrant, {'drawn': 'marker-SENTINEL'}),
        ),
        refusedUnder('granted.drawn'),
      );
    });

    test('a grant its case\'s `of` refuses is refused as a whole', () {
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_teamsGrant, {'drawn': <Object?>[]}),
        ),
        refusedAs(
          '`granted` is not a post that can be granted to its endpoint',
        ),
      );
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_teamsGrant, {
            'drawn': [
              encodeProposedRequest(
                ProposedRequest.change(
                  _teams,
                  method: ChangingMethod.post,
                  path: WebPath.parse('/v3/conversations/d/activities')!,
                  body: _teamsBody('a'),
                ),
              ),
            ],
          }),
        ),
        refusedAs(
          '`granted` is not a post that can be granted to its endpoint',
        ),
        reason: 'a request outside the endpoint\'s prefix',
      );
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_teamsGrant, {
            'drawn': [
              encodeProposedRequest(
                ProposedRequest.change(
                  _teams,
                  method: ChangingMethod.post,
                  path: _conversation,
                  body: BuiltFile(ObjectId.parse('ab' * 32)!, ContentType.json),
                ),
              ),
            ],
          }),
        ),
        refusedAs(
          '`granted` is not a post that can be granted to its endpoint',
        ),
        reason: 'a post says text, never a built file',
      );
    });

    test('a post sent as web requests reads back as the grant it was, '
        'and one through a driver is refused at its endpoint', () {
      for (final granted in [_teamsGrant, _slackGrant]) {
        final json = granted.toJson();
        final back = GrantToPostAsWebRequests.fromJson(
          readUnder(ConsumerField.granted, json),
        );
        expect(back.toJson(), json);
        expect(back.to, granted.to);
      }
      expect(
        () => GrantToPostAsWebRequests.fromJson(
          readUnder(ConsumerField.granted, _whatsAppGrant.toJson()),
        ),
        refusedAs('`granted.to` is not a post endpoint sent as web requests'),
      );
      expect(
        () => GrantToPostAsWebRequests.fromJson(
          _rewritten(_teamsGrant, {'drawn': <Object?>[]}),
        ),
        refusedAs(
          '`granted` is not a post that can be granted to its endpoint',
        ),
      );
    });

    test('an account that is not one is refused at its field', () {
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_whatsAppGrant, {'asAccount': 'not an account!'}),
        ),
        refusedAs('`granted.asAccount` is not an account'),
      );
    });

    test('a field a case does not write is refused', () {
      expect(
        () => GrantToPost.fromJson(
          _rewritten(_whatsAppGrant, {
            'readingRule': _slackReadingRule.toJson(),
          }),
        ),
        refusedUnder('granted'),
      );
    });
  });

  group("a post's reading rule", () {
    test('a refusal the rule lists posted nothing', () {
      expect(
        _slackOf(1)
            .outcomeOf([_ok('{"ok":false,"error":"channel_not_found"}')]),
        isA<NothingRan>(),
      );
      expect(_teamsOf(1).outcomeOf([_failed(403)]), isA<NothingRan>());
    });

    test('a false with a reason the rule does not list, or none, may have '
        'posted, so it stops partway', () {
      for (final body in [
        '{"ok":false,"error":"internal_error"}',
        '{"ok":false}',
      ]) {
        expect(
          _slackOf(1).outcomeOf([_ok(body)]),
          isA<StoppedPartway<List<PostedMessage>>>(),
          reason: body,
        );
      }
      expect(
        _teamsOf(1).outcomeOf([_failed(503)]),
        isA<StoppedPartway<List<PostedMessage>>>(),
      );
    });

    test('a posted message is answered at the granted endpoint', () {
      expect(
        _slackOf(1).outcomeOf([_ok('{"ok":true,"ts":"1712345678.000100"}')]),
        isA<Ran<List<PostedMessage>>>().having((r) => r.output, 'output', [
          PostedWithPinnedBodyFields.answering(
            _slackEndpoint,
            ServerAssignedMessageId.parse('1712345678.000100')!,
          ),
        ]),
      );
      expect(
        _teamsOf(1).outcomeOf([_ok('{"id":"1:abc"}')]),
        isA<Ran<List<PostedMessage>>>().having((r) => r.output, 'output', [
          PostedUnderWebAddress.answering(
            _teamsEndpoint,
            ServerAssignedMessageId.parse('1:abc')!,
          ),
        ]),
        reason: "a Teams id may hold ':'",
      );
    });

    test('a pinned-body id outside letters, digits, `.`, `_` and `-` '
        'stops partway naming its length, never its text, keeping every '
        'other message read', () {
      final outcome = _slackOf(3).outcomeOf([
        _ok('{"ok":true,"ts":"1.1"}'),
        _ok('{"ok":true,"ts":"1:2"}'),
        _ok('{"ok":true,"ts":"1.3"}'),
      ]);
      expect(
        outcome,
        isA<StoppedPartway<List<PostedMessage>>>()
            .having((s) => s.done, 'done', [
              for (final ts in ['1.1', '1.3'])
                PostedWithPinnedBodyFields.answering(
                  _slackEndpoint,
                  ServerAssignedMessageId.parse(ts)!,
                ),
            ])
            .having(
              (s) => s.why,
              'why',
              allOf(
                contains('not a message id: one of 3 characters'),
                isNot(contains('1:2')),
              ),
            ),
      );
      for (final directory in ['.', '..']) {
        expect(
          _slackOf(1).outcomeOf([_ok('{"ok":true,"ts":"$directory"}')]),
          isA<StoppedPartway<List<PostedMessage>>>()
              .having((s) => s.done, 'done', isEmpty)
              .having(
                (s) => s.why,
                'why',
                'not a message id: one of ${directory.length} characters',
              ),
          reason: '$directory names a directory in an address',
        );
      }
      final unprintable = _slackOf(1)
          .outcomeOf([_ok('{"ok":true,"ts":"a\\u202eb"}')]);
      expect(
        unprintable,
        isA<StoppedPartway<List<PostedMessage>>>().having(
          (s) => s.why,
          'why',
          allOf(contains('one of 3 characters'), isNot(contains('\u202e'))),
        ),
      );
    });

    test('fewer outcomes than requests stopped partway, keeping what '
        'posted, even when every one sent posted', () {
      final posted = _ok('{"ok":true,"ts":"1.1"}');
      expect(
        _slackOf(2).outcomeOf([posted]),
        isA<StoppedPartway<List<PostedMessage>>>()
            .having((s) => s.done, 'done', hasLength(1))
            .having((s) => s.why, 'why', 'request 2 of 2 has no outcome'),
      );
      expect(
        _teamsOf(3).outcomeOf([_failed(503)]),
        isA<StoppedPartway<List<PostedMessage>>>().having(
          (s) => s.why,
          'why',
          endsWith('; requests 2 to 3 of 3 have no outcome'),
        ),
      );
      expect(
        _teamsOf(2).outcomeOf([_failed(403)]),
        isA<NothingRan>(),
        reason: 'nothing sent posted, and the rest were never sent',
      );
      expect(_slackOf(2).outcomeOf([]), isA<NothingRan>());
    });

    test('more outcomes than requests is a fault in the driver', () {
      final posted = _ok('{"ok":true,"ts":"1.1"}');
      expect(
        () => _slackOf(1).outcomeOf([posted, posted]),
        throwsArgumentError,
      );
    });
  });
}
