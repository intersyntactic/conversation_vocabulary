/// Text a person wrote, as a source delivered it.
library;

import 'package:checked_json/checked_json.dart';

/// Text from something that already happened, such as a message a person
/// sent: never refused for its characters, since refusing would lose the
/// message.
///
/// A lone surrogate or a noncharacter can't be written as JSON, so
/// [withBadCharactersReplaced] puts U+FFFD in place of each and keeps
/// everything else. Every [ReceivedText] can be written. Text the agent is
/// asked to send is not this type: a post's text is refused instead.
final class ReceivedText {
  const ReceivedText._(this.text);

  /// [raw] as it was received, with U+FFFD in place of each lone surrogate
  /// and noncharacter.
  factory ReceivedText.withBadCharactersReplaced(String raw) =>
      ReceivedText._(replaceNonInterchangeCharacters(raw));

  /// [text] as a [ReceivedText], or null if it holds a character that
  /// can't be written as JSON. For reading back what was written.
  static ReceivedText? parse(String text) =>
      isInterchangeText(text) ? ReceivedText._(text) : null;

  /// The text. May be empty.
  final String text;

  @override
  bool operator ==(Object other) => other is ReceivedText && other.text == text;

  @override
  int get hashCode => text.hashCode;

  @override
  String toString() => 'ReceivedText($text)';
}
