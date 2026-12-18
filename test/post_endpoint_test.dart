// An endpoint is a shape's id and the conversation's pins, made only when
// the pins are exactly the ones the shape needs.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

PostEndpoint? _teams(String serviceUrl, {String conversation = '19:abc'}) =>
    PostEndpoint.of(teamsShape, {
      PinName.parse('serviceUrl')!: serviceUrl,
      PinName.parse('conversation')!: conversation,
    });

void main() {
  group('the pins must be exactly the shape\'s', () {
    test('a missing or extra pin is refused', () {
      expect(
        PostEndpoint.of(slackShape, {PinName.parse('channel')!: 'C1'}),
        isNull,
      );
      expect(
        PostEndpoint.of(slackShape, {
          for (final (name, value) in slackEndpoint.pins) name: value,
          PinName.parse('extra')!: 'x',
        }),
        isNull,
      );
    });

    test('a pinned base must lie within the shape\'s prefixes, compared as '
        'parsed addresses', () {
      expect(_teams('https://smba.trafficmanager.net/au/'), isNotNull);
      expect(_teams('https://smba.trafficmanager.net/'), isNotNull);
      for (final outside in [
        'https://smba.trafficmanager.net.evil.example/au/',
        'https://evil.example/smba.trafficmanager.net/',
        'http://smba.trafficmanager.net/au/',
        'https://smba.trafficmanager.net:8443/au/',
        'https://smba.trafficmanager.net/au',
        'not an address',
      ]) {
        expect(_teams(outside), isNull, reason: outside);
      }
    });

    test('a pinned value JSON can not carry is refused', () {
      expect(
        PostEndpoint.of(slackShape, {
          PinName.parse('channel')!: 'C1\uD800',
          PinName.parse('thread_ts')!: '1',
        }),
        isNull,
      );
    });

    test('a pinned segment that would leave its place is refused', () {
      expect(
        _teams('https://smba.trafficmanager.net/au/', conversation: '..'),
        isNull,
      );
      expect(
        _teams('https://smba.trafficmanager.net/au/', conversation: ''),
        isNull,
      );
      expect(
        _teams('https://smba.trafficmanager.net/au/', conversation: 'a/../b'),
        isNull,
        reason: 'a%2F..%2Fb still holds `..`, which a web path refuses',
      );
      expect(
        _teams('https://smba.trafficmanager.net/au/', conversation: 'a/b?c#d'),
        isNotNull,
        reason: 'percent-encoded into one segment',
      );
    });
  });

  test('reads back as it was written', () {
    for (final endpoint in [slackEndpoint, whatsAppEndpoint, teamsEndpoint]) {
      final json = encodePostEndpoint(endpoint);
      expect(
        decodePostEndpoint(readUnder(ConsumerField.postEndpoint, json)),
        endpoint,
      );
    }
  });

  test('a pin name outside the alphabet is refused by position', () {
    expect(
      () => decodePostEndpoint(
        readUnder(ConsumerField.postEndpoint, {
          'shape': slackShape.id.hex,
          'pinned': {'a.b': 'x'},
        }),
      ),
      refusedAs('`postEndpoint.pinned{0}` is not a pin name'),
    );
  });

  test('prints the shape and pin names, never a value', () {
    expect(
      '$slackEndpoint',
      'PostEndpoint(${slackShape.id.hex}, channel, thread_ts)',
    );
  });
}
