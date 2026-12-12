// Where replies go is read back exactly as written, and strictly: the
// airlock grants a trajectory's replies to it, so nothing about it may be
// guessed. Forms only earlier versions wrote are refused, including a
// pinned form with no `textField` or a null one.
import 'dart:convert';

import 'package:checked_json/checked_json.dart' show JsonValue;

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, Origin, PathPrefix, WebPath;
import 'package:test/test.dart';

import 'read_under.dart';

ReplyEndpoint _decode(Object? json) =>
    decodeReplyEndpoint(readUnder('replyEndpoint', json));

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
      expect(decodeReplyEndpoint(JsonValue.decode(text)), endpoint);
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
        () => _decode(json),
        refusedUnder('replyEndpoint'),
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
        () => _decode(json),
        refusedUnder('replyEndpoint'),
        reason: '$json',
      );
    }
  });

  test('a refusal names the whole path to the fault, and what it wanted', () {
    final pinned = encodeReplyEndpoint(_thread);
    const underWebAddress = {
      'case': 'under-web-address',
      'addressPrefix': {'origin': 'https://x.example', 'pathPrefix': '/'},
    };
    for (final (json, message) in <(Object?, String)>[
      ('https://slack.com', '`replyEndpoint` is not an object'),
      (
        pinned.withFields({'case': 'in-whatsapp-chat'}),
        '`replyEndpoint.case` is not a reply endpoint case',
      ),
      (pinned.without({'origin'}), '`replyEndpoint.origin` is not present'),
      (
        pinned.withFields({'origin': 'not a url'}),
        '`replyEndpoint.origin` is not an origin',
      ),
      (
        pinned.withFields({'path': '/api/chat.postMessage?channel=C9'}),
        '`replyEndpoint.path` is not a path with no query, other than the '
            'bare origin',
      ),
      (
        pinned.withFields({'path': 'api/chat.postMessage'}),
        '`replyEndpoint.path` is not a web path',
      ),
      (
        pinned.withFields({'extra': 1}),
        '`replyEndpoint` is not limited to the fields its decoder reads '
            '(1 more)',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 7},
            'textField': 'text',
          },
        }),
        '`replyEndpoint.pinned.mustEqual{0}` is not a string',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 'C1', 'a.b': 'x'},
            'textField': 'text',
          },
        }),
        '`replyEndpoint.pinned.mustEqual{1}` is not a body field name',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 'C1'},
            'textField': 'channel',
          },
        }),
        '`replyEndpoint.pinned` is not pinned body fields: one or more to '
            'equal, and a text field not among them',
      ),
      (
        {'case': 'under-web-address'},
        '`replyEndpoint.addressPrefix` is not present',
      ),
      (
        {...underWebAddress, 'addressPrefix': 'https://x.example/'},
        '`replyEndpoint.addressPrefix` is not an object',
      ),
      (
        {
          ...underWebAddress,
          'addressPrefix': {'origin': 'https://x.example'},
        },
        '`replyEndpoint.addressPrefix.pathPrefix` is not present',
      ),
      (
        {
          ...underWebAddress,
          'addressPrefix': {'origin': 'not a url', 'pathPrefix': '/'},
        },
        '`replyEndpoint.addressPrefix.origin` is not an origin',
      ),
      (
        {
          ...underWebAddress,
          'addressPrefix': {
            'origin': 'https://x.example',
            'pathPrefix': '/',
            'extra': 1,
          },
        },
        '`replyEndpoint.addressPrefix` is not limited to the fields its '
            'decoder reads (1 more)',
      ),
      (
        {'case': 'through-driver-to-address', 'address': 'test:chat'},
        '`replyEndpoint.address` is not an address in an external system',
      ),
    ]) {
      expect(() => _decode(json), refusedAs(message), reason: '$json');
    }
  });
}
