// A reply a driver sends to an address is read back exactly as written, and
// strictly: the airlock grants a trajectory's replies to that address, so
// nothing about it may be guessed.
import 'dart:convert';

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

final _chat = AddressInExternalSystem.parse(
  'whatsapp-linked:61400000000@s.whatsapp.net',
)!;

final _endpoint = RepliesThroughDriverToAddress(_chat);

final _posted = PostedThroughDriverToAddress.answering(
  _endpoint,
  SourceMessageId.parse('3EB0C767D26A1D8E4F21')!,
);

Matcher _refusedNaming(String field) => throwsA(
  isA<FormatException>().having((e) => e.message, 'message', startsWith(field)),
);

void main() {
  group('SendToAddress', _sendToAddressTests);

  test('the endpoint is written as its address and reads back as itself', () {
    final text = jsonEncode(encodeReplyEndpoint(_endpoint));
    expect(
      text,
      '{"case":"through-driver-to-address",'
      '"address":"whatsapp-linked:61400000000@s.whatsapp.net"}',
    );
    expect(decodeReplyEndpoint(jsonDecode(text), 'replyEndpoint'), _endpoint);
  });

  test('a posted message is at the address of the endpoint it answers', () {
    expect(_posted.address, _endpoint.address);
  });

  test('a posted message is written with its id and reads back as itself', () {
    final text = jsonEncode(encodePostedMessage(_posted));
    expect(
      text,
      '{"case":"through-driver-to-address",'
      '"address":"whatsapp-linked:61400000000@s.whatsapp.net",'
      '"id":"3EB0C767D26A1D8E4F21"}',
    );
    expect(decodePostedMessage(jsonDecode(text), 'posted'), _posted);
  });

  test('an endpoint with anything else is refused, naming the field', () {
    final json = encodeReplyEndpoint(_endpoint);
    for (final bad in <Object?>[
      json.without({'address'}),
      json.withFields({'address': ''}),
      json.withFields({'address': 'no-colon'}),
      json.withFields({'address': 'whatsapp-linked:has space'}),
      json.withFields({'address': 7}),
      json.withFields({'origin': 'https://web.whatsapp.com'}),
      json.withFields({'case': 'through-driver'}),
    ]) {
      expect(
        () => decodeReplyEndpoint(bad, 'replyEndpoint'),
        _refusedNaming('replyEndpoint'),
        reason: '$bad',
      );
    }
  });

  test('a posted message with anything else is refused, naming the field', () {
    final json = encodePostedMessage(_posted);
    for (final bad in <Object?>[
      json.without({'id'}),
      json.without({'address'}),
      json.withFields({'id': ''}),
      json.withFields({'id': 'has space'}),
      json.withFields({'address': 'no-colon'}),
      json.withFields({'pinned': 'x'}),
    ]) {
      expect(
        () => decodePostedMessage(bad, 'posted'),
        _refusedNaming('posted'),
        reason: '$bad',
      );
    }
  });
}

// A grant entry's id, as the enforcer would set the key from it.
const _keyHex =
    '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

final _key = GrantedReplyKey.parse(_keyHex)!;

final _otherKey = GrantedReplyKey.parse(
  '60303ae22b998861bce3b28f33eec1be758a213c86c93c076dbe9f558c11c752',
)!;

void _sendToAddressTests() {
  final one = ReplyText.parse('first')!;
  final two = ReplyText.parse('second')!;
  final send = SendToAddress.answering(_endpoint, _key, [one, two])!;

  test('a send is to the address of the endpoint it answers', () {
    expect(send.address, _endpoint.address);
    expect(send.pieces, [one, two]);
  });

  test('a send of no pieces can not be made', () {
    expect(SendToAddress.answering(_endpoint, _key, const []), isNull);
  });

  test('a send keeps its pieces, whatever happens to the list given', () {
    final given = [one];
    final kept = SendToAddress.answering(_endpoint, _key, given)!;
    given.add(two);
    expect(kept.pieces, [one]);
    expect(() => kept.pieces.add(two), throwsUnsupportedError);
  });

  test('a send carries the key of the granted reply it is', () {
    expect(send.key, _key);
    expect(
      send,
      isNot(SendToAddress.answering(_endpoint, _otherKey, [one, two])),
    );
  });

  test('a send is written as its address, key and pieces in order, and '
      'reads back as itself', () {
    final text = jsonEncode(encodeSendToAddress(send));
    expect(
      text,
      '{"address":"whatsapp-linked:61400000000@s.whatsapp.net",'
      '"key":"$_keyHex","pieces":["first","second"]}',
    );
    expect(decodeSendToAddress(jsonDecode(text), 'send'), send);
    expect(
      decodeSendToAddress(jsonDecode(text), 'send'),
      isNot(SendToAddress.answering(_endpoint, _key, [two, one])),
    );
  });

  test('a key is exactly 64 lower-case hex digits', () {
    expect(GrantedReplyKey.parse(_keyHex)?.value, _keyHex);
    for (final bad in [
      '',
      'k',
      _keyHex.toUpperCase(),
      _keyHex.substring(1),
      '${_keyHex}0',
      ' $_keyHex',
      '$_keyHex\n',
      'g${_keyHex.substring(1)}',
      'sha256:$_keyHex',
    ]) {
      expect(GrantedReplyKey.parse(bad), isNull, reason: jsonEncode(bad));
    }
  });

  test('a send with anything else is refused, naming the field', () {
    final json = encodeSendToAddress(send);
    for (final bad in <Object?>[
      null,
      json.without({'address'}),
      json.without({'key'}),
      json.withFields({'key': ''}),
      json.withFields({'key': 'has space'}),
      json.withFields({'key': _keyHex.toUpperCase()}),
      json.withFields({'key': 7}),
      json.without({'pieces'}),
      json.withFields({'pieces': <Object?>[]}),
      json.withFields({'pieces': 'first'}),
      json.withFields({
        'pieces': ['first', '  '],
      }),
      json.withFields({
        'pieces': ['first', 7],
      }),
      json.withFields({'address': 'no-colon'}),
      json.withFields({'case': 'through-driver-to-address'}),
    ]) {
      expect(
        () => decodeSendToAddress(bad, 'send'),
        _refusedNaming('send'),
        reason: '$bad',
      );
    }
  });
}
