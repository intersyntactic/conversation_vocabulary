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

void _sendToAddressTests() {
  final one = ReplyText.parse('first')!;
  final two = ReplyText.parse('second')!;
  final send = SendToAddress.answering(_endpoint, [one, two])!;

  test('a send is to the address of the endpoint it answers', () {
    expect(send.address, _endpoint.address);
    expect(send.pieces, [one, two]);
  });

  test('a send of no pieces can not be made', () {
    expect(SendToAddress.answering(_endpoint, const []), isNull);
  });

  test('a send keeps its pieces, whatever happens to the list given', () {
    final given = [one];
    final kept = SendToAddress.answering(_endpoint, given)!;
    given.add(two);
    expect(kept.pieces, [one]);
    expect(() => kept.pieces.add(two), throwsUnsupportedError);
  });

  test('a send is written as its address and pieces in order, and reads '
      'back as itself', () {
    final text = jsonEncode(encodeSendToAddress(send));
    expect(
      text,
      '{"address":"whatsapp-linked:61400000000@s.whatsapp.net",'
      '"pieces":["first","second"]}',
    );
    expect(decodeSendToAddress(jsonDecode(text), 'send'), send);
    expect(
      decodeSendToAddress(jsonDecode(text), 'send'),
      isNot(SendToAddress.answering(_endpoint, [two, one])),
    );
  });

  test('a send with anything else is refused, naming the field', () {
    final json = encodeSendToAddress(send);
    for (final bad in <Object?>[
      null,
      json.without({'address'}),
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
