/// The id of a message the agent posted, so the logbook records exactly what
/// was posted and where, and its form there.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show WebPath;

import 'post_endpoint.dart';
import 'refused.dart';

/// A message the agent posted to [to], which the service named [id], such
/// as a Slack message's `ts`, a WhatsApp message's `wamid.…` or a Teams
/// activity's id. Made only by [PostedMessage.answering] or
/// [decodePostedMessage], so its conversation is the granted endpoint's.
final class PostedMessage {
  const PostedMessage._(this.to, this.id);

  /// The message posted to [to], which the service named [id].
  const PostedMessage.answering(PostEndpoint to, ServerAssignedMessageId id)
    : this._(to, id);

  /// Where the message was posted: the whole endpoint, since a pinned value
  /// can name the account that posted, as WhatsApp's sending number does.
  final PostEndpoint to;

  final ServerAssignedMessageId id;

  @override
  bool operator ==(Object other) =>
      other is PostedMessage && other.to == to && other.id == id;

  @override
  int get hashCode => Object.hash(to, id);

  @override
  String toString() => 'PostedMessage($to, $id)';
}

/// The path that edits the message posted to [postedTo], which the
/// server named [id]: [postedTo], `/`, then [id], as Teams' Bot Connector
/// takes `PUT .../activities/<id>` after `POST .../activities`.
///
/// Null when [postedTo] is the bare origin, ends in `/` or has a query, or
/// when one of its segments, percent-decoded, holds `/`, `\`, `?` or `#` or
/// is `.` or `..`: a server that decodes before routing reads those as
/// structure, moving the appended id off the end of the path. Null too when
/// [id] isn't 1 to 256 of `A`-`Z`, `a`-`z`, `0`-`9`, `_` or `-`: that
/// alphabet has nothing a server could decode into structure, so the edit
/// is one segment under the path the post was granted, however the server
/// reads it. An id outside it is kept as posted but can't be edited.
WebPath? editPath(WebPath postedTo, ServerAssignedMessageId id) {
  final posted = postedTo.value;
  if (posted.isEmpty ||
      posted.endsWith('/') ||
      posted.contains('?') ||
      _someSegmentDecodesToStructure(posted) ||
      !_editableId.hasMatch(id.value)) {
    return null;
  }
  return WebPath.parse('$posted/${id.value}');
}

/// Whether a segment of [path], once a server percent-decodes it, holds a
/// separator, query or fragment mark or is a dot segment.
bool _someSegmentDecodesToStructure(String path) {
  for (final segment in path.substring(1).split('/')) {
    final String decoded;
    try {
      decoded = Uri.decodeComponent(segment);
    } on FormatException {
      return true;
    }
    if (_structure.hasMatch(decoded)) return true;
  }
  return false;
}

// A separator, query or fragment mark anywhere, or a whole dot segment.
final _structure = RegExp(r'[/\\?#]|^\.{1,2}$');

final _editableId = RegExp(r'^[A-Za-z0-9_-]{1,256}$');

/// The id a server gave a message posted to it, such as the `id` in Teams'
/// Bot Connector's `{"id": "..."}` response. Its form is not documented as
/// a fixed pattern, so any printable ASCII with no space, 1 to 256
/// characters, is one: no control character or text direction override
/// can reach a log line that prints it, and none is stored at any length.
final class ServerAssignedMessageId {
  const ServerAssignedMessageId._(this.value);

  /// The id, as the server wrote it.
  final String value;

  /// [s] as a message id; null unless it is 1 to 256 characters from `!`
  /// to `~`.
  static ServerAssignedMessageId? parse(String s) =>
      _id.hasMatch(s) ? ServerAssignedMessageId._(s) : null;

  static final _id = RegExp(r'^[\x21-\x7e]{1,256}$');

  @override
  bool operator ==(Object other) =>
      other is ServerAssignedMessageId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// [message] as JSON: `{"to": <post endpoint>, "id": <id>}`.
JsonObject encodePostedMessage(PostedMessage message) => JsonObject.of({
  'to': encodePostEndpoint(message.to),
  'id': message.id.value,
});

/// [json] read back as the message [encodePostedMessage] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write.
PostedMessage decodePostedMessage(JsonValue json) => json.asObject().strictly(
  (r) => PostedMessage._(
    decodePostEndpoint(r.value('to')),
    parsedOrRefused(
      r.value('id'),
      ServerAssignedMessageId.parse,
      WantedValue.serverAssignedMessageId,
    ),
  ),
);
