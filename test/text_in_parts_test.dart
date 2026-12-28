// A card's text longer than one of its platform's blocks is shown whole,
// over several, cut where this package cuts it and nowhere else.
import 'dart:math';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

final _slack = EscapeTable.of({'&': '&amp;', '<': '&lt;', '>': '&gt;'})!;

Map<String, Object?> _partsOf(
  String source, {
  String of = 'block',
  int max = 5,
}) => {'partsOf': source, 'of': of, 'max': max};

Map<String, Object?> _textPart([int maxLength = 40]) => {
  'textPart': {'escape': 'slack', 'maxLength': maxLength},
};

/// A card whose blocks are one JSON list, as Slack's are.
Map<String, Object?> _json({
  List<Object?>? blocks,
  Map<String, Object?>? block,
  Map<String, Object?> also = const {},
}) => {
  ...cardShapeJson(),
  'templates': {
    'card': object({
      'channel': {'pinned': 'channel'},
      'thread_ts': {'pinned': 'thread_ts'},
      'blocks': {
        'listInOrder':
            blocks ?? ['what', _partsOf('change'), 'why', 'approve', 'refuse'],
      },
    }),
    'what': text('slack', source: 'whatItDoes'),
    'why': text('slack', source: 'why'),
    'block': block ?? _block(_textPart()),
    'approve': cardSecret('approve'),
    'refuse': cardSecret('refuse'),
    ...also,
  },
};

Map<String, Object?> _block(Map<String, Object?> slot) => object({
  'type': literal('section'),
  'text': object({'type': literal('plain_text'), 'text': slot}),
});

PostShape _shape(Map<String, Object?> json) =>
    PostShape.fromJson(JsonValue.parse(json));

Matcher get _refusedShape => throwsA(
  isA<JsonFieldException>().having(
    (e) => '$e',
    'message',
    contains('a post shape'),
  ),
);

Map<String, Object?> _drawnBlock(String part) => {
  'type': 'section',
  'text': {'type': 'plain_text', 'text': part},
};

GrantToPost? _grant(
  ApprovalCardContent texts,
  List<String> parts, {
  PostShape? shape,
}) => GrantToPost.of(
  shape: shape ?? _shape(_json()),
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: texts,
  drawn: drawn([
    JsonObject.of({
      'channel': 'C123',
      'thread_ts': '1700000000.000100',
      'blocks': [
        _slack.escape(texts.whatItDoes.value).text,
        for (final part in parts) _drawnBlock(part),
        _slack.escape(texts.why.value).text,
        cardSecret('approve'),
        cardSecret('refuse'),
      ],
    }),
  ]),
  cardSecrets: cardSecrets,
);

void main() {
  group('a text is cut', () {
    test('after the last line end that fits, else before a space, else '
        'between characters', () {
      for (final (text, max, parts, why) in [
        ('short', 30, ['short'], 'it fits'),
        ('ab\ncd\nef', 7, ['ab\ncd\n', 'ef'], 'at a line end'),
        (
          'abcd efgh  ijklmnopqrst',
          20,
          ['abcd efgh', '⟨line continues⟩  ij', '⟨line continues⟩klmn'],
          'before every space there, so none is out of sight at the end',
        ),
        (
          'abcdefghijklmnopqrstu',
          20,
          ['abcdefghijklmnopqrst', '⟨line continues⟩u'],
          'one long word',
        ),
        ('a\n', 20, ['a\n'], 'a line end last'),
      ]) {
        final cut = textInParts(text, EscapeTable.none, max)!;
        expect(cut.take(parts.length), parts, reason: why);
      }
    });

    test('never through an escape, a mark or a character', () {
      expect(textInParts('${'a' * 24}&b', _slack, 25), [
        'a' * 24,
        '⟨line continues⟩&amp;b',
      ]);
      expect(textInParts('${'a' * 24}⟨U+202E⟩b', EscapeTable.none, 30), [
        'a' * 24,
        '⟨line continues⟩⟨U+202E⟩b',
      ]);
      expect(textInParts('${'a' * 24}😀b', EscapeTable.none, 25), [
        'a' * 24,
        '⟨line continues⟩😀b',
      ]);
    });

    test('never between a character and what belongs to it', () {
      final fill = 'a' * 23;
      for (final (whole, why) in [
        ('e\u0301', 'an accent'),
        ('\u05D1\u05B8\u200E', 'a vowel point and a direction mark'),
        ('\u{1F44D}\u{1F3FD}', 'a skin tone'),
        ('\u{1F1E6}\u{1F1FA}', 'a flag'),
        ('b\n', 'its line end'),
        ('b\n\n', 'the blank lines after it'),
      ]) {
        expect(
          textInParts(
            '$fill${whole}rest',
            EscapeTable.none,
            fill.length + whole.length - 1, // one short of the whole
          )!.first,
          fill,
          reason: why,
        );
      }
      expect(textInParts('$fill\u05D0\u200E', EscapeTable.none, 24), [
        fill,
        '⟨line continues⟩\u05D0\u200E',
      ]);
      expect(textInParts('${fill}a\n', EscapeTable.none, 24), [
        fill,
        '⟨line continues⟩a\n',
      ]);
    });

    test('so that every part shows something', () {
      expect(textInParts('\n${'x' * 30}', EscapeTable.none, 24), [
        '\n${'x' * 23}',
        '⟨line continues⟩${'x' * 7}',
      ]);
      expect(textInParts('${'a' * 23}\n  ', EscapeTable.none, 24), [
        'a' * 22,
        '⟨line continues⟩a\n  ',
      ]);
      expect(textInParts('a${'\n' * 200}b', EscapeTable.none, 50), isNull);
    });

    test('into nothing when a part has no room for a character', () {
      expect(textInParts('a' * 40, EscapeTable.none, 16), isNull);
      expect(textInParts('a' * 40, EscapeTable.none, 17), hasLength(24));
      expect(textInParts('⟨U+202E⟩', EscapeTable.none, 7), isNull);
      expect(textInParts('', EscapeTable.none, 7), isNull);
    });

    test('and its parts are always the whole text, each within the limit, '
        'and two texts never give the same parts', () {
      final random = Random(7);
      const pieces = [
        'a',
        'b',
        ' ',
        ' ',
        '\n',
        '&',
        '<',
        '⟨U+202E⟩',
        '😀',
        '\u05D0\u200E',
        'word',
      ];
      final seen = <String, String>{};
      for (var run = 0; run < 20000; run++) {
        final text = [
          for (var i = random.nextInt(150) + 1; i > 0; i--)
            pieces[random.nextInt(pieces.length)],
        ].join();
        final max = 60 + random.nextInt(20);
        // Null only for a text of nothing but blank lines and spaces.
        final parts = textInParts(text, _slack, max);
        if (parts == null) {
          expect(text.replaceAll('\n', '').trim(), isEmpty);
          continue;
        }
        expect(
          parts.every((p) => p.trim().isNotEmpty && p.length <= max),
          isTrue,
        );
        final joined = [
          for (final (i, part) in parts.indexed)
            if (part.startsWith(lineContinues)) ...[
              if (i == 0 || parts[i - 1].endsWith('\n')) 'WRONG',
              part.substring(lineContinues.length),
            ] else ...[
              if (i > 0 && !parts[i - 1].endsWith('\n')) 'WRONG',
              part,
            ],
        ].join();
        expect(joined, _slack.escape(text).text);
        expect(seen.putIfAbsent('$max ${parts.join('|')}', () => text), text);
      }
    });

    test('quickly, however long its lines are', () {
      final watch = Stopwatch()..start();
      textInParts('\n${'a ' * 200000}', EscapeTable.none, 3000);
      textInParts('a' * 400000, EscapeTable.none, 3000);
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });
  });

  group('a card shows a long text over several blocks', () {
    final long = card(
      change: 'first line & more\nsecond line ${'x' * 60}\nend',
    );
    final parts = textInParts(long.change.value, _slack, 40)!;

    test('and is granted with exactly those parts', () {
      expect(parts, hasLength(greaterThan(3)));
      final granted = _grant(long, parts)!;
      expect(
        GrantToPost.fromJson(readUnder(ConsumerField.granted, granted.toJson()))
            .toJson(),
        granted.toJson(),
      );
      final short = card(change: 'short');
      expect(_grant(short, ['short']), isNotNull);
    });

    test('and with no part missing, repeated, moved, changed or cut '
        'elsewhere', () {
      for (final (bad, why) in [
        (parts.sublist(1), 'the first missing'),
        (parts.sublist(0, parts.length - 1), 'the last missing'),
        (<String>[], 'none'),
        ([...parts, parts.last], 'one repeated'),
        ([parts[1], parts[0], ...parts.skip(2)], 'two swapped'),
        ([...parts.take(parts.length - 1), 'end.'], 'one changed'),
        ([parts[0] + parts[1], ...parts.skip(2)], 'two joined'),
        (
          [parts[0].substring(0, 5), parts[0].substring(5), ...parts.skip(1)],
          'one cut again',
        ),
        (
          [for (final part in parts) part.replaceFirst(lineContinues, '')],
          'a broken line not said to be one',
        ),
      ]) {
        expect(_grant(long, bad), isNull, reason: why);
      }
    });

    test('and is refused past its most parts, never cut short', () {
      PostShape most(int max) => _shape(
        _json(
          blocks: [
            'what',
            _partsOf('change', max: max),
            'why',
            'approve',
            'refuse',
          ],
        ),
      );
      expect(_grant(long, parts, shape: most(parts.length)), isNotNull);
      expect(_grant(long, parts, shape: most(parts.length - 1)), isNull);
      expect(
        _grant(long, parts.sublist(1), shape: most(parts.length - 1)),
        isNull,
      );
    });

    test('through templates and lists inside each block', () {
      final shape = _shape(
        _json(
          block: object({
            'elements': {
              'listInOrder': ['inner'],
            },
          }),
          also: {
            'inner': {'template': 'slot'},
            'slot': object({'text': _textPart()}),
          },
        ),
      );
      GrantToPost? grant(List<String> shown) => GrantToPost.of(
        shape: shape,
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: long,
        drawn: drawn([
          JsonObject.of({
            'channel': 'C123',
            'thread_ts': '1700000000.000100',
            'blocks': [
              long.whatItDoes.value,
              for (final part in shown)
                {
                  'elements': [
                    {'text': part},
                  ],
                },
              long.why.value,
              cardSecret('approve'),
              cardSecret('refuse'),
            ],
          }),
        ]),
        cardSecrets: cardSecrets,
      );
      expect(grant(parts), isNotNull);
      expect(grant([parts[1], parts[0], ...parts.skip(2)]), isNull);
    });

    test('and two texts may share one block template, each with its own', () {
      final shape = _shape(
        _json(
          blocks: [
            _partsOf('whatItDoes'),
            _partsOf('change'),
            'why',
            'approve',
            'refuse',
          ],
        ),
      );
      final texts = card(whatItDoes: 'account', change: 'action');
      GrantToPost? grant(String first, String second) => GrantToPost.of(
        shape: shape,
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: texts,
        drawn: drawn([
          JsonObject.of({
            'channel': 'C123',
            'thread_ts': '1700000000.000100',
            'blocks': [
              _drawnBlock(first),
              _drawnBlock(second),
              texts.why.value,
              cardSecret('approve'),
              cardSecret('refuse'),
            ],
          }),
        ]),
        cardSecrets: cardSecrets,
      );
      expect(grant('account', 'action'), isNotNull);
      expect(grant('action', 'account'), isNull);
      expect(grant('account', 'account'), isNull);
    });
  });

  test('whether a card fits is known before it is drawn', () {
    final shape = _shape(_json());
    expect(cardTextsFitSlots(shape, card()), isTrue);
    expect(
      cardTextsFitSlots(shape, card(change: 'x' * 40 * 5)),
      isFalse,
      reason: 'more than five parts, since each cut line says it goes on',
    );
    expect(cardTextsFitSlots(shape, card(change: 'line\n' * 40)), isTrue);
    expect(cardTextsFitSlots(shape, card(change: 'line\n' * 41)), isFalse);
    expect(cardTextsFitSlots(shape, card(why: '&' * 800)), isTrue);
    expect(cardTextsFitSlots(shape, card(why: '&' * 801)), isFalse);
    expect(cardTextsFitSlots(shape, card(whatItDoes: 'x' * 4001)), isFalse);
    expect(cardTextsFitSlots(slackShape, card()), isFalse);

    PostShape also(Map<String, Object?> node) => _shape(
      _json(
        blocks: ['what', _partsOf('change'), 'approve', 'refuse', 'more'],
        also: {
          'more': node,
          'short': text('slack', maxLength: 50, source: 'why'),
        },
      ),
    );
    final lines = card(change: 'line\n' * 20);
    expect(cardTextsFitSlots(shape, lines), isTrue);
    expect(
      cardTextsFitSlots(
        also(text('slack', maxLength: 50, source: 'change')),
        lines,
      ),
      isFalse,
      reason: 'a second slot every body has is too short',
    );
    Map<String, Object?> list(int min, List<String> of) => {
      'list': {'of': of, 'min': min, 'max': 1},
    };
    final longWhy = card(why: 'x' * 51);
    expect(cardTextsFitSlots(also(list(0, ['short'])), longWhy), isTrue);
    expect(cardTextsFitSlots(also(list(1, ['short'])), longWhy), isFalse);
    expect(cardTextsFitSlots(also(list(1, ['short', 'why'])), longWhy), isTrue);
  });

  test('a list of either text in parts holds the one that was drawn', () {
    final shape = _shape(
      _json(
        blocks: ['what', _partsOf('change'), 'why', 'approve', 'refuse', 'any'],
        also: {
          'any': {
            'list': {
              'of': ['account', 'action'],
              'min': 1,
              'max': 1,
            },
          },
          'account': {
            'listInOrder': [_partsOf('whatItDoes')],
          },
          'action': {
            'listInOrder': [_partsOf('change')],
          },
        },
      ),
    );
    final texts = card(whatItDoes: 'account', change: 'action');
    GrantToPost? grant(String shown) => GrantToPost.of(
      shape: shape,
      to: slackEndpoint,
      asAccount: hart,
      trajectory: trajectory,
      content: texts,
      drawn: drawn([
        JsonObject.of({
          'channel': 'C123',
          'thread_ts': '1700000000.000100',
          'blocks': [
            'account',
            _drawnBlock('action'),
            texts.why.value,
            cardSecret('approve'),
            cardSecret('refuse'),
            [
              [_drawnBlock(shown)],
            ],
          ],
        }),
      ]),
      cardSecrets: cardSecrets,
    );
    expect(grant('account'), isNotNull);
    expect(grant('action'), isNotNull);
    expect(grant('neither'), isNull);
  });

  group('a shape with a text in parts', () {
    test('is a card, so it has no slot for a post and needs both secrets', () {
      expect(
        () => _shape(
          _json(
            blocks: ['post', _partsOf('change')],
            also: {'post': text('slack')},
          )..update('templates', (templates) {
            if (templates is Map<String, Object?>) {
              templates.removeWhere(
                (name, _) => !{'card', 'post', 'block'}.contains(name),
              );
            }
            return templates;
          }),
        ),
        _refusedShape,
      );
    });

    test('reads back as it was written, and lists the slot for a drawer', () {
      final shape = _shape(_json());
      expect(PostShape.fromJson(shape.toJson()), shape);
      expect(shape.toJson().toString(), _shape(_json()).toJson().toString());
      expect(
        [for (final s in shape.textSlots) (s.source, s.maxLength, s.maxParts)],
        [
          (TextSource.whatItDoes, 4000, null),
          (TextSource.change, 40, 5),
          (TextSource.why, 4000, null),
        ],
      );
    });

    test('has one part slot in each item, and nothing that could vary, show '
        'another text or carry a secret', () {
      for (final (json, why) in [
        (_json(block: _block(literal('x'))), 'no part'),
        (
          _json(block: object({'a': _textPart(), 'b': _textPart()})),
          'two parts',
        ),
        (
          _json(
            block: object({
              'a': {'template': 'slot'},
              'b': {'template': 'slot'},
            }),
            also: {'slot': _textPart()},
          ),
          'one part twice, through a template',
        ),
        (
          _json(
            block: object({
              'a': {
                'list': {
                  'of': ['slot'],
                  'min': 1,
                  'max': 1,
                },
              },
            }),
            also: {'slot': _textPart()},
          ),
          'a list, which could vary',
        ),
        (
          _json(
            block: object({
              'a': _textPart(),
              'b': text('slack', source: 'why'),
            }),
          ),
          'another text',
        ),
        (
          _json(block: object({'a': _textPart(), 'b': cardSecret('approve')})),
          'a secret',
        ),
        (
          _json(
            block: object({
              'a': _textPart(),
              'b': {
                'listInOrder': [_partsOf('change')],
              },
            }),
          ),
          'parts within parts',
        ),
        (
          _json(
            blocks: [
              'what',
              _partsOf('change'),
              'block',
              'why',
              'approve',
              'refuse',
            ],
          ),
          'a part outside a text in parts',
        ),
      ]) {
        expect(() => _shape(json), _refusedShape, reason: why);
      }
    });

    test('counts as showing the text, so a card needs no other slot for it, '
        'and still needs the other text', () {
      expect(_shape(_json()), isNotNull);
      expect(
        () => _shape(
          _json(blocks: [_partsOf('change'), 'why', 'approve', 'refuse']),
        ),
        _refusedShape,
      );
    });

    test('names a card\'s whatItDoes or change, with a most of 1 or more', () {
      for (final (place, why) in [
        (_partsOf('why'), 'why'),
        (_partsOf('post'), 'a post'),
        (_partsOf('change', max: 0), 'none'),
      ]) {
        expect(
          () => _shape(
            _json(blocks: ['what', 'why', place, 'approve', 'refuse']),
          ),
          refusedAs(
            '`templates{2}.object{0}.listInOrder[2]` is not a card\'s '
            'whatItDoes or change in parts, with a max of 1 or more',
          ),
          reason: why,
        );
      }
      expect(
        () => _shape(
          _json(
            blocks: [
              'what',
              _partsOf('change', of: 'missing'),
              'why',
              'approve',
              'refuse',
            ],
          ),
        ),
        _refusedShape,
      );
      expect(
        TextPartNode.of(EscapeTableName.parse('a')!, maxLength: 0),
        isNull,
      );
    });
  });
}
