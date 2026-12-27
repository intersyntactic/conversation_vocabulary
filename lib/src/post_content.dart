/// What a granted post may say, approved: a post's text and footer, or an
/// approval card's three texts, and their JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, RecordingJsonReader;

import 'post_text.dart';
import 'refused.dart';
import 'shown_text.dart';

/// The approved texts a post's text slots are cut from: a [PostContent],
/// or an [ApprovalCardContent]. Which slot may be cut from which text is
/// the shape's to say (`TextNode.source`).
sealed class ApprovedText {
  const ApprovedText();
}

/// A post's [text], and a [footer] shown beside it when there is one,
/// such as a turn's usage. Both leave the machine, so both are approved
/// and recorded together.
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
/// Each line of [whatItDoes] and [change] starts with a letter written left
/// to right, such as a field's label; a symbol has no direction of its own: a shape's escape table keeps
/// right-to-left words in order only after a character it lists, so it can't
/// for the first ones on a line (see `showHiddenCharacters`).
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
  }) => ApprovalCardContent._(_shown(why), _shown(whatItDoes), _shown(change));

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
  (r) => r.has('why')
      ? ApprovalCardContent._(
          _decodeShown(r.value('why')),
          _decodeShown(r.value('whatItDoes')),
          _decodeShown(r.value('change')),
        )
      : _readPostContent(r),
);

/// [json] as a card's text, refused when a hidden character in it isn't
/// shown.
PostText _decodeShown(JsonValue json) {
  final text = decodePostText(json);
  return showsEveryCharacter(text.value)
      ? text
      : refused(json.path, WantedValue.shownText);
}
