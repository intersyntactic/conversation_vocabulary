// A post's text and footer are read back exactly as written, and
// strictly, since both leave the machine.
import 'dart:convert';

import 'package:checked_json/checked_json.dart' show JsonValue;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';

final _text = PostText.parse('Done: the draft is in the folder.')!;
final _footer = PostText.parse('turn 3 \u{b7} context 152k of 200k (76%)')!;

void main() {
  test('content with and without a footer reads back as itself', () {
    for (final content in [
      PostContent(text: _text, footer: _footer),
      PostContent(text: _text),
    ]) {
      final text = jsonEncode(encodePostContent(content));
      expect(decodePostContent(JsonValue.decode(text)), content);
    }
  });

  test('content is written as its text, and its footer when there is one', () {
    expect(
      jsonEncode(encodePostContent(PostContent(text: _text))),
      '{"text":"Done: the draft is in the folder."}',
    );
    expect(
      jsonEncode(encodePostContent(PostContent(text: _text, footer: _footer))),
      '{"footer":"turn 3 \u{b7} context 152k of 200k (76%)",'
      '"text":"Done: the draft is in the folder."}',
    );
  });

  test('anything else is refused, naming the field', () {
    final good = encodePostContent(PostContent(text: _text, footer: _footer));
    for (final json in <Object?>[
      null,
      'Done',
      [good],
      good.without({'text'}),
      good.withFields({'text': ''}),
      good.withFields({'text': ' \n'}),
      good.withFields({'text': 7}),
      good.withFields({'footer': null}),
      good.withFields({'footer': '\u{200b}'}),
      good.withFields({'footer': 3}),
      good.withFields({'extra': 1}),
    ]) {
      expect(
        () => decodePostContent(readUnder(ConsumerField.content, json)),
        refusedUnder('content'),
        reason: '$json',
      );
    }
  });
}
