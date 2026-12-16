/// What a post sends: its text and an optional footer, and their JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;

import 'post_text.dart';

/// A post's [text], and a [footer] shown beside it when there is one,
/// such as a turn's usage. Both leave the machine, so both are approved
/// and recorded together.
final class PostContent {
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
PostContent decodePostContent(JsonValue json) => json.asObject().strictly(
  (r) => PostContent(
    text: decodePostText(r.value('text')),
    footer: r.has('footer') ? decodePostText(r.value('footer')) : null,
  ),
);
