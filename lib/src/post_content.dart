/// What a granted post may say, approved: a post's text and footer, or an
/// approval card's three texts, and their JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, RecordingJsonReader;

import 'post_text.dart';
import 'refused.dart';
import 'shown_text.dart';
import 'stored_order.dart';

/// What a request to draw asks to have shown: a post's [PostContent], or a
/// card's [ApprovalCardContent].
sealed class ApprovedText {
  const ApprovedText();
}

/// A post's [text], and a [footer] shown beside it when there is one,
/// such as a turn's usage. A connector draws a post from these; nothing
/// compares what it drew with them.
final class PostContent extends ApprovedText {
  const PostContent({required this.text, this.footer});

  final PostText text;

  final PostText? footer;

  @override
  bool operator ==(Object other) =>
      other is PostContent && other.text == text && other.footer == footer;

  @override
  int get hashCode => Object.hash(text, footer);

  @override
  String toString() => 'PostContent($text, $footer)';
}

/// The three texts of a card a person ticks to approve an action, each kept
/// to its own slots so one can't stand in for another:
///
/// - [why]: the agent's own words for why it asks, shown as the agent's;
/// - [whatItDoes]: the flight director's account of the action, made from
///   the action itself, never the agent's words;
/// - [change]: the action exactly as it will be granted, but with its
///   hidden characters shown. An approval binds to the action itself, never
///   to this text.
///
/// [whatItDoes] and [change] are drawn in the order they are stored, held
/// there by U+200E marks around right-to-left characters, so no two words
/// swap places (`inStoredOrder`). An Arabic or Hebrew sentence in them then
/// has its words in stored order from left to right, not in its reading
/// order. [why] keeps its natural order: nobody approves it, and it is there
/// to be read. A card shape keeps it in an element of its own, since an app
/// may take an element's direction from its first letter.
///
/// Every text has each character that draws as nothing, or changes how the
/// text around it reads, shown as a mark such as `⟨U+202E⟩`, so nobody
/// approves something they can't see. Made only by [showing], which marks
/// them, or by [decodeApprovedText], which refuses a text it didn't.
final class ApprovalCardContent extends ApprovedText {
  const ApprovalCardContent._(this.why, this.whatItDoes, this.change);

  /// A card of these texts, as written, with their hidden characters shown.
  /// A mark is longer than what it stands for, so whether a text fits its
  /// slot is asked of the card's text, escaped by the slot's table, never
  /// of the text given here.
  factory ApprovalCardContent.showing({
    required PostText why,
    required PostText whatItDoes,
    required PostText change,
  }) => ApprovalCardContent._(
    _shown(why),
    _shownInOrder(whatItDoes),
    _shownInOrder(change),
  );

  static PostText _shownInOrder(PostText text) =>
      PostText.parse(inStoredOrder(_shown(text).value))!; // as _shown's

  static PostText _shown(PostText text) =>
      // Not blank, since text wasn't and a mark isn't, and interchange text.
      PostText.parse(showHiddenCharacters(text.value))!;

  final PostText why;
  final PostText whatItDoes;
  final PostText change;

  @override
  bool operator ==(Object other) =>
      other is ApprovalCardContent &&
      other.why == why &&
      other.whatItDoes == whatItDoes &&
      other.change == change;

  @override
  int get hashCode => Object.hash(why, whatItDoes, change);

  @override
  String toString() => 'ApprovalCardContent($why, $whatItDoes, $change)';
}

/// [content] as JSON: `{"text": <text>, "footer": <text>?}`, with
/// `footer` left out when there is none.
JsonObject encodePostContent(PostContent content) => JsonObject.of({
  'text': encodePostText(content.text),
  'footer': ?content.footer?.value,
});

/// [json] read back as the content [encodePostContent] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write: a field missing, extra, blank or not a string, or a
/// `footer` of null.
PostContent decodePostContent(JsonValue json) =>
    json.asObject().strictly(_readPostContent);

PostContent _readPostContent(RecordingJsonReader r) => PostContent(
  text: decodePostText(r.value('text')),
  footer: r.has('footer') ? decodePostText(r.value('footer')) : null,
);

/// [text] as JSON: a [PostContent] as [encodePostContent] writes it, or a
/// card as `{"why": <text>, "whatItDoes": <text>, "change": <text>}`.
JsonObject encodeApprovedText(ApprovedText text) => switch (text) {
  PostContent() => encodePostContent(text),
  ApprovalCardContent(:final why, :final whatItDoes, :final change) =>
    JsonObject.of({
      'why': encodePostText(why),
      'whatItDoes': encodePostText(whatItDoes),
      'change': encodePostText(change),
    }),
};

/// [json] read back as [encodeApprovedText] wrote it: a card when it has
/// `why`, a post's content otherwise. A [JsonFieldException] naming the
/// path to the fault for anything it doesn't write.
ApprovedText decodeApprovedText(JsonValue json) => json.asObject().strictly(
  (r) => r.has('why') ? _readCardContent(r) : _readPostContent(r),
);

/// [json] read back as the card's texts [encodeApprovedText] wrote. A
/// [JsonFieldException] naming the path to the fault for anything else.
ApprovalCardContent decodeApprovalCardContent(JsonValue json) =>
    json.asObject().strictly(_readCardContent);

ApprovalCardContent _readCardContent(RecordingJsonReader r) =>
    ApprovalCardContent._(
      _decodeShown(r.value('why')),
      _decodeShownInOrder(r.value('whatItDoes')),
      _decodeShownInOrder(r.value('change')),
    );

/// [json] as a card's text, refused when a hidden character in it isn't
/// shown.
PostText _decodeShown(JsonValue json) {
  final text = decodePostText(json);
  return showsEveryCharacter(text.value)
      ? text
      : refused(json.path, WantedValue.shownText);
}

/// As [_decodeShown], and refused unless its words keep their stored order.
PostText _decodeShownInOrder(JsonValue json) {
  final text = decodePostText(json);
  return isInStoredOrder(text.value) &&
          showsEveryCharacter(withoutOrderMarks(text.value))
      ? text
      : refused(json.path, WantedValue.shownTextInOrder);
}
