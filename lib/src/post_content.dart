/// What a granted post may say, approved: a post's text and footer, or an
/// approval card's three texts, and their JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, RecordingJsonReader;

import 'post_text.dart';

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
/// - [change]: the action exactly as it will be granted.
final class ApprovalCardContent extends ApprovedText {
  const ApprovalCardContent({
    required this.why,
    required this.whatItDoes,
    required this.change,
  });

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
      ? ApprovalCardContent(
          why: decodePostText(r.value('why')),
          whatItDoes: decodePostText(r.value('whatItDoes')),
          change: decodePostText(r.value('change')),
        )
      : _readPostContent(r),
);
