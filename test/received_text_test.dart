// Text from something that already happened keeps everything but the
// characters JSON can't hold, so one odd character never stops a message.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;
import 'package:test/test.dart';

const _loneHigh = '\u{d800}';
const _noncharacter = '\u{fffe}';

void main() {
  test('each lone surrogate and noncharacter becomes U+FFFD, and nothing '
      'else changes', () {
    final text = ReceivedText.withBadCharactersReplaced(
      'a${_loneHigh}b${_noncharacter}c 🙂',
    );
    expect(text.text, 'a\u{fffd}b\u{fffd}c 🙂');
  });

  test('text with nothing to replace is kept as it is', () {
    expect(ReceivedText.withBadCharactersReplaced('').text, '');
    expect(ReceivedText.withBadCharactersReplaced('héllo').text, 'héllo');
  });

  test('it prints its length, never its text', () {
    final text = ReceivedText.withBadCharactersReplaced('hi \u{202e}there');
    expect('$text', 'ReceivedText(code points: 9)');
  });

  test('a preview or display name present as null reads as none', () {
    final quote = Quote.fromJson(
      JsonObject.of({
        'author': {'displayName': null, 'shape': 'UnknownAuthor'},
        'preview': null,
        'source': '2',
      }),
    );
    expect(quote.preview, isNull);
    expect(
      quote.author,
      isA<UnknownAuthor>().having((a) => a.displayName, 'name', isNull),
    );
  });

  test('a text that is not a string is refused as not a string', () {
    expect(
      () =>
          WhatChanged.fromJson(JsonObject.of({'shape': 'Edited', 'text': 42})),
      throwsA(
        isA<JsonFieldException>().having(
          (e) => e.message,
          'message',
          '`text` is not a string with no lone surrogate or noncharacter',
        ),
      ),
    );
  });

  test('a message holding a lone surrogate is written, and reads back '
      'with U+FFFD in its place', () {
    final bad = ReceivedText.withBadCharactersReplaced('who$_loneHigh?');
    final said = UserSaid(
      author: ActorId.parse('teams:f6a2.../b901...')!,
      source: SourceMessageId.parse('1')!,
      text: bad,
      quotes: Quote(
        source: SourceMessageId.parse('2')!,
        author: UnknownAuthor(bad),
        preview: bad,
      ),
    );
    final back = UserSaid.fromJson(
      JsonObject.parse(jsonDecode(jsonEncode(said.toJson())))!,
    );
    expect(back.text.text, 'who\u{fffd}?');
    expect(back.quotes!.preview, bad);
    expect(
      back.quotes!.author,
      isA<UnknownAuthor>().having((a) => a.displayName, 'name', bad),
    );
    final edited = Edited(text: bad);
    expect(
      WhatChanged.fromJson(JsonObject.parse(edited.toJson())!),
      isA<Edited>().having((e) => e.text, 'text', bad),
    );
  });
}
