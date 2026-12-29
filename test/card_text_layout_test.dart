// A card's text longer than one of its platform's blocks is cut where this
// package cuts it, and a long run of characters gets places to wrap.
import 'dart:math';

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_conversation_vocabulary/src/card_text_layout.dart'
    show wholeText;
import 'package:test/test.dart';

final _slack = EscapeTable.of({'&': '&amp;', '<': '&lt;', '>': '&gt;'})!;

/// [text] with each place to wrap shown as `|`.
String _wrapped(String text, {int every = 3, EscapeTable? table}) => wholeText(
  text,
  table ?? EscapeTable.none,
  every,
).replaceAll(placeToWrap, '|');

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
        final cut = textInBlocks(text, EscapeTable.none, max)!;
        expect(cut.take(parts.length), parts, reason: why);
      }
    });

    test('never through an escape, a mark or a character', () {
      expect(textInBlocks('${'a' * 24}&b', _slack, 25), [
        'a' * 24,
        '⟨line continues⟩&amp;b',
      ]);
      expect(textInBlocks('${'a' * 24}⟨U+202E⟩b', EscapeTable.none, 30), [
        'a' * 24,
        '⟨line continues⟩⟨U+202E⟩b',
      ]);
      expect(textInBlocks('${'a' * 24}😀b', EscapeTable.none, 25), [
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
          textInBlocks(
            '$fill${whole}rest',
            EscapeTable.none,
            fill.length + whole.length - 1, // one short of the whole
          )!.first,
          fill,
          reason: why,
        );
      }
      expect(textInBlocks('$fill\u05D0\u200E', EscapeTable.none, 24), [
        fill,
        '⟨line continues⟩\u05D0\u200E',
      ]);
      expect(textInBlocks('${fill}a\n', EscapeTable.none, 24), [
        fill,
        '⟨line continues⟩a\n',
      ]);
    });

    test('so that every part shows something', () {
      expect(textInBlocks('\n${'x' * 30}', EscapeTable.none, 24), [
        '\n${'x' * 23}',
        '⟨line continues⟩${'x' * 7}',
      ]);
      expect(textInBlocks('${'a' * 23}\n  ', EscapeTable.none, 24), [
        'a' * 22,
        '⟨line continues⟩a\n  ',
      ]);
      expect(textInBlocks('a${'\n' * 200}b', EscapeTable.none, 50), isNull);
    });

    test('into nothing when a part has no room for a character', () {
      expect(textInBlocks('a' * 40, EscapeTable.none, 16), isNull);
      expect(textInBlocks('a' * 40, EscapeTable.none, 17), hasLength(24));
      expect(textInBlocks('⟨U+202E⟩', EscapeTable.none, 7), isNull);
      expect(textInBlocks('', EscapeTable.none, 7), isNull);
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
        final parts = textInBlocks(text, _slack, max);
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
        expect(joined, _slack.escape(text));
        expect(seen.putIfAbsent('$max ${parts.join('|')}', () => text), text);
      }
    });

    test('quickly, however long its lines are', () {
      final watch = Stopwatch()..start();
      textInBlocks('\n${'a ' * 200000}', EscapeTable.none, 3000);
      textInBlocks('a' * 400000, EscapeTable.none, 3000);
      expect(watch.elapsed, lessThan(const Duration(seconds: 20)));
    });
  });

  group('places to wrap', () {
    test('go in a run with no space or line end, after so many characters', () {
      for (final (text, wrapped) in [
        ('abc', 'abc'),
        ('abcd', 'abc|d'),
        ('abcdefg', 'abc|def|g'),
        ('ab cdef', 'ab |cde|f'),
        ('abc def', 'abc |def'),
        ('ab( c  d', 'ab( |c  |d'),
        ('abc\ndef', 'abc\ndef'),
        ('abcdef\ng', 'abc|def\ng'),
        ('', ''),
      ]) {
        expect(_wrapped(text), wrapped);
      }
      expect(wholeText('abcdef', EscapeTable.none, null), 'abcdef');
    });

    test('count characters, never parting one, a mark or an escape', () {
      expect(
        _wrapped('e\u0301e\u0301e\u0301e\u0301'),
        'e\u0301|e\u0301|e\u0301|e\u0301',
        reason: 'an accent counts, since some signs take up room',
      );
      expect(_wrapped('😀😀😀😀'), '😀😀😀|😀');
      expect(_wrapped('&&&&', table: _slack), '&amp;&amp;&amp;|&amp;');
      expect(
        _wrapped('ab⟨U+202E⟩c'),
        'ab|⟨U+202E⟩|c',
        reason: 'a mark is as wide as what it is shown by',
      );
    });

    test('go after a space an escape writes as one that never wraps', () {
      final table = EscapeTable.of({' ': '\u00A0'})!;
      expect(_wrapped('ab cd', table: table), 'ab\u00A0|cd');
      final both = EscapeTable.of({' ': '\u00A0\u200B\u200E'})!;
      expect(_wrapped('ab cd', table: both), 'ab\u00A0|\u200Ecd');
    });

    test('count line ends an escape writes as something else', () {
      final table = EscapeTable.of({'\n': '⏎'})!;
      expect(_wrapped('ab${'\n' * 9}cd', table: table), 'a|b${'⏎' * 9}|cd');
    });

    test('go beside a right-to-left word, and inside one only when it is '
        'twice as long', () {
      const mark = '\u200E';
      const arabic = '\u0633\u0645\u0643\u0644\u0633\u0645';
      expect(_wrapped('$arabic$mark'), '$arabic$mark');
      expect(_wrapped('${arabic}abc'), '$arabic|abc');
      expect(_wrapped('$arabic${mark}abcd'), '$arabic$mark|abc|d');
      expect(_wrapped('abc$arabic'), 'abc|$arabic');
      expect(_wrapped('$arabic\u0643'), '$arabic|\u0643');
    });

    test('leave no long run in any text, whatever is mixed into it', () {
      final random = Random(3);
      const pieces = [
        'a',
        'b',
        '&',
        '⟨U+202E⟩',
        '😀',
        '\u05D0', // Hebrew, as an agent's reason holds it
        '\u0633',
        '\u05D0\u200E', // and as a value does
        '\u0915\u093E\u093E\u093E', // signs that take up room
        ')',
        ' ',
        '\n',
      ];
      for (var run = 0; run < 20000; run++) {
        // Mostly without the space and the line end, which end a run.
        final among = random.nextInt(4) == 0 ? pieces.length : 10;
        final text = [
          for (var i = random.nextInt(80) + 1; i > 0; i--)
            pieces[random.nextInt(among)],
        ].join();
        final wrapped = _wrapped(text, every: 10);
        expect(wrapped.replaceAll('|', ''), text);
        for (final stretch in wrapped.split(RegExp(r'[ \n|]'))) {
          expect(
            stretch.replaceAll('\u200E', '').runes.length,
            lessThanOrEqualTo(20),
          );
        }
        expect(
          RegExp(r' [^ \n|]').hasMatch(wrapped),
          isFalse,
          reason: 'a line may not end at a space beside some signs',
        );
      }
      final signs = '\u0915${'\u093E' * 30}';
      expect(
        _wrapped('/srv/a$signs$signs/../x', every: 20),
        '/srv/a|$signs|$signs|/../x',
      );
      final hostile = '${'b' * 9}\u05D0' * 50;
      expect('|'.allMatches(_wrapped(hostile, every: 10)).length, 49);
    });

    test('count towards a block, and none starts one', () {
      List<String>? cut(int most) => textInBlocks(
        'abcdefghijklmnopqrstu',
        EscapeTable.none,
        most,
        wrapEvery: 3,
      )?.map((block) => block.replaceAll(placeToWrap, '|')).toList();
      expect(cut(22), ['abc|def|ghi|jkl|mno|pq', '⟨line continues⟩r|stu']);
      expect(cut(23), ['abc|def|ghi|jkl|mno|pqr', '⟨line continues⟩stu']);
      final random = Random(11);
      for (var run = 0; run < 3000; run++) {
        final text = [
          for (var i = random.nextInt(120) + 1; i > 0; i--)
            ['a', 'b', '&', ' ', '\n', '\u05D0\u200E'][random.nextInt(6)],
        ].join();
        final blocks = textInBlocks(text, _slack, 40, wrapEvery: 3);
        if (blocks == null) continue; // nothing but blank lines
        expect(blocks.every((block) => block.length <= 40), isTrue);
        expect(
          [
            for (final block in blocks)
              block.startsWith(lineContinues)
                  ? block.substring(lineContinues.length)
                  : block,
          ].join().replaceAll(placeToWrap, ''),
          _slack.escape(text),
        );
      }
    });
  });
}
