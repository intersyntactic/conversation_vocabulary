// What a message became at its source travels in the same node map form as
// the message itself, read as strictly.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;
import 'package:test/test.dart';

ReceivedText _received(String text) =>
    ReceivedText.withBadCharactersReplaced(text);

void main() {
  test('writes exactly the JSON other packages already send', () {
    expect(
      jsonEncode(
        Edited(
          text: _received('actually, tomorrow'),
          quotes: Quote(
            source: SourceMessageId.parse('1234567890.123456')!,
            author: UnknownAuthor(_received('Sam')),
          ),
        ).toJson(),
      ),
      '{"quotes":{"author":{"displayName":"Sam","shape":"UnknownAuthor"},'
      '"source":"1234567890.123456"},"shape":"Edited","text":"actually,'
      ' tomorrow"}',
    );
    expect(
      jsonEncode(Edited(text: _received('')).toJson()),
      '{"shape":"Edited","text":""}',
    );
    expect(jsonEncode(const Deleted().toJson()), '{"shape":"Deleted"}');
    expect(jsonEncode(const Restored().toJson()), '{"shape":"Restored"}');
  });

  test('round-trips Edited with a new quote', () {
    final changed = Edited(
      text: _received('actually, tomorrow'),
      quotes: Quote(
        source: SourceMessageId.parse('1234567890.123456')!,
        author: KnownAuthor(ActorId.parse('agent:7f3a9c21')!),
      ),
    );
    final back = WhatChanged.fromJson(JsonObject.parse(changed.toJson())!);
    expect(
      back,
      isA<Edited>()
          .having((e) => e.text.text, 'text', 'actually, tomorrow')
          .having((e) => e.quotes, 'quotes', isNotNull),
    );
  });

  test('round-trips Edited with no quote', () {
    final back = WhatChanged.fromJson(
      JsonObject.parse(Edited(text: _received('fixed a typo')).toJson())!,
    );
    expect(back, isA<Edited>().having((e) => e.quotes, 'quotes', isNull));
  });

  test('round-trips Deleted and Restored', () {
    expect(
      WhatChanged.fromJson(JsonObject.parse(const Deleted().toJson())!),
      isA<Deleted>(),
    );
    expect(
      WhatChanged.fromJson(JsonObject.parse(const Restored().toJson())!),
      isA<Restored>(),
    );
  });

  test('refuses an unknown shape', () {
    expect(
      () => WhatChanged.fromJson(JsonObject.of({'shape': 'Archived'})),
      throwsFormatException,
    );
  });

  test('refuses an extra field on Deleted', () {
    expect(
      () => WhatChanged.fromJson(
        JsonObject.of({'shape': 'Deleted', 'text': 'should not be here'}),
      ),
      throwsFormatException,
    );
  });

  test('refuses a missing field on Edited', () {
    expect(
      () => WhatChanged.fromJson(JsonObject.of({'shape': 'Edited'})),
      throwsA(isA<JsonFieldException>()),
    );
  });
}
