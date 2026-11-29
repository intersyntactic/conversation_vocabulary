/// A reply a driver sends to an address, as the pieces it posts, and its
/// JSON: what a driver's socket takes in.
library;

import 'package:checked_json/checked_json.dart' show JsonObject;

import 'address_in_external_system.dart';
import 'reply_endpoint.dart';
import 'reply_text.dart';
import 'strict_object_reader.dart';

/// [pieces], in order, for a driver to send to [address], each as a message
/// of its own. Made only by [answering] or [decodeSendToAddress], so there
/// is always a piece. [answering] takes its address from an endpoint; the
/// decoder takes it from the wire, so a driver trusts it only because the
/// enforcer is the only caller its socket accepts.
final class SendToAddress {
  const SendToAddress._(this.address, this.pieces);

  /// [pieces] sent to [to]'s address; null when there are none, since a
  /// send of nothing would record a reply that never went out.
  static SendToAddress? answering(
    RepliesThroughDriverToAddress to,
    List<ReplyText> pieces,
  ) => pieces.isEmpty
      ? null
      : SendToAddress._(to.address, List.unmodifiable(pieces));

  final AddressInExternalSystem address;

  /// The messages to send, in order; never empty.
  final List<ReplyText> pieces;

  @override
  bool operator ==(Object other) =>
      other is SendToAddress &&
      other.address == address &&
      other.pieces.length == pieces.length &&
      Iterable<int>.generate(pieces.length)
          .every((i) => other.pieces[i] == pieces[i]);

  @override
  int get hashCode => Object.hash(address, Object.hashAll(pieces));

  @override
  String toString() => 'SendToAddress($address, $pieces)';
}

/// [send] as JSON: `{"address": <address>, "pieces": [<text>, ...]}`.
JsonObject encodeSendToAddress(SendToAddress send) => JsonObject.of({
  'address': send.address.value,
  'pieces': [for (final piece in send.pieces) encodeReplyText(piece)],
});

/// [json] read back as the send [encodeSendToAddress] wrote. A
/// [FormatException] naming [field] for anything it doesn't write: a field
/// missing or extra, a malformed address, no pieces, or a piece that is
/// blank or not a string.
SendToAddress decodeSendToAddress(Object? json, String field) {
  final object = StrictObjectReader.of(json, field)
    ..allowOnly(const {'address', 'pieces'});
  final address = object.parsed(
    'address',
    AddressInExternalSystem.parse,
    'an address in an external system',
  );
  final at = object.nested('pieces');
  final pieces = switch (object.raw('pieces')) {
    final List<Object?> list when list.isNotEmpty => [
      for (final (i, piece) in list.indexed) decodeReplyText(piece, '$at[$i]'),
    ],
    _ => object.refuse('`pieces` is not a list of one or more texts'),
  };
  return SendToAddress._(address, List.unmodifiable(pieces));
}
