// A shape with no list draws from its data alone, and what it draws is
// granted; a shape that needs a drawing program of its own draws nothing.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

final _call = EntryId.parse('d' * 64)!;

JsonObject? _draw(
  PostShape shape,
  PostEndpoint to,
  String text, {
  StreamPosition? at,
}) => drawFromShape(
  shape: shape,
  to: to,
  trajectory: trajectory,
  text: PostText.parse(text)!,
  streamPosition: at,
);

GrantToPost? _grant(
  PostShape shape,
  PostEndpoint to,
  String text,
  JsonObject body, {
  StreamPosition? at,
}) => GrantToPost.of(
  shape: shape,
  to: to,
  asAccount: hart,
  trajectory: trajectory,
  content: content(text),
  drawn: drawn([body]),
  streamPosition: at,
);

void main() {
  test('fills literals, pins and an escaped text slot, and is granted', () {
    final body = _draw(slackShape, slackEndpoint, 'a & <b>')!;
    expect(body.toJson(), {
      'channel': 'C123',
      'thread_ts': '1700000000.000100',
      'text': 'a &amp; &lt;b&gt;',
      'unfurl_links': false,
    });
    expect(_grant(slackShape, slackEndpoint, 'a & <b>', body), isNotNull);
  });

  test('fills nested text, and is granted', () {
    final body = _draw(whatsAppShape, whatsAppEndpoint, 'hi\r\nthere')!;
    expect(body.toJson()['text'], {'body': 'hi\nthere', 'preview_url': false});
    expect(
      _grant(whatsAppShape, whatsAppEndpoint, 'hi\r\nthere', body),
      isNotNull,
    );
  });

  test('draws nothing for a shape with a list, which needs its own '
      'drawing program', () {
    expect(_draw(teamsShape, teamsEndpoint, 'hi'), isNull);
  });

  test('draws nothing for an endpoint the shape does not admit', () {
    expect(_draw(slackShape, whatsAppEndpoint, 'hi'), isNull);
  });

  test('draws nothing when the escaped text is longer than its slot', () {
    expect(
      _draw(
        pieceShape,
        xflowEndpoint,
        'x' * 20,
        at: StreamPosition.of(_call, 0),
      ),
      isNotNull,
    );
    expect(
      _draw(
        pieceShape,
        xflowEndpoint,
        'x' * 21,
        at: StreamPosition.of(_call, 0),
      ),
      isNull,
    );
  });

  group('a stream position', () {
    final at3 = StreamPosition.of(_call, 3)!;

    test('is drawn as the flight director gives it, and granted only '
        'with that same position', () {
      final body = _draw(pieceShape, xflowEndpoint, 'piece', at: at3)!;
      expect(body.toJson()['position'], {'call': _call.hex, 'seq': 3});
      expect(
        _grant(pieceShape, xflowEndpoint, 'piece', body, at: at3),
        isNotNull,
      );
      expect(
        _grant(
          pieceShape,
          xflowEndpoint,
          'piece',
          body,
          at: StreamPosition.of(_call, 4),
        ),
        isNull,
        reason: 'a drawer can not choose its own position',
      );
      expect(_grant(pieceShape, xflowEndpoint, 'piece', body), isNull);
    });

    test('is not drawn without one', () {
      expect(_draw(pieceShape, xflowEndpoint, 'piece'), isNull);
    });

    test('is never negative', () {
      expect(StreamPosition.of(_call, -1), isNull);
    });

    test('reads back with its grant', () {
      final body = _draw(pieceShape, xflowEndpoint, 'piece', at: at3)!;
      final granted = _grant(
        pieceShape,
        xflowEndpoint,
        'piece',
        body,
        at: at3,
      )!;
      final back = GrantToPost.fromJson(
        readUnder(ConsumerField.granted, granted.toJson()),
      );
      expect(back.streamPosition, at3);
      expect(back.toJson(), granted.toJson());
    });

    test('a grant writing a null position is refused, since none is '
        'written that way', () {
      final body = _draw(slackShape, slackEndpoint, 'piece')!;
      final granted = _grant(slackShape, slackEndpoint, 'piece', body)!;
      expect(granted.toJson().containsKey('streamPosition'), isFalse);
      expect(
        () => GrantToPost.fromJson(
          readUnder(ConsumerField.granted, {
            ...granted.toJson(),
            'streamPosition': null,
          }),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });

    test('a shape with a stream position slot reads back to the same id', () {
      final back = PostShape.fromJson(
        readUnder(ConsumerField.granted, pieceShape.toJson()),
      );
      expect(back.id, pieceShape.id);
    });
  });
}
