/// The text of a post, which is never blank, and its form in JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonValue, isInterchangeText;

import 'refused.dart';

/// A post's text: anything but empty or whitespace only, kept exactly as
/// given, so what is approved and recorded is byte for byte what is sent.
///
/// It has no length limit; a driver splits a long text across messages.
final class PostText {
  const PostText._(this.value);

  /// The text, exactly as given.
  final String value;

  /// [s] as post text, exactly as given; null when it is blank, or when it
  /// holds a lone surrogate or a noncharacter, which JSON can't carry, so a
  /// post that can't be written can't be built. Text the agent sends is
  /// refused for such a character, never changed: a caller that would
  /// rather send the rest calls checked_json's
  /// `replaceNonInterchangeCharacters` first.
  ///
  /// Blank means whitespace or Unicode format characters (category Cf,
  /// such as U+200B) only. That is not "nothing visible": U+3164 and U+2800
  /// render as nothing but are letters and symbols, so they are text.
  static PostText? parse(String s) =>
      _blank.hasMatch(s) || !isInterchangeText(s) ? null : PostText._(s);

  static final _blank = RegExp(r'^[\s\p{Cf}]*$', unicode: true);

  @override
  bool operator ==(Object other) => other is PostText && other.value == value;

  @override
  int get hashCode => value.hashCode;

  /// How long the text is, never the text: it is any string, so printing
  /// it could put a control character or a direction override in a log.
  /// Read [value] for the text itself.
  @override
  String toString() => 'PostText(code points: ${value.runes.length})';
}

/// [text] as JSON: a string, exactly the text.
String encodePostText(PostText text) => text.value;

/// [json] read back as the text [encodePostText] wrote. A
/// [JsonFieldException] naming its path unless it is a string
/// [PostText.parse] accepts.
PostText decodePostText(JsonValue json) =>
    parsedOrRefused(json, PostText.parse, WantedValue.postText);
