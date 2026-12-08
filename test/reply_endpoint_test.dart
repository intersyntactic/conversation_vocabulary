// Where replies go is read back exactly as written, and strictly: the
// airlock grants a trajectory's replies to it, so nothing about it may be
// guessed. Forms only earlier versions wrote are refused, including a
// pinned form with no `textField` or a null one.
import 'dart:convert';

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, Origin, PathPrefix, WebPath;
import 'package:test/test.dart';

final _slack = Origin.parse('https://slack.com')!;

final _teams = RepliesUnderWebAddress(
  AddressPrefix.of(
    Origin.parse('https://smba.trafficmanager.net')!,
    PathPrefix.parse('/amer/v3/conversations/19:x/activities/')!,
  ),
);

BodyFieldName _name(String s) => BodyFieldName.parse(s)!;

RepliesWithPinnedBodyFields _at(PinnedBodyFields pinned) =>
    RepliesWithPinnedBodyFields.at(
      origin: _slack,
      path: WebPath.parse('/api/chat.postMessage')!,
      pinned: pinned,
    )!;

final _thread = _at(
  PinnedBodyFields.pinning({
    _name('channel'): 'C0123ABC',
    _name('thread_ts'): '1700000000.000100',
  }, textField: _name('text'))!,
);

final _driver = RepliesThroughDriverToAddress(
  AddressInExternalSystem.parse('whatsapp:61400000000@s.whatsapp.net')!,
);

void main() {
  test('each case reads back from its JSON text as itself', () {
    for (final endpoint in <ReplyEndpoint>[_teams, _thread, _driver]) {
      final text = jsonEncode(encodeReplyEndpoint(endpoint));
      expect(decodeReplyEndpoint(jsonDecode(text), 'replyEndpoint'), endpoint);
    }
  });

  test('each case is written as its fields', () {
    expect(
      jsonEncode(encodeReplyEndpoint(_thread)),
      '{"case":"with-pinned-body-fields","origin":"https://slack.com",'
      '"path":"/api/chat.postMessage",'
      '"pinned":{"mustEqual":{"channel":"C0123ABC",'
      '"thread_ts":"1700000000.000100"},"textField":"text"}}',
    );
    expect(
      jsonEncode(encodeReplyEndpoint(_teams)),
      '{"case":"under-web-address","addressPrefix":'
      '{"origin":"https://smba.trafficmanager.net",'
      '"pathPrefix":"/amer/v3/conversations/19:x/activities/"}}',
    );
  });

  test('a form only versions before 0.5.0 wrote is refused', () {
    final pinned = encodeReplyEndpoint(_thread);
    for (final json in <Object?>[
      {
        'case': 'in-slack-conversation',
        'origin': 'https://slack.com',
        'channel': 'C0123ABC',
      },
      for (final old in <Object?>[
        {
          'mustEqual': {'channel': 'C1'},
        },
        {
          'mustEqual': {'channel': 'C1'},
          'onlyOtherFields': ['text'],
        },
        {
          'mustEqual': {'channel': 'C1'},
          'mustBeAbsent': ['thread_ts'],
        },
        {
          'mustEqual': {'channel': 'C1'},
          'onlyOtherFields': <Object?>[],
        },
      ])
        pinned.withFields({'pinned': old}),
    ]) {
      expect(
        () => decodeReplyEndpoint(json, 'replyEndpoint'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('replyEndpoint'),
          ),
        ),
        reason: '$json',
      );
    }
  });

  test('anything else is refused, naming the field', () {
    final pinned = encodeReplyEndpoint(_thread);
    for (final json in <Object?>[
      'https://slack.com',
      pinned.withFields({'case': 'in-whatsapp-chat'}),
      pinned.without({'case'}),
      pinned.without({'origin'}),
      pinned.without({'path'}),
      pinned.without({'pinned'}),
      pinned.withFields({'path': '/api/chat.postMessage?channel=C9'}),
      pinned.withFields({'path': ''}),
      pinned.withFields({'path': 'api/chat.postMessage'}),
      pinned.withFields({'pinned': <String, Object?>{}}),
      for (final bad in <Object?>[
        {'mustEqual': <String, Object?>{}},
        {'mustEqual': <String, Object?>{}, 'textField': 'text'},
        {
          'mustEqual': {'channel': 'C1'},
        },
        {
          'mustEqual': {'channel': 'C1'},
          'textField': null,
        },
        {
          'mustEqual': {'channel': 7},
        },
        {
          'mustEqual': {'': 'x'},
        },
        {
          'mustEqual': {'a.b': 'x'},
        },
        {'channel': 'C0123ABC'},
        {
          'mustEqual': {'channel': 'C1'},
          'textField': 'channel',
        },
        {
          'mustEqual': {'channel': 'C1'},
          'textField': '',
        },
        {
          'mustEqual': {'channel': 'C1'},
          'textField': 'te xt',
        },
        {
          'mustEqual': {'channel': 'C1'},
          'textField': ['text'],
        },
        {
          'mustEqual': {'channel': 'C1'},
          'extra': 1,
        },
      ])
        pinned.withFields({'pinned': bad}),
      pinned.withFields({'pinned': 'C0123ABC'}),
      pinned.withFields({'extra': 1}),
      {'case': 'under-web-address'},
      {
        'case': 'under-web-address',
        'addressPrefix': {'origin': 'https://x.example', 'pathPrefix': '/'},
        'channel': 'C0123ABC',
      },
    ]) {
      expect(
        () => decodeReplyEndpoint(json, 'replyEndpoint'),
        throwsA(
          isA<FormatException>().having(
            (e) => e.message,
            'message',
            startsWith('replyEndpoint'),
          ),
        ),
        reason: '$json',
      );
    }
  });

  test('an origin or address prefix is refused as one, naming its field', () {
    final pinned = encodeReplyEndpoint(_thread);
    const underWebAddress = {
      'case': 'under-web-address',
      'addressPrefix': {'origin': 'https://x.example', 'pathPrefix': '/'},
    };
    for (final (json, message) in <(Object?, String)>[
      (pinned.without({'origin'}), 'replyEndpoint.origin: not an origin'),
      (
        pinned.withFields({'origin': 'not a url'}),
        'replyEndpoint.origin: not an origin',
      ),
      (
        {'case': 'under-web-address'},
        'replyEndpoint.addressPrefix: not an address prefix',
      ),
      for (final bad in <Object?>[
        'https://x.example/',
        {'origin': 'https://x.example'},
        {'origin': 'not a url', 'pathPrefix': '/'},
        {'origin': 'https://x.example', 'pathPrefix': '/', 'extra': 1},
      ])
        (
          {...underWebAddress, 'addressPrefix': bad},
          'replyEndpoint.addressPrefix: not an address prefix',
        ),
    ]) {
      expect(
        () => decodeReplyEndpoint(json, 'replyEndpoint'),
        throwsA(
          isA<FormatException>().having((e) => e.message, 'message', message),
        ),
        reason: '$json',
      );
    }
  });
}
