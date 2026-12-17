// Where posts go is read back exactly as written, and strictly: the
// airlock grants a trajectory's posts to it, so nothing about it may be
// guessed. Forms only earlier versions wrote are refused, including a
// pinned form with no `textField` or a null one.
import 'dart:convert';

import 'package:checked_json/checked_json.dart' show JsonValue;

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, Origin, PathPrefix, WebPath;
import 'package:test/test.dart';

import 'read_under.dart';

PostEndpoint _decode(Object? json) =>
    decodePostEndpoint(readUnder(ConsumerField.postEndpoint, json));

final _slack = Origin.parse('https://slack.com')!;

final _teams = PostsUnderWebAddress(
  AddressPrefix.of(
    Origin.parse('https://smba.trafficmanager.net')!,
    PathPrefix.parse('/amer/v3/conversations/19:x/activities/')!,
  ),
);

BodyFieldName _name(String s) => BodyFieldName.parse(s)!;

PostsWithPinnedBodyFields _at(PinnedBodyFields pinned) =>
    PostsWithPinnedBodyFields.at(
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

final _driver = PostsThroughDriverToAddress(
  AddressInExternalSystem.parse('whatsapp:61400000000@s.whatsapp.net')!,
);

void main() {
  test('a pinned value JSON cannot carry pins nothing', () {
    for (final bad in ['C\u{d800}', '\u{ffff}']) {
      expect(
        PinnedBodyFields.pinning({
          _name('channel'): bad,
        }, textField: _name('text')),
        isNull,
        reason: bad.codeUnits.toString(),
      );
    }
  });

  test('each case reads back from its JSON text as itself', () {
    for (final endpoint in <PostEndpoint>[_teams, _thread, _driver]) {
      final text = jsonEncode(encodePostEndpoint(endpoint));
      expect(decodePostEndpoint(JsonValue.decode(text)), endpoint);
    }
  });

  test('each case is written as its fields', () {
    expect(
      jsonEncode(encodePostEndpoint(_thread)),
      '{"case":"with-pinned-body-fields","origin":"https://slack.com",'
      '"path":"/api/chat.postMessage",'
      '"pinned":{"mustEqual":{"channel":"C0123ABC",'
      '"thread_ts":"1700000000.000100"},"textField":"text"}}',
    );
    expect(
      jsonEncode(encodePostEndpoint(_teams)),
      '{"addressPrefix":{"origin":"https://smba.trafficmanager.net",'
      '"pathPrefix":"/amer/v3/conversations/19:x/activities/"},'
      '"case":"under-web-address"}',
    );
  });

  test('a form only versions before 0.5.0 wrote is refused', () {
    final pinned = encodePostEndpoint(_thread);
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
        refusedUnder('postEndpoint'),
        reason: '$json',
      );
    }
  });

  test('anything else is refused, naming the field', () {
    final pinned = encodePostEndpoint(_thread);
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
        refusedUnder('postEndpoint'),
        reason: '$json',
      );
    }
  });

  test('a refusal names the whole path to the fault, and what it wanted', () {
    final pinned = encodePostEndpoint(_thread);
    const underWebAddress = {
      'case': 'under-web-address',
      'addressPrefix': {'origin': 'https://x.example', 'pathPrefix': '/'},
    };
    for (final (json, message) in <(Object?, String)>[
      ('https://slack.com', '`postEndpoint` is not an object'),
      (
        pinned.withFields({'case': 'in-whatsapp-chat'}),
        '`postEndpoint.case` is not a post endpoint case',
      ),
      (pinned.without({'origin'}), '`postEndpoint.origin` is not present'),
      (
        pinned.withFields({'origin': 'not a url'}),
        '`postEndpoint.origin` is not an origin',
      ),
      (
        pinned.withFields({'path': '/api/chat.postMessage?channel=C9'}),
        '`postEndpoint.path` is not a path with no query, other than the '
            'bare origin',
      ),
      (
        pinned.withFields({'path': 'api/chat.postMessage'}),
        '`postEndpoint.path` is not a web path',
      ),
      (
        pinned.withFields({'extra': 1}),
        '`postEndpoint` is not limited to the fields its decoder reads '
            '(1 more)',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 7},
            'textField': 'text',
          },
        }),
        '`postEndpoint.pinned.mustEqual{0}` is not a string',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 'C1', 'a.b': 'x'},
            'textField': 'text',
          },
        }),
        '`postEndpoint.pinned.mustEqual{0}` is not a body field name',
      ),
      (
        pinned.withFields({
          'pinned': {
            'mustEqual': {'channel': 'C1'},
            'textField': 'channel',
          },
        }),
        '`postEndpoint.pinned` is not pinned body fields: one or more to '
            'equal, and a text field not among them',
      ),
      (
        {'case': 'under-web-address'},
        '`postEndpoint.addressPrefix` is not present',
      ),
      (
        {...underWebAddress, 'addressPrefix': 'https://x.example/'},
        '`postEndpoint.addressPrefix` is not an object',
      ),
      (
        {
          ...underWebAddress,
          'addressPrefix': {'origin': 'https://x.example'},
        },
        '`postEndpoint.addressPrefix.pathPrefix` is not present',
      ),
      (
        {
          ...underWebAddress,
          'addressPrefix': {'origin': 'not a url', 'pathPrefix': '/'},
        },
        '`postEndpoint.addressPrefix.origin` is not an origin',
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
        '`postEndpoint.addressPrefix` is not limited to the fields its '
            'decoder reads (1 more)',
      ),
      (
        {'case': 'through-driver-to-address', 'address': 'test:chat'},
        '`postEndpoint.address` is not an address in an external system',
      ),
    ]) {
      expect(() => _decode(json), refusedAs(message), reason: '$json');
    }
  });
}
