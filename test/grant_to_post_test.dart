// A drawn post is granted only when every body fits its shape and every
// text slot is exactly an escaped run of the approved text; the grant
// sends bytes it encoded from what it checked, to the address on record,
// and reads each response by the shape's rule.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

extension on GrantToPost {
  /// The grant's web requests, for a shape that posts by web request.
  PostSentAsWebRequests get web => sending as PostSentAsWebRequests;
}

GrantToPost? _slack(
  List<String> slots, {
  String approved = 'a & b <c>',
  String? footer,
  PostEndpoint? to,
}) => GrantToPost.of(
  shape: slackShape,
  to: to ?? slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: content(approved, footer: footer),
  drawn: drawn([for (final s in slots) slackBody(s)]),
);

GrantToPost? _teams(
  List<JsonObject> bodies, {
  String approved = 'Title\nfirst line\nsecond line',
  TrajectoryId? drawnBy,
}) => GrantToPost.of(
  shape: teamsShape,
  to: teamsEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: content(approved),
  drawn: drawn(bodies, by: drawnBy),
);

/// The WhatsApp shape, joining a post's text and footer with [join] when
/// it is given.
PostShape _whatsAppJoined(String? join) => PostShape.fromJson(
  JsonValue.parse({...whatsAppShapeJson(), 'footerJoin': ?join}),
);

/// A grant of one WhatsApp message whose body is [slot].
GrantToPost? _whatsApp(
  String slot, {
  required PostShape shape,
  String approved = 'done',
  String? footer = '1.4s',
}) => GrantToPost.of(
  shape: shape,
  to: whatsAppEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: content(approved, footer: footer),
  drawn: drawn([
    JsonObject.of({
      'messaging_product': 'whatsapp',
      'recipient_type': 'individual',
      'to': '61400000001',
      'type': 'text',
      'text': {'body': slot, 'preview_url': false},
    }),
  ]),
);

/// A Slack grant of [n] bodies, so an outcome can hold one per request.
GrantToPost _slackOf(int n) =>
    _slack([for (var i = 0; i < n; i++) '$i'], approved: '0123')!;

Outcome<WebResponse> _ok(String body) => Ran(
  SuccessfulResponse(
    ResponseStatus.parse(200)! as SuccessfulStatus, // cast-ok: 200 is a 2xx
    body: TextBody(body),
  ),
);

void main() {
  group('a text slot must equal the escape of a contiguous run', () {
    test('escaped runs of the text are granted, as many and in any order', () {
      expect(_slack(['a &amp; b &lt;c&gt;']), isNotNull);
      expect(_slack(['&lt;c&gt;', 'a &amp;', '&lt;c&gt;']), isNotNull);
    });

    test('a character the table escapes, left raw, is refused', () {
      expect(_slack(['<c>']), isNull);
      expect(_slack(['a & b']), isNull);
    });

    test('part of one character\'s escape is not a run', () {
      expect(_slack(['amp; b']), isNull);
      expect(_slack(['&lt']), isNull);
    });

    test('text the post does not hold is refused', () {
      expect(_slack(['a & b <c> and more']), isNull);
      expect(_slack(['<!channel>'], approved: 'hello'), isNull);
    });

    test('a run lies within the text or within the footer, never across', () {
      expect(_slack(['1.4s'], approved: 'done', footer: '1.4s')!, isNotNull);
      expect(_slack(['done1.4s'], approved: 'done', footer: '1.4s'), isNull);
      expect(_slack(['done\n1.4s'], approved: 'done', footer: '1.4s'), isNull);
    });

    test('a shape\'s footerJoin lets a run cross from text to footer only '
        'through its bytes', () {
      final joined = _whatsAppJoined('\n\n');
      expect(_whatsApp('done\n\n1.4s', shape: joined), isNotNull);
      expect(_whatsApp('ne\n\n1.', shape: joined), isNotNull);
      expect(_whatsApp('done', shape: joined), isNotNull);
      expect(_whatsApp('1.4s', shape: joined), isNotNull);
      expect(
        _whatsApp('done\n1.4s', shape: joined),
        isNull,
        reason: 'the join is two line feeds, not one',
      );
      expect(_whatsApp('done1.4s', shape: joined), isNull);
      expect(
        textSlotSources(
          joined,
          content('done\r\n', footer: '1.4s'),
          TextSource.post,
        ),
        ['done\n\n\n1.4s'],
      );
      expect(
        textSlotSources(
          _whatsAppJoined(null),
          content('done', footer: '1.4s'),
          TextSource.post,
        ),
        ['done', '1.4s'],
      );
      expect(textSlotSources(joined, content('done'), TextSource.post), [
        'done',
      ]);
      expect(
        _whatsApp('done\n\n1.4s', shape: _whatsAppJoined(null)),
        isNull,
        reason: 'no join: text and footer never share a slot',
      );
      expect(
        _whatsApp('done\n\n', shape: joined, footer: null),
        isNull,
        reason: 'with no footer there is nothing to join',
      );
      expect(
        _whatsApp('a\n\n1.4s', shape: joined, approved: 'a\r\n'),
        isNull,
        reason: 'the text\'s own line end is not the join',
      );
      expect(
        _whatsApp('a\n\n\n1.4s', shape: joined, approved: 'a\r\n'),
        isNotNull,
        reason: 'the text\'s \\r\\n reads as \\n, then the join',
      );
    });

    test('\\r\\n and \\r are read as \\n', () {
      expect(_slack(['a\nb\nc'], approved: 'a\r\nb\rc'), isNotNull);
      expect(_slack(['a\r\nb'], approved: 'a\r\nb'), isNull);
    });

    test('maxLength counts UTF-16 code units', () {
      final emoji = '\u{1f600}' * 2001;
      final shape = PostShape.fromJson(
        JsonValue.parse({
          ...slackShapeJson(),
          'templates': {
            'message': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'text': text('slack', maxLength: 4001),
              'unfurl_links': literal(false),
            }),
          },
        }),
      );
      GrantToPost? of(String slot) => GrantToPost.of(
        shape: shape,
        to: PostEndpoint.of(PlatformName.parse('slack')!, {
          PinName.parse('channel')!: 'C123',
          PinName.parse('thread_ts')!: '1700000000.000100',
        })!,
        asAccount: hart,
        trajectory: trajectory,
        content: content(emoji),
        drawn: drawn([slackBody(slot)]),
      );
      expect(of('\u{1f600}' * 2000), isNotNull, reason: '4000 units');
      expect(of(emoji), isNull, reason: '2001 code points are 4002 units');
    });

    test('an empty slot is allowed unless the slot says nonEmpty', () {
      expect(_slack(['']), isNull, reason: "Slack's slot is nonEmpty");
      expect(
        _teams([
          teamsBody([('', heading: false)]),
        ]),
        isNull,
        reason: "these Teams text blocks are nonEmpty too",
      );
      final shape = PostShape.fromJson(
        JsonValue.parse({
          ...slackShapeJson(),
          'templates': {
            'message': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'text': {
                'text': {
                  'escape': 'slack',
                  'maxLength': 10,
                  'nonEmpty': false,
                  'source': 'post',
                },
              },
              'unfurl_links': literal(false),
            }),
          },
        }),
      );
      expect(
        GrantToPost.of(
          shape: shape,
          to: PostEndpoint.of(PlatformName.parse('slack')!, {
            for (final (name, value) in slackEndpoint.pins) name: value,
          })!,
          asAccount: hart,
          trajectory: trajectory,
          content: content('x'),
          drawn: drawn([slackBody('')]),
        ),
        isNotNull,
      );
    });
  });

  group('a body must fit the shape', () {
    test('a pinned value other than the one on record is refused', () {
      final body = slackBody('a').toJson();
      expect(
        GrantToPost.of(
          shape: slackShape,
          to: slackEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: content('a'),
          drawn: drawn([
            JsonObject.of({...body, 'channel': 'C999'}),
          ]),
        ),
        isNull,
      );
    });

    test('a field the shape does not name, or one missing, is refused', () {
      final body = slackBody('a').toJson();
      for (final changed in [
        {...body, 'unfurl_media': true},
        {...body}..remove('unfurl_links'),
        {...body, 'unfurl_links': true},
      ]) {
        expect(
          GrantToPost.of(
            shape: slackShape,
            to: slackEndpoint,
            asAccount: hart,
            trajectory: trajectory,
            content: content('a'),
            drawn: drawn([JsonObject.of(changed)]),
          ),
          isNull,
          reason: '$changed',
        );
      }
    });

    test(
      'a list holds min to max items, each fitting one of its templates',
      () {
        expect(
          _teams([
            teamsBody([
              ('Title', heading: true),
              ('first line', heading: false),
              ('first line', heading: false),
            ], closes: true),
          ]),
          isNotNull,
        );
        expect(_teams([teamsBody([])]), isNull, reason: 'min 1');
        expect(
          _teams([
            teamsBody([for (var i = 0; i < 6; i++) ('Title', heading: false)]),
          ]),
          isNull,
          reason: 'max 5',
        );
        final mention = teamsBody([('Title', heading: false)]).toJson();
        expect(
          _teams([
            JsonObject.of({
              ...mention,
              'entities': [
                {'type': 'mention'},
              ],
            }),
          ]),
          isNull,
          reason: 'no template has entities, so no mention',
        );
      },
    );

    test('the trajectory in a body must be the posting one', () {
      expect(
        _teams([
          teamsBody(
            [('Title', heading: false)],
            closes: true,
            closing: otherTrajectory,
          ),
        ]),
        isNull,
      );
    });

    test('a deep body against templates that each allow the other is '
        'checked once per place, not once per path', () {
      final shape = PostShape.fromJson(
        JsonValue.parse({
          ...slackShapeJson(),
          'templates': {
            'message': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'l': {'template': 'a'},
            }),
            for (final name in ['a', 'b'])
              name: {
                'list': {
                  'of': ['a', 'b'],
                  'min': 0,
                  'max': 1,
                },
              },
          },
        }),
      );
      Object? nested = 1;
      for (var i = 0; i < 200; i++) {
        nested = [nested];
      }
      final watch = Stopwatch()..start();
      final granted = GrantToPost.of(
        shape: shape,
        to: PostEndpoint.of(PlatformName.parse('slack')!, {
          for (final (name, value) in slackEndpoint.pins) name: value,
        })!,
        asAccount: hart,
        trajectory: trajectory,
        content: content('x'),
        drawn: drawn([
          JsonObject.of({
            'channel': 'C123',
            'thread_ts': '1700000000.000100',
            'l': nested,
          }),
        ]),
      );
      expect(granted, isNull, reason: 'the 1 at the bottom fits no list');
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
    });

    test('nested text, a JSON boolean literal and a pinned path segment', () {
      final granted = GrantToPost.of(
        shape: whatsAppShape,
        to: whatsAppEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: content('hi <there>'),
        drawn: drawn([
          JsonObject.of({
            'messaging_product': 'whatsapp',
            'recipient_type': 'individual',
            'to': '61400000001',
            'type': 'text',
            'text': {'body': 'hi <there>', 'preview_url': false},
          }),
        ]),
      )!;
      expect(
        granted.web.requests.single.proposed.path.value,
        '/v27.0/106540352242922/messages',
      );
    });
  });

  group('a drawing as a whole', () {
    test('drawn for another trajectory is refused', () {
      expect(
        _teams([
          teamsBody([('Title', heading: false)]),
        ], drawnBy: otherTrajectory),
        isNull,
      );
    });

    test('more bodies than the shape allows is refused', () {
      expect(_slack(['a', 'a', 'a']), isNotNull);
      expect(_slack(['a', 'a', 'a', 'a']), isNull);
    });

    test('an endpoint of another platform is refused, even with the '
        'same pin names', () {
      expect(_slack(['a'], to: whatsAppEndpoint), isNull);
      expect(
        _slack(
          ['a'],
          to: PostEndpoint.of(
            PlatformName.parse('teams')!,
            slackEndpoint.pinMap,
          ),
        ),
        isNull,
      );
    });

    test('any of a platform\'s shapes may be granted to its endpoint, '
        'each by its own rules', () {
      final previews = PostShape.fromJson(
        JsonValue.parse({
          ...slackShapeJson(),
          'templates': {
            'message': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'text': text('slack'),
              'unfurl_links': literal(true),
            }),
          },
        }),
      );
      expect(previews.id, isNot(slackShape.id));
      GrantToPost? under(PostShape shape, bool unfurl) => GrantToPost.of(
        shape: shape,
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: content('a'),
        drawn: drawn([
          JsonObject.of({...slackBody('a').toJson(), 'unfurl_links': unfurl}),
        ]),
      );
      expect(under(previews, true), isNotNull);
      expect(under(slackShape, false), isNotNull);
      expect(under(slackShape, true), isNull, reason: 'that agency said no');
    });
  });

  group('the requests granted', () {
    test('POST the canonical bytes of each checked body, to the address '
        'the endpoint fills in, as the account, following no redirect', () {
      final granted = _teams([
        teamsBody([('Title', heading: true)], closes: true),
      ])!;
      final request = granted.web.requests.single.proposed;
      expect('${request.origin}', 'https://smba.trafficmanager.net');
      expect(
        request.path.value,
        '/au/v3/conversations/19%3Aabc%40thread.v2/activities',
      );
      expect(request.account, hart);
      expect(granted.web.requests.single.redirects, isA<FollowsNoRedirect>());
      final body = request.body! as TextRequestBody;
      expect(body.contentType, postContentType);
      expect(
        body.text,
        jsonEncode(teamsBody([('Title', heading: true)], closes: true)),
      );
      expect(
        jsonDecode(body.text),
        containsPair('type', 'message'),
        reason: 'sent as the JSON the drawing held',
      );
    });
  });

  group('the logbook form', () {
    test('reads back as the grant it was, sending the same requests', () {
      for (final granted in [
        _slack(['a &amp; b']),
        _teams([
          teamsBody([('Title', heading: true)], closes: true),
        ]),
      ]) {
        final json = granted!.toJson();
        final back = GrantToPost.fromJson(
          readUnder(ConsumerField.granted, json),
        );
        expect(back.toJson(), json);
        expect(
          [
            for (final r in back.web.requests)
              (r.proposed.body! as TextRequestBody).text,
          ],
          [
            for (final r in granted.web.requests)
              (r.proposed.body! as TextRequestBody).text,
          ],
        );
        expect(
          json.keys,
          unorderedEquals(['shape', 'to', 'asAccount', 'content', 'drawn']),
        );
      }
    });

    test('a grant whose drawing no longer fits is refused as a whole', () {
      final json = _slack(['a &amp; b'])!.toJson().toJson();
      final tampered = {
        ...json,
        'drawn': drawn([slackBody('<!channel>')]).toJson(),
      };
      expect(
        () => GrantToPost.fromJson(readUnder(ConsumerField.granted, tampered)),
        refusedAs(
          '`granted` is not a drawn post that fits its shape and content',
        ),
      );
    });
  });

  group("a post's reading rule", () {
    test('a refusal the rule lists posted nothing', () {
      expect(
        _slackOf(1).web
            .outcomeOf([_ok('{"ok":false,"error":"channel_not_found"}')]),
        isA<NothingRan>(),
      );
    });

    test('a posted message is answered at the granted endpoint', () {
      expect(
        _slackOf(1).web
            .outcomeOf([_ok('{"ok":true,"ts":"1712345678.000100"}')]),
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
        _slackOf(2).web.outcomeOf([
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
        _slackOf(2).web.outcomeOf([_ok('{"ok":true,"ts":"1.1"}')]),
        isA<StoppedPartway<List<PostedMessage>>>().having(
          (s) => s.why,
          'why',
          'request 2 of 2 has no outcome',
        ),
      );
      expect(_slackOf(2).web.outcomeOf([]), isA<NothingRan>());
    });

    test('more outcomes than requests is a fault in the driver', () {
      final posted = _ok('{"ok":true,"ts":"1.1"}');
      expect(
        () => _slackOf(1).web.outcomeOf([posted, posted]),
        throwsArgumentError,
      );
    });
  });
}
