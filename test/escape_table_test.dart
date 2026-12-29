// An escape table says what each character of a card's text becomes.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

void main() {
  test('escapes each listed character and leaves the rest', () {
    final slack = EscapeTable.of({'&': '&amp;', '<': '&lt;', '>': '&gt;'})!;
    expect(slack.escape('a<b>&c\u{1f600}'), 'a&lt;b&gt;&amp;c\u{1f600}');
    expect(EscapeTable.none.escape('<'), '<');
  });

  test('a key of more or less than one character is refused', () {
    expect(EscapeTable.of({'&&': 'x'}), isNull);
    expect(EscapeTable.of({'': 'x'}), isNull);
    expect(EscapeTable.of({'\u{1f600}': 'x'})!.escape('\u{1f600}'), 'x');
  });

  test('line ends are read as a drawing program reads them', () {
    expect(withLineFeeds('a\r\nb\rc\n'), 'a\nb\nc\n');
  });
}
