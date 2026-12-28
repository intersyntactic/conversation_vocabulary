// A shape with no list draws from its data alone, and what it draws is
// granted; a shape that needs a drawing program of its own draws nothing.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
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

JsonObject? _drawLive(
  PostShape shape,
  PostEndpoint to,
  String live, {
  StreamPosition? at,
}) => drawLiveTextFromShape(
  shape: shape,
  to: to,
  trajectory: trajectory,
  live: LiveText.of(live)!,
  streamPosition: at,
);

/// [conversationShape] with its one text slot taking empty text.
final _emptyAllowedShape = PostShape.fromJson(
  JsonValue.parse({
    ...conversationShapeJson(),
    'templates': {
      'posted': object({
        'kind': literal('posted'),
        'text': text('none', nonEmpty: false),
      }),
    },
  }),
);

void main() {
  group('live text', () {
    test('draws the body a post of the same text would', () {
      for (final (shape, to, at) in [
        (slackShape, slackEndpoint, null),
        (whatsAppShape, whatsAppEndpoint, null),
        (conversationShape, xflowEndpoint, null),
        (pieceShape, xflowEndpoint, StreamPosition.of(_call, 3)),
      ]) {
        const said = 'a & <b>\r\nc\rd';
        final live = _drawLive(shape, to, said, at: at);
        expect(live, isNotNull);
        expect(live!.toJson(), _draw(shape, to, said, at: at)!.toJson());
      }
    });

    test('may be empty or blank, which no post can be', () {
      for (final blank in ['', ' ', '\n\n', '\u200B']) {
        expect(PostText.parse(blank), isNull);
        expect(_drawLive(_emptyAllowedShape, xflowEndpoint, blank)!.toJson(), {
          'kind': 'posted',
          'text': blank,
        });
      }
    });

    test('that is empty draws nothing in a nonEmpty slot; blank does', () {
      expect(_drawLive(conversationShape, xflowEndpoint, ''), isNull);
      expect(_drawLive(conversationShape, xflowEndpoint, ' '), isNotNull);
    });

    test('holding a noncharacter draws nothing, as a post of it is refused, '
        'until the caller replaces it', () {
      for (final bad in ['a\uFFFEb', 'a\uFDD0b', 'a\u{1FFFF}b']) {
        expect(PostText.parse(bad), isNull);
        expect(_drawLive(conversationShape, xflowEndpoint, bad), isNull);
        expect(
          _drawLive(
            conversationShape,
            xflowEndpoint,
            replaceNonInterchangeCharacters(bad),
          )!.toJson()['text'],
          'a\uFFFDb',
        );
      }
    });

    test('draws nothing wherever a post would not', () {
      expect(_drawLive(teamsShape, teamsEndpoint, 'hi'), isNull);
      expect(_drawLive(slackShape, whatsAppEndpoint, 'hi'), isNull);
      expect(_drawLive(pieceShape, xflowEndpoint, 'hi'), isNull);
      expect(
        _drawLive(
          pieceShape,
          xflowEndpoint,
          'x' * 21,
          at: StreamPosition.of(_call, 0),
        ),
        isNull,
      );
    });
  });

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

  group('a shape no body could end draws nothing, never hangs or throws', () {
    PostShape chain(Map<String, Object?> templates) => PostShape.fromJson(
      JsonValue.parse({
        ...slackShapeJson(),
        'templates': {
          'message': object({
            'channel': {'pinned': 'channel'},
            'thread_ts': {'pinned': 'thread_ts'},
            'more': {'template': 't0'},
          }),
          ...templates,
        },
      }),
    );

    test('a template that holds itself inside an object', () {
      final shape = chain({
        't0': object({
          'x': {'template': 't0'},
        }),
      });
      expect(_draw(shape, slackEndpoint, 'hi'), isNull);
    });

    test('a chain of templates deeper than checked_json holds', () {
      // Each template nests two objects, so 300 of them draw 600 deep while
      // the shape itself stays within checked_json's limits.
      final shape = chain({
        for (var i = 0; i < 300; i++)
          't$i': i == 299
              ? literal(1)
              : object({
                  'x': object({
                    'y': {'template': 't${i + 1}'},
                  }),
                }),
      });
      expect(_draw(shape, slackEndpoint, 'hi'), isNull);
    });

    test('templates that double at every level', () {
      final watch = Stopwatch()..start();
      final shape = chain({
        for (var i = 0; i < 40; i++)
          't$i': i == 39
              ? literal(1)
              : object({
                  'a': {'template': 't${i + 1}'},
                  'b': {'template': 't${i + 1}'},
                }),
      });
      expect(_draw(shape, slackEndpoint, 'hi'), isNull);
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('a large literal reused past checked_json\'s count of values', () {
      final shape = chain({
        for (var i = 0; i < 10; i++)
          't$i': object({
            'a': {'template': 't${i + 1}'},
            'b': {'template': 't${i + 1}'},
          }),
        't10': literal([for (var i = 0; i < 2000; i++) i]),
      });
      expect(_draw(shape, slackEndpoint, 'hi'), isNull);
    });

    test('a chain within the limits still draws', () {
      final shape = chain({
        for (var i = 0; i < 10; i++)
          't$i': i == 9
              ? literal(1)
              : object({
                  'x': {'template': 't${i + 1}'},
                }),
      });
      final body = _draw(shape, slackEndpoint, 'hi');
      expect(body, isNotNull);
      expect(_grant(shape, slackEndpoint, 'hi', body!), isNotNull);
    });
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
