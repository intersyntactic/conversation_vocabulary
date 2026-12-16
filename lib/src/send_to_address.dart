/// A post a driver sends to an address, as the pieces it posts, and its
/// JSON: what a driver's socket takes in.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonList, JsonObject, JsonValue;

import 'address_in_external_system.dart';
import 'grant_to_post_key.dart';
import 'refused.dart';
import 'post_endpoint.dart';
import 'post_text.dart';

/// [pieces], in order, for a driver to send to [address], each as a message
/// of its own, as the granted post [key] names. Made only by [answering]
/// or [decodeSendToAddress], so there is always a piece and always a key.
/// [answering] takes its address from an endpoint; the decoder takes it
/// from the wire, so a driver trusts it only because the enforcer is the
/// only caller its socket accepts.
final class SendToAddress {
  const SendToAddress._(this.address, this.key, this.pieces);

  /// [pieces] sent to [to]'s address as the granted post [key]; null when
  /// there are none, since a send of nothing would record a post that
  /// never went out.
  static SendToAddress? answering(
    PostsThroughDriverToAddress to,
    GrantToPostKey key,
    List<PostText> pieces,
  ) => pieces.isEmpty
      ? null
      : SendToAddress._(to.address, key, List.unmodifiable(pieces));

  final AddressInExternalSystem address;

  /// Which granted post this is, the same each time it is sent, so a
  /// driver that chooses message ids can derive them from it.
  final GrantToPostKey key;

  /// The messages to send, in order; never empty.
  final List<PostText> pieces;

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
  'pieces': [for (final piece in send.pieces) encodePostText(piece)],
});

/// [json] read back as the send [encodeSendToAddress] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write: a field missing or extra, a malformed address or key, no
/// pieces, or a piece that is blank or not a string.
SendToAddress decodeSendToAddress(JsonValue json) =>
    json.asObject().strictly((r) {
      final address = parsedOrRefused(
        r.value('address'),
        AddressInExternalSystem.parse,
        WantedValue.addressInExternalSystem,
      );
      final key = parsedOrRefused(
        r.value('key'),
        GrantToPostKey.parse,
        WantedValue.grantToPostKey,
      );
      final pieces = r.value('pieces');
      if (pieces is! JsonList || pieces.isEmpty) {
        refused(pieces.path, WantedValue.oneOrMorePostTexts);
      }
      return SendToAddress._(
        address,
        key,
        List.unmodifiable([for (final piece in pieces) decodePostText(piece)]),
      );
    });
