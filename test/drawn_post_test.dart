// A drawing holds what goes in each place alone, and reads back as it was
// written; a refusal gives one of a few reasons, with its numbers.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

final _post = drawn([
  {
    'blocks': [
      {'type': 'TextBlock', 'text': 'a'},
    ],
  },
  {'blocks': <Object?>[], 'footer': null},
]);

RefusedToDraw _refusal(WhyNotDrawn why) => RefusedToDraw(
  trajectory: trajectory,
  drawingRequest: drawingRequest,
  why: why,
);

void main() {
  test('a post is written as its contents, by place, message by message', () {
    expect(_post.toJson().toJson(), {
      'trajectory': trajectory.hex,
      'drawingRequest': drawingRequest.hex,
      'contents': [
        {
          'blocks': [
            {'type': 'TextBlock', 'text': 'a'},
          ],
        },
        {'blocks': <Object?>[], 'footer': null},
      ],
    });
  });

  test('every answer reads back as it was written', () {
    for (final AnswerToDrawingRequest answer in [
      _post,
      for (final why in <WhyNotDrawn>[
        TooManyMessages.of(140)!,
        TooLong.of(length: 100001, most: 100000)!,
        DrawingTookTooLong.of(const Duration(seconds: 5))!,
        const UnknownShape(),
      ])
        _refusal(why),
    ]) {
      final back = AnswerToDrawingRequest.fromJson(
        readUnder(ConsumerField.granted, answer.toJson()),
      );
      expect(back, answer);
      expect(back.runtimeType, answer.runtimeType);
    }
  });

  test('no messages is no drawing', () {
    expect(
      DrawnPost.of(
        trajectory: trajectory,
        drawingRequest: drawingRequest,
        contents: const [],
      ),
      isNull,
    );
    expect(
      () => DrawnPost.fromJson(
        readUnder(ConsumerField.granted, {
          ..._post.toJson(),
          'contents': <Object?>[],
        }),
      ),
      refusedAs('`granted.contents` is not a list of one or more messages'),
    );
  });

  test('an address, a pin or a whole message is a field it never writes', () {
    for (final field in ['address', 'pinned', 'bodies', 'card', 'refused']) {
      expect(
        () => AnswerToDrawingRequest.fromJson(
          JsonValue.parse({..._post.toJson(), field: <String, Object?>{}}),
        ),
        throwsA(isA<JsonFieldException>()),
        reason: field,
      );
    }
  });

  test('a place whose name is not one is refused by its position', () {
    expect(
      () => DrawnPost.fromJson(
        readUnder(ConsumerField.granted, {
          ..._post.toJson(),
          'contents': [
            {'a.b': 1},
          ],
        }),
      ),
      refusedAs('`granted.contents[0]{0}` is not a place name'),
    );
  });

  test('prints how many messages and which places, never what is in them', () {
    expect(
      '$_post',
      'DrawnPost(${trajectory.hex}, ${drawingRequest.hex}, 2 messages)',
    );
    expect('${_post.contents.last}', 'MessageContents(blocks, footer)');
  });

  group('a refusal to draw', () {
    test('says how many messages, or how long and the most there may be', () {
      expect(_refusal(TooManyMessages.of(140)!).toJson().toJson(), {
        'trajectory': trajectory.hex,
        'drawingRequest': drawingRequest.hex,
        'refused': {'tooManyMessages': 140},
      });
      expect(
        DrawingTookTooLong.of(const Duration(seconds: 5))!.toJson().toJson(),
        {
          'drawingTookTooLong': {'limitInMilliseconds': 5000},
        },
      );
      expect(TooLong.of(length: 12, most: 10)!.toJson().toJson(), {
        'tooLong': {'length': 12, 'most': 10},
      });
      expect(const UnknownShape().toJson().toJson(), {
        'unknownShape': <String, Object?>{},
      });
    });

    test('never gives numbers that explain nothing', () {
      expect(TooManyMessages.of(1), isNull);
      expect(TooManyMessages.of(2), isNotNull);
      expect(TooLong.of(length: 10, most: 10), isNull);
      expect(TooLong.of(length: 11, most: 10), isNotNull);
      expect(TooLong.of(length: 1, most: -1), isNull);
      for (final none in [
        Duration.zero,
        const Duration(microseconds: 999),
        const Duration(seconds: -1),
      ]) {
        expect(DrawingTookTooLong.of(none), isNull);
      }
      expect(
        DrawingTookTooLong.of(const Duration(microseconds: 1999))?.limit,
        const Duration(milliseconds: 1),
        reason: 'as it reads back',
      );
    });

    test('gives no reason outside the closed set, and only one', () {
      for (final why in <Object?>[
        {'tooManyMessages': 1},
        {
          'tooLong': {'length': 1, 'most': 1},
        },
        {
          'drawingTookTooLong': {'limitInMilliseconds': 0},
        },
        {
          'drawingTookTooLong': {'limitInMilliseconds': 5000, 'x': 1},
        },
        {'drawingTookTooLong': 5000},
        {
          'unknownShape': {'text': 'try again with this'},
        },
        {'other': 1},
        <String, Object?>{},
        {'tooManyMessages': 3, 'unknownShape': <String, Object?>{}},
        'too-long',
      ]) {
        expect(
          () => AnswerToDrawingRequest.fromJson(
            JsonValue.parse({
              ..._refusal(const UnknownShape()).toJson(),
              'refused': why,
            }),
          ),
          throwsA(isA<JsonFieldException>()),
          reason: '$why',
        );
      }
    });
  });
}
