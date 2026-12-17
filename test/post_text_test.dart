// A post's text is never blank, and is kept exactly as given: what the
// airlock approves and the logbook records is what is sent.
import 'dart:convert';

import 'package:checked_json/checked_json.dart' show JsonValue;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';

void main() {
  test('text JSON cannot carry is not post text, and nothing is changed', () {
    for (final bad in ['\u{d800}', 'hi \u{dc00}', '\u{fffe}', 'a\u{fdd0}b']) {
      expect(PostText.parse(bad), isNull, reason: bad.codeUnits.toString());
    }
    expect(PostText.parse('emoji 🙂 ok')?.value, 'emoji 🙂 ok');
  });

  test('whitespace or format characters alone are not post text', () {
    for (final s in [
      '',
      ' ',
      '\n',
      '\t',
      ' \n\t\r\n ',
      '\u{a0}',
      '\u{3000}',
      '\u{200b}',
      '\u{200c}',
      '\u{200d}',
      '\u{2060}',
      '\u{feff}',
      '\u{ad}',
      '\u{200e}',
      '\u{e0001}',
      '\u{a0}\u{200b}',
      '\u{200b} \u{2060}\u{feff}',
    ]) {
      expect(PostText.parse(s), isNull, reason: jsonEncode(s));
    }
  });

  test('post text is kept exactly as given, never trimmed', () {
    for (final s in [
      'hi',
      ' hi',
      'hi ',
      '\n hi \t\n',
      '\u{200b}hi\u{200b}',
      '\u{e9}',
      '\u{1f44d}',
      '\u{1f1e6}\u{1f1fa}',
      // A tag-sequence flag: its tag characters are Cf, its first is not.
      '\u{1f3f4}\u{e0067}\u{e0062}\u{e0073}\u{e0063}\u{e0074}\u{e007f}',
      'Gr\u{fc}\u{df}e, \u{4f60}\u{597d} \u{1f44b}',
      'line one\nline two',
    ]) {
      expect(PostText.parse(s)?.value, s, reason: jsonEncode(s));
    }
  });

  test('a letter or symbol that renders as nothing is still text', () {
    for (final s in ['\u{3164}', '\u{2800}']) {
      expect(PostText.parse(s)?.value, s, reason: jsonEncode(s));
    }
  });

  test('post text reads back from its JSON as itself', () {
    final text = PostText.parse(' Gr\u{fc}\u{df}e \u{1f44b}\n')!;
    final json = JsonValue.decode(jsonEncode(encodePostText(text)));
    expect(decodePostText(json), text);
  });

  test('anything else is refused, naming the field', () {
    for (final json in <Object?>[
      null,
      '',
      ' \n',
      '\u{200b}',
      42,
      ['hi'],
      {'text': 'hi'},
    ]) {
      expect(
        () => decodePostText(readUnder(ConsumerField.text, json)),
        refusedAs('`text` is not a post text, which is never blank'),
        reason: '$json',
      );
    }
  });
}
