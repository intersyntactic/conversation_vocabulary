/// A reply a driver sends to an address, as the pieces it posts, and its
/// JSON: what a driver's socket takes in.
library;

import 'package:checked_json/checked_json.dart' show JsonObject;

import 'address_in_external_system.dart';
import 'granted_reply_key.dart';
import 'refused.dart';
import 'reply_endpoint.dart';
import 'reply_text.dart';
import 'strict_object_reader.dart';

/// [pieces], in order, for a driver to send to [address], each as a message
/// of its own, as the granted reply [key] names. Made only by [answering]
/// or [decodeSendToAddress], so there is always a piece and always a key.
/// [answering] takes its address from an endpoint; the decoder takes it
/// from the wire, so a driver trusts it only because the enforcer is the
/// only caller its socket accepts.
final class SendToAddress {
  const SendToAddress._(this.address, this.key, this.pieces);

  /// [pieces] sent to [to]'s address as the granted reply [key]; null when
  /// there are none, since a send of nothing would record a reply that
  /// never went out.
  static SendToAddress? answering(
    RepliesThroughDriverToAddress to,
    GrantedReplyKey key,
    List<ReplyText> pieces,
  ) => pieces.isEmpty
      ? null
      : SendToAddress._(to.address, key, List.unmodifiable(pieces));

  final AddressInExternalSystem address;

  /// Which granted reply this is, the same each time it is sent, so a
  /// driver that chooses message ids can derive them from it.
  final GrantedReplyKey key;

  /// The messages to send, in order; never empty.
  final List<ReplyText> pieces;

  @override
  bool operator ==(Object other) =>
      other is SendToAddress &&
      other.address == address &&
      other.key == key &&
      other.pieces.length == pieces.length &&
      Iterable<int>.generate(pieces.length)
          .every((i) => other.pieces[i] == pieces[i]);

  @override
  int get hashCode => Object.hash(address, key, Object.hashAll(pieces));

  @override
  String toString() => 'SendToAddress($address, $key, $pieces)';
}

/// [send] as JSON:
/// `{"address": <address>, "key": <key>, "pieces": [<text>, ...]}`.
JsonObject encodeSendToAddress(SendToAddress send) => JsonObject.of({
  'address': send.address.value,
  'key': send.key.value,
  'pieces': [for (final piece in send.pieces) encodeReplyText(piece)],
});

/// [json] read back as the send [encodeSendToAddress] wrote. A
/// [FormatException] naming [field] for anything it doesn't write: a field
/// missing or extra, a malformed address or key, no pieces, or a piece
/// that is blank or not a string.
SendToAddress decodeSendToAddress(Object? json, String field) {
  final object = StrictObjectReader.of(json, field)
    ..allowOnly(const {'address', 'key', 'pieces'});
  final address = object.parsed(
    'address',
    AddressInExternalSystem.parse,
    RefusalReason.notAnAddressInExternalSystem,
  );
  final key = object.parsed(
    'key',
    GrantedReplyKey.parse,
    RefusalReason.notAGrantedReplyKey,
  );
  final at = object.nested('pieces');
  final pieces = switch (object.raw('pieces')) {
    final List<Object?> list when list.isNotEmpty => [
      for (final (i, piece) in list.indexed) decodeReplyText(piece, '$at[$i]'),
    ],
    _ => refused(at, RefusalReason.notOneOrMoreReplyTexts),
  };
  return SendToAddress._(address, key, List.unmodifiable(pieces));
}
