// A shape can limit a pinned path segment to a signed-off set, so a token
// that could post from other numbers posts only from the ones signed off.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
import 'package:test/test.dart';

import 'shapes.dart';

final _number = PinName.parse('phone_number_id')!;

/// The number [whatsAppEndpoint] pins.
const _pinned = '106540352242922';

/// How [whatsAppShape] reads a response.
final _response = switch (whatsAppShape.delivery) {
  PostAsWebRequests(:final response) => response,
  BodiesToPinnedConversation() => throw StateError('WhatsApp posts by web'),
};

/// WhatsApp's shape, its number's segment written as [segment].
Map<String, Object?> _shapeJson(Map<String, Object?> segment) => {
  ...whatsAppShapeJson(),
  'webRequests': {
    'address': {
      'base': {'literal': 'https://graph.facebook.com/'},
      'segments': [
        {'literal': 'v27.0'},
        segment,
        {'literal': 'messages'},
      ],
    },
    'response': _response.toJson(),
  },
};

PostShape _shape(Map<String, Object?> segment) =>
    PostShape.fromJson(JsonValue.parse(_shapeJson(segment)));

PostShape _limitedTo(List<String> numbers) =>
    _shape({'pinned': 'phone_number_id', 'oneOf': numbers});

PostEndpoint _from(String number) => PostEndpoint.of(
  whatsAppEndpoint.platform,
  {...whatsAppEndpoint.pinMap, _number: number},
)!;

JsonObject? _draw(PostShape shape, PostEndpoint to) => drawFromShape(
  shape: shape,
  to: to,
  trajectory: trajectory,
  text: PostText.parse('hi')!,
);

GrantToPost? _grant(PostShape shape, PostEndpoint to, JsonObject body) =>
    GrantToPost.of(
      shape: shape,
      to: to,
      asAccount: hart,
      trajectory: trajectory,
      content: content('hi'),
      drawn: drawn([body]),
    );

void main() {
  test('is written with its set in the order given, and reads back to the '
      'same id', () {
    final shape = _limitedTo(['2', _pinned]);
    expect(
      shape.toJson(),
      _shapeJson({
        'pinned': 'phone_number_id',
        'oneOf': ['2', _pinned],
      }),
    );
    expect(PostShape.fromJson(shape.toJson()).id, shape.id);
    expect(shape.id, isNot(whatsAppShape.id));
  });

  test('with no set is written as before', () {
    expect(whatsAppShape.toJson(), whatsAppShapeJson());
  });

  test('a post from a number in the set is granted, and from any other is '
      'refused, whoever drew it', () {
    final shape = _limitedTo(['2', _pinned]);
    final body = _draw(shape, whatsAppEndpoint)!;
    expect(_grant(shape, whatsAppEndpoint, body), isNotNull);

    for (final number in [
      '3',
      '1065403522429222',
      '10654035224292',
      '$_pinned ',
      ' $_pinned',
      '２',
    ]) {
      final elsewhere = _from(number);
      expect(shape.admitsPins(elsewhere.pinMap), isFalse, reason: number);
      expect(_draw(shape, elsewhere), isNull, reason: number);
      expect(_grant(shape, elsewhere, body), isNull, reason: number);
      expect(
        _grant(whatsAppShape, elsewhere, body),
        isNotNull,
        reason: 'only the set refuses $number',
      );
    }
  });

  test('live text is drawn only for a number in the set', () {
    JsonObject? live(PostEndpoint to) => drawLiveTextFromShape(
      shape: _limitedTo([_pinned]),
      to: to,
      trajectory: trajectory,
      live: LiveText.of('hi')!,
    );
    expect(live(whatsAppEndpoint), isNotNull);
    expect(live(_from('3')), isNull);
  });

  test('a grant whose number was changed after it was made is refused when '
      'read', () {
    final shape = _limitedTo([_pinned]);
    final json = _grant(
      shape,
      whatsAppEndpoint,
      _draw(shape, whatsAppEndpoint)!,
    )!.toJson();
    expect(GrantToPost.fromJson(json).toJson(), json);
    expect(
      () => GrantToPost.fromJson(
        json.withFields({'to': encodePostEndpoint(_from('3'))}),
      ),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('no address is filled in with a value outside the set', () {
    final address = PostAsWebRequests.of(
      base: LiteralBase.of(addressPrefixFromText('https://a.example/')!)!,
      segments: [
        PinnedSegment.limitedTo(_number, ['1'])!,
      ],
      response: _response,
    )!.address;
    expect(address.filledIn((_) => '1')!.path.value, '/1');
    expect(address.filledIn((_) => '2'), isNull);
    expect(address.filledIn((_) => null), isNull);
  });

  test('a set can\'t be changed once made', () {
    final given = ['1'];
    final segment = PinnedSegment.limitedTo(_number, given)!;
    given.add('2');
    expect(segment.admits('2'), isFalse);
    expect(() => segment.oneOf!.add('2'), throwsUnsupportedError);
  });

  group('a set that is not one or more different values', () {
    for (final (what, set) in [
      ('empty', <String>[]),
      ('repeating', ['1', '2', '1']),
      ('holding an empty string', ['1', '']),
    ]) {
      test('$what is never built or read', () {
        expect(PinnedSegment.limitedTo(_number, set), isNull);
        expect(
          () => _limitedTo(set),
          throwsA(
            isA<JsonFieldException>().having(
              (e) => e.message,
              'message',
              '`webRequests.address.segments[1].oneOf` is not one or more '
                  'different path segments, none empty',
            ),
          ),
        );
      });
    }

    test('holding text JSON can\'t carry is never built', () {
      expect(PinnedSegment.limitedTo(_number, ['\uFFFE']), isNull);
      expect(PinnedSegment.limitedTo(_number, ['\uD800']), isNull);
    });

    test('a null set, a set that isn\'t a list of strings, or a set on a '
        'literal segment is refused, never read as no limit', () {
      for (final segment in <Map<String, Object?>>[
        {'pinned': 'phone_number_id', 'oneOf': null},
        {'pinned': 'phone_number_id', 'oneOf': '1'},
        {
          'pinned': 'phone_number_id',
          'oneOf': [1],
        },
        {
          'literal': 'x',
          'oneOf': ['x'],
        },
        {
          'pinned': 'phone_number_id',
          'oneof': ['1'],
        },
      ]) {
        expect(
          () => _shape(segment),
          throwsA(isA<JsonFieldException>()),
          reason: '$segment',
        );
      }
    });
  });
}
