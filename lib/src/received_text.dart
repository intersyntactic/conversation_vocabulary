/// Text a person wrote, as a source delivered it.
library;

import 'package:checked_json/checked_json.dart';

import 'refused.dart';

/// Text from something that already happened, such as a message a person
/// sent: never refused for its characters, since refusing would lose the
/// message.
///
/// A lone surrogate or a noncharacter can't be written as JSON, so
/// [withBadCharactersReplaced], the only way to make one, puts U+FFFD in
/// place of each and keeps everything else. Every [ReceivedText] can be
/// written. Text the agent is asked to send is not this type: a post's
/// text is refused instead.
final class ReceivedText {
  const ReceivedText._(this.text);

  /// [raw] as it was received, with U+FFFD in place of each lone surrogate
  /// and noncharacter.
  factory ReceivedText.withBadCharactersReplaced(String raw) =>
      ReceivedText._(replaceNonInterchangeCharacters(raw));

  /// [text] as a [ReceivedText], or null if it holds a character that
  /// can't be written as JSON. Private, so a translator can only replace.
  static ReceivedText? _parse(String text) =>
      isInterchangeText(text) ? ReceivedText._(text) : null;

  /// The text. May be empty.
  final String text;

  @override
  bool operator ==(Object other) => other is ReceivedText && other.text == text;

  @override
  int get hashCode => text.hashCode;

  /// How long the text is, never the text: a person wrote it, so printing
  /// it could put a control character or a direction override in a log.
  /// Read [text] for the text itself.
  @override
  String toString() => 'ReceivedText(code points: ${text.runes.length})';
}

/// [json] as a [ReceivedText], refused unless it is a string JSON can hold.
ReceivedText decodeReceivedText(JsonValue json) =>
    parsedOrRefused(json, ReceivedText._parse, WantedValue.receivedText);

/// [json] as a [ReceivedText], or null when the field is absent or null.
ReceivedText? decodeReceivedTextOrNull(JsonValue? json) => switch (json) {
  null || JsonNull() => null,
  JsonObject() ||
  JsonList() ||
  JsonString() ||
  JsonNumber() ||
  JsonBoolean() => decodeReceivedText(json),
};
