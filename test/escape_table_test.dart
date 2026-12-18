// An escaped run starts and ends where a character of the text does, so no
// slot can be part of one character's escape.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  final slack = EscapeTable.of({'&': '&amp;', '<': '&lt;', '>': '&gt;'})!;

  test('escapes each listed character and leaves the rest', () {
    expect(slack.escape('a<b>&c').holdsRun('a&lt;b&gt;&amp;c'), isTrue);
    expect(EscapeTable.none.escape('<').holdsRun('<'), isTrue);
  });

  test('a run must start and end on a character boundary', () {
    final escaped = slack.escape('x & y');
    expect(escaped.holdsRun('&amp;'), isTrue);
    expect(escaped.holdsRun(' &amp; y'), isTrue);
    expect(escaped.holdsRun('amp;'), isFalse);
    expect(escaped.holdsRun('&am'), isFalse);
    expect(escaped.holdsRun('&'), isFalse);
  });

  test('a later occurrence counts when an earlier one is mid-escape', () {
    final table = EscapeTable.of({'a': 'ab'})!;
    expect(table.escape('ab').holdsRun('b'), isTrue);
    expect(table.escape('a').holdsRun('b'), isFalse);
  });

  test('a run of a character outside the BMP is whole', () {
    expect(EscapeTable.none.escape('\u{1f600}x').holdsRun('\u{1f600}'), isTrue);
    expect(EscapeTable.none.escape('\u{1f600}x').holdsRun('\ude00x'), isFalse);
  });

  test('the empty slot is the empty run', () {
    expect(slack.escape('abc').holdsRun(''), isTrue);
  });

  test('a key of more or less than one character is refused', () {
    expect(EscapeTable.of({'&&': 'x'}), isNull);
    expect(EscapeTable.of({'': 'x'}), isNull);
    expect(EscapeTable.of({'\u{1f600}': 'x'}), isNotNull);
  });

  test('line ends are read as a drawing program reads them', () {
    expect(withLineFeeds('a\r\nb\rc\n'), 'a\nb\nc\n');
  });
}
