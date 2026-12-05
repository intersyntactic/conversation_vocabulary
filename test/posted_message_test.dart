// What a reply posted is read back exactly as written, and strictly: the
// logbook records it as what was posted, so nothing about it may be
// guessed. Forms only versions before 0.5.0 wrote are refused.
import 'dart:convert';

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, Origin, PathPrefix, WebPath;
import 'package:test/test.dart';

final _teamsEndpoint = RepliesUnderWebAddress(
  AddressPrefix.of(
    Origin.parse('https://smba.trafficmanager.net')!,
    PathPrefix.parse('/amer/v3/conversations/19:x/activities/')!,
  ),
);

final _slackEndpoint = RepliesWithPinnedBodyFields.at(
  origin: Origin.parse('https://slack.com')!,
  path: WebPath.parse('/api/chat.postMessage')!,
  pinned: PinnedBodyFields.pinning({
    BodyFieldName.parse('channel')!: 'C0123ABC',
  }, textField: BodyFieldName.parse('text')!)!,
)!;

final _teams = PostedUnderWebAddress.answering(
  _teamsEndpoint,
  ServerAssignedMessageId.parse('1:1aBcD2eFgH')!,
);

final _slack = PostedWithPinnedBodyFields.answering(
  _slackEndpoint,
  ServerAssignedMessageId.parse('1700000000.000200')!,
);

void main() {
  test(
    'a posted message is in the conversation of the endpoint it answers',
    () {
      expect(_teams.prefix, _teamsEndpoint.prefix);
      expect(_slack.endpoint, _slackEndpoint);
    },
  );

  test('each case reads back from its JSON text as itself', () {
    for (final message in <PostedMessage>[_teams, _slack]) {
      final text = jsonEncode(encodePostedMessage(message));
      expect(decodePostedMessage(jsonDecode(text), 'posted'), message);
    }
  });

  test('each case is written as its fields, named as its endpoint is', () {
    expect(
      jsonEncode(encodePostedMessage(_slack)),
      '{"case":"with-pinned-body-fields","origin":"https://slack.com",'
      '"path":"/api/chat.postMessage",'
      '"pinned":{"mustEqual":{"channel":"C0123ABC"},"textField":"text"},'
      '"id":"1700000000.000200"}',
    );
    expect(
      jsonEncode(encodePostedMessage(_teams)),
      '{"case":"under-web-address","addressPrefix":'
      '{"origin":"https://smba.trafficmanager.net",'
      '"pathPrefix":"/amer/v3/conversations/19:x/activities/"},'
      '"id":"1:1aBcD2eFgH"}',
    );
  });

  test('two numbers posting to one chat are told apart by their path', () {
    final other = PostedWithPinnedBodyFields.answering(
      RepliesWithPinnedBodyFields.at(
        origin: _slackEndpoint.origin,
        path: WebPath.parse('/api/other.postMessage')!,
        pinned: _slackEndpoint.pinned,
      )!,
      _slack.id,
    );
    expect(other, isNot(_slack));
    expect(
      jsonEncode(encodePostedMessage(other)),
      isNot(jsonEncode(encodePostedMessage(_slack))),
    );
  });

  test('anything else is refused, naming the field', () {
    final slack = encodePostedMessage(_slack);
    final teams = encodePostedMessage(_teams);
    for (final json in <Object?>[
      null,
      'C0123ABC',
      [slack],
      slack.withFields({'case': 'somewhere-else'}),
      slack.withFields({'case': null}),
      slack.without({'case'}),
      slack.without({'pinned'}),
      slack.without({'id'}),
      slack.withFields({'id': ''}),
      slack.withFields({'id': 'has space'}),
      slack.withFields({'pinned': <String, Object?>{}}),
      slack.without({'origin'}),
      slack.without({'path'}),
      slack.withFields({'path': '/api/chat.postMessage?channel=C9'}),
      slack.withFields({'extra': 1}),
      {
        'case': 'in-slack-conversation',
        'channel': 'C0123ABC',
        'timestamp': '1700000000.000200',
      },
      {
        'case': 'with-pinned-body-fields',
        'pinned': {
          'mustEqual': {'channel': 'C0123ABC'},
        },
        'id': '1700000000.000200',
      },
      teams.without({'id'}),
      teams.without({'addressPrefix'}),
      teams.withFields({'id': ''}),
      teams.withFields({'id': 42}),
      teams.withFields({'addressPrefix': 'https://x.example/'}),
      teams.withFields({'pinned': 'C0123ABC'}),
      slack.withFields({'case': 'under-web-address'}),
    ]) {
      expect(
        () => decodePostedMessage(json, 'posted'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('posted'),
          ),
        ),
        reason: '$json',
      );
    }
  });

  test('a server-assigned id is 1 to 256 printable ASCII, no space', () {
    for (final s in [
      '1',
      '1:1aBcD2eFgH',
      'f:abc-123_x/y=',
      'wamid.HBgLMTY1MDUwNzY1MjAVAgARGBI5QTNDQTVCM0Q0Q0Q2RTY3RTcA',
      '1700000000.000200',
      '~' * 256,
    ]) {
      expect(ServerAssignedMessageId.parse(s)?.value, s, reason: s);
    }
    for (final s in [
      '',
      ' ',
      'a b',
      'ab\n',
      '\tab',
      'a\u{a0}b',
      'a\x1b[31mb',
      'a\x00b',
      'a\x7fb',
      'a\u{202e}b',
      'é',
      '~' * 257,
    ]) {
      expect(ServerAssignedMessageId.parse(s), isNull, reason: s);
    }
  });
}
