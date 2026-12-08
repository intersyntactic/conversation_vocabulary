/// The id of a message a reply posted, so the logbook records exactly what
/// was posted, and its form there. One case for each case of
/// `ReplyEndpoint`: a reply to an endpoint of one kind posts a message
/// named the matching way.
library;

import 'package:checked_json/checked_json.dart' show JsonObject;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, WebPath, decodeAddressPrefix, encodeAddressPrefix;

import 'address_in_external_system.dart';
import 'pinned_endpoint_fields.dart';
import 'refused.dart';
import 'reply_endpoint.dart';
import 'reply_endpoint_case.dart';
import 'source_message_id.dart';
import 'strict_object_reader.dart';

/// A message a reply posted: [PostedUnderWebAddress],
/// [PostedWithPinnedBodyFields] or [PostedThroughDriverToAddress].
sealed class PostedMessage {
  const PostedMessage();
}

/// A message posted under [prefix], the conversation's web address, which
/// that web address's server named [id]. Made only by [answering] or
/// [decodePostedMessage], so its conversation is the endpoint's.
final class PostedUnderWebAddress extends PostedMessage {
  const PostedUnderWebAddress._(this.prefix, this.id);

  /// The message a reply to [to] posted, which the server named [id].
  PostedUnderWebAddress.answering(
    RepliesUnderWebAddress to,
    ServerAssignedMessageId id,
  ) : this._(to.prefix, id);

  final AddressPrefix prefix;

  final ServerAssignedMessageId id;

  @override
  bool operator ==(Object other) =>
      other is PostedUnderWebAddress &&
      other.prefix == prefix &&
      other.id == id;

  @override
  int get hashCode => Object.hash(prefix, id);

  @override
  String toString() => 'PostedUnderWebAddress($prefix, $id)';
}

/// A message posted to [endpoint], the origin, path and pinned fields it
/// was sent with, which the service named [id], such as a Slack message's
/// `ts` or a WhatsApp message's `wamid.…`. The module that sent it reads
/// [id] back into its own type. Made only by [answering] or
/// [decodePostedMessage], so its conversation is the endpoint's.
final class PostedWithPinnedBodyFields extends PostedMessage {
  const PostedWithPinnedBodyFields._(this.endpoint, this.id);

  /// The message a reply to [to] posted, which the service named [id].
  PostedWithPinnedBodyFields.answering(
    RepliesWithPinnedBodyFields to,
    ServerAssignedMessageId id,
  ) : this._(to, id);

  /// Where the message was posted: the whole endpoint, since a path can
  /// name the account that posted, as WhatsApp's sending number does.
  final RepliesWithPinnedBodyFields endpoint;

  final ServerAssignedMessageId id;

  @override
  bool operator ==(Object other) =>
      other is PostedWithPinnedBodyFields &&
      other.endpoint == endpoint &&
      other.id == id;

  @override
  int get hashCode => Object.hash(endpoint, id);

  @override
  String toString() => 'PostedWithPinnedBodyFields($endpoint, $id)';
}

/// A message a driver posted to [address], which its service knows as [id],
/// such as a WhatsApp message id. The id is a [SourceMessageId], not a
/// [ServerAssignedMessageId], because a sender may choose it, as a WhatsApp
/// linked device does. Made only by [answering] or [decodePostedMessage], so
/// its conversation is the endpoint's.
final class PostedThroughDriverToAddress extends PostedMessage {
  const PostedThroughDriverToAddress._(this.address, this.id);

  /// The message a reply to [to] posted, which its service knows as [id].
  PostedThroughDriverToAddress.answering(
    RepliesThroughDriverToAddress to,
    SourceMessageId id,
  ) : this._(to.address, id);

  final AddressInExternalSystem address;

  final SourceMessageId id;

  @override
  bool operator ==(Object other) =>
      other is PostedThroughDriverToAddress &&
      other.address == address &&
      other.id == id;

  @override
  int get hashCode => Object.hash(address, id);

  @override
  String toString() => 'PostedThroughDriverToAddress($address, $id)';
}

/// The path that edits the message a post to [postedTo] created, which the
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

/// [message] as JSON:
///
///     {"case": "under-web-address", "addressPrefix": <address prefix>,
///      "id": <id>}
///     {"case": "with-pinned-body-fields", "origin": <origin>,
///      "path": <path>, "pinned": <pinned body fields>, "id": <id>}
///     {"case": "through-driver-to-address", "address": <address>,
///      "id": <id>}
///
/// Each case is named as the `ReplyEndpoint` case it answers is, and
/// carries its endpoint's fields as [encodeReplyEndpoint] writes them.
JsonObject encodePostedMessage(PostedMessage message) =>
    JsonObject.of(switch (message) {
      PostedUnderWebAddress(:final prefix, :final id) => {
        'case': ReplyEndpointCase.underWebAddress.wire,
        'addressPrefix': encodeAddressPrefix(prefix),
        'id': id.value,
      },
      PostedWithPinnedBodyFields(:final endpoint, :final id) => {
        'case': ReplyEndpointCase.withPinnedBodyFields.wire,
        ...encodePinnedEndpointFields(endpoint),
        'id': id.value,
      },
      PostedThroughDriverToAddress(:final address, :final id) => {
        'case': ReplyEndpointCase.throughDriverToAddress.wire,
        'address': address.value,
        'id': id.value,
      },
    });

/// [json] read back as the message [encodePostedMessage] wrote. A
/// [FormatException] naming [field] for anything it doesn't write: an
/// unknown case, a field missing, extra or malformed.
PostedMessage decodePostedMessage(Object? json, String field) {
  final object = StrictObjectReader.of(json, field);
  switch (object.kind()) {
    case ReplyEndpointCase.underWebAddress:
      object.allowOnly(const {'case', 'addressPrefix', 'id'});
      return PostedUnderWebAddress._(
        object.decoded(
          'addressPrefix',
          decodeAddressPrefix,
          RefusalReason.notAnAddressPrefix,
        ),
        object.parsed(
          'id',
          ServerAssignedMessageId.parse,
          RefusalReason.notAMessageId,
        ),
      );
    case ReplyEndpointCase.withPinnedBodyFields:
      object.allowOnly(const {'case', 'origin', 'path', 'pinned', 'id'});
      return PostedWithPinnedBodyFields._(
        readPinnedEndpoint(object),
        object.parsed(
          'id',
          ServerAssignedMessageId.parse,
          RefusalReason.notAMessageId,
        ),
      );
    case ReplyEndpointCase.throughDriverToAddress:
      object.allowOnly(const {'case', 'address', 'id'});
      return PostedThroughDriverToAddress._(
        object.parsed(
          'address',
          AddressInExternalSystem.parse,
          RefusalReason.notAnAddressInExternalSystem,
        ),
        object.parsed('id', SourceMessageId.parse, RefusalReason.notAMessageId),
      );
  }
}
