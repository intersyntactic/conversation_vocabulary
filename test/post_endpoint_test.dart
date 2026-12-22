// An endpoint says where posts go, a platform and the conversation's pins;
// a shape admits it only when the pins are exactly the ones it needs.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

bool _teamsAdmits(String serviceUrl, {String conversation = '19:abc'}) =>
    teamsShape.admitsPins({
      PinName.parse('serviceUrl')!: serviceUrl,
      PinName.parse('conversation')!: conversation,
    });

void main() {
  group('an endpoint', () {
    test('has one or more pins, each one JSON can carry', () {
      expect(PostEndpoint.of(PlatformName.parse('slack')!, {}), isNull);
      expect(
        PostEndpoint.of(PlatformName.parse('slack')!, {
          PinName.parse('channel')!: 'C1\uD800',
        }),
        isNull,
      );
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

    test('names its platform and pins on the wire, never a shape', () {
      expect(encodePostEndpoint(slackEndpoint).toJson(), {
        'platform': 'slack',
        'pinned': {'channel': 'C123', 'thread_ts': '1700000000.000100'},
      });
    });

    test('an xflow endpoint reads back as it was written', () {
      final xflow = PostEndpoint.of(PlatformName.parse('xflow')!, {
        PinName.parse('conversation')!: '7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
      })!;
      expect(encodePostEndpoint(xflow).toJson()['platform'], 'xflow');
      expect(
        decodePostEndpoint(
          readUnder(ConsumerField.postEndpoint, encodePostEndpoint(xflow)),
        ),
        xflow,
      );
    });

    test('a pin name outside the alphabet is refused by position', () {
      expect(
        () => decodePostEndpoint(
          readUnder(ConsumerField.postEndpoint, {
            'platform': 'slack',
            'pinned': {'a.b': 'x'},
          }),
        ),
        refusedAs('`postEndpoint.pinned{0}` is not a pin name'),
      );
    });

    test('no pins is refused', () {
      expect(
        () => decodePostEndpoint(
          readUnder(ConsumerField.postEndpoint, {
            'platform': 'slack',
            'pinned': <String, Object?>{},
          }),
        ),
        refusedAs('`postEndpoint.pinned` is not one or more pins'),
      );
    });

    test('prints its platform and pin names, never a value', () {
      expect('$slackEndpoint', 'PostEndpoint(slack, channel, thread_ts)');
    });
  });

  group("a shape admits exactly its pins", () {
    test('a missing or extra pin is refused', () {
      expect(slackShape.admitsPins({PinName.parse('channel')!: 'C1'}), isFalse);
      expect(
        slackShape.admitsPins({
          ...slackEndpoint.pinMap,
          PinName.parse('extra')!: 'x',
        }),
        isFalse,
      );
      expect(slackShape.admitsPins(slackEndpoint.pinMap), isTrue);
    });

    test("a pinned base must lie within the shape's prefixes, compared as "
        'parsed addresses', () {
      expect(_teamsAdmits('https://smba.trafficmanager.net/au/'), isTrue);
      expect(_teamsAdmits('https://smba.trafficmanager.net/'), isTrue);
      for (final outside in [
        'https://smba.trafficmanager.net.evil.example/au/',
        'https://evil.example/smba.trafficmanager.net/',
        'http://smba.trafficmanager.net/au/',
        'https://smba.trafficmanager.net:8443/au/',
        'https://smba.trafficmanager.net/au',
        'not an address',
      ]) {
        expect(_teamsAdmits(outside), isFalse, reason: outside);
      }
    });

    test('a pinned segment that would leave its place is refused', () {
      const base = 'https://smba.trafficmanager.net/au/';
      expect(_teamsAdmits(base, conversation: '..'), isFalse);
      expect(_teamsAdmits(base, conversation: ''), isFalse);
      expect(
        _teamsAdmits(base, conversation: 'a/../b'),
        isFalse,
        reason: 'a%2F..%2Fb still holds `..`, which a web path refuses',
      );
      expect(
        _teamsAdmits(base, conversation: 'a/b?c#d'),
        isTrue,
        reason: 'percent-encoded into one segment',
      );
    });
  });
}
