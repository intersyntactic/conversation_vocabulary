/// What a reply sends: its text and an optional footer, and their JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;

import 'reply_text.dart';

/// A reply's [text], and a [footer] shown beside it when there is one,
/// such as a turn's usage. Both leave the machine, so both are approved
/// and recorded together.
final class ReplyContent {
  const ReplyContent({required this.text, this.footer});

  final ReplyText text;

  final ReplyText? footer;

  @override
  bool operator ==(Object other) =>
      other is ReplyContent && other.text == text && other.footer == footer;

  @override
  int get hashCode => Object.hash(text, footer);

  @override
  String toString() => 'ReplyContent($text, $footer)';
}

/// [content] as JSON: `{"text": <text>, "footer": <text>?}`, with
/// `footer` left out when there is none.
JsonObject encodeReplyContent(ReplyContent content) => JsonObject.of({
  'text': encodeReplyText(content.text),
  'footer': ?content.footer?.value,
});

/// [json] read back as the content [encodeReplyContent] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write: a field missing, extra, blank or not a string, or a
/// `footer` of null.
ReplyContent decodeReplyContent(JsonValue json) => json.asObject().strictly(
  (r) => ReplyContent(
    text: decodeReplyText(r.value('text')),
    footer: r.has('footer') ? decodeReplyText(r.value('footer')) : null,
  ),
);
