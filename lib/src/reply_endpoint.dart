/// Where replies to an event go, as its module vouches for it, and its form
/// in the logbook. One case for each way a reply can be kept to its
/// conversation: by the web address it is sent to, by fields its body must
/// carry, or by the address a driver sends it to. No case names a chat
/// service; a module turns its service's ids into one of these.
library;

import 'package:checked_json/checked_json.dart' show JsonObject;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show
        AddressPrefix,
        Origin,
        WebPath,
        decodeAddressPrefix,
        encodeAddressPrefix;

import 'address_in_external_system.dart';
import 'body_field_name.dart';
import 'pinned_endpoint_fields.dart';
import 'refused.dart';
import 'reply_endpoint_case.dart';
import 'reply_text.dart';
import 'strict_object_reader.dart';

/// Where replies to an event go: a [WebReplyEndpoint], sent as a web
/// request, or [RepliesThroughDriverToAddress], sent by a driver that
/// speaks the service's own protocol.
sealed class ReplyEndpoint {
  const ReplyEndpoint();
}

/// Replies sent as web requests: [RepliesUnderWebAddress] or
/// [RepliesWithPinnedBodyFields].
sealed class WebReplyEndpoint extends ReplyEndpoint {
  const WebReplyEndpoint();

  /// The site this endpoint's replies are sent to.
  Origin get origin;
}

/// Replies go under [prefix], a web address that names the conversation, as
/// Teams' Bot Connector takes them: a reply's request is confined to its
/// conversation by where it is sent.
final class RepliesUnderWebAddress extends WebReplyEndpoint {
  const RepliesUnderWebAddress(this.prefix);

  final AddressPrefix prefix;

  /// [prefix]'s origin.
  @override
  Origin get origin => prefix.origin;

  @override
  bool operator ==(Object other) =>
      other is RepliesUnderWebAddress && other.prefix == prefix;

  @override
  int get hashCode => prefix.hashCode;

  /// Whether a request to [path] on [to] is under [prefix].
  bool admitsAddress(Origin to, WebPath path) => prefix.covers(to, path);

  @override
  String toString() => 'RepliesUnderWebAddress($prefix)';
}

/// Replies go to exactly [path] on [origin], as a JSON body of [pinned]'s
/// fields and the reply's text, as services that take every reply at one
/// address and name the conversation in the body do: Slack's
/// `chat.postMessage` pins `channel` and `thread_ts`. A service whose text
/// goes in a nested field gets no endpoint (see [PinnedBodyFields]).
///
/// No writer authors a request to one: the enforcer builds each from the
/// reply's text alone, with [PinnedBodyFields.replyBody], so the body can
/// hold nothing but the pins and the text.
final class RepliesWithPinnedBodyFields extends WebReplyEndpoint {
  const RepliesWithPinnedBodyFields._(this.origin, this.path, this.pinned);

  /// Replies to [path] on [origin] whose body carries [pinned]; null when
  /// [path] has a query or is the origin's bare address, since a service
  /// may read a conversation from a query.
  static RepliesWithPinnedBodyFields? at({
    required Origin origin,
    required WebPath path,
    required PinnedBodyFields pinned,
  }) => path == WebPath.root || path.value.contains('?')
      ? null
      : RepliesWithPinnedBodyFields._(origin, path, pinned);

  @override
  final Origin origin;

  /// The one path a reply is sent to, with no query.
  final WebPath path;

  /// The fields that name the conversation, and the field a reply's text
  /// goes in.
  final PinnedBodyFields pinned;

  @override
  bool operator ==(Object other) =>
      other is RepliesWithPinnedBodyFields &&
      other.origin == origin &&
      other.path == path &&
      other.pinned == pinned;

  @override
  int get hashCode => Object.hash(origin, path, pinned);

  @override
  String toString() => 'RepliesWithPinnedBodyFields($origin, $path, $pinned)';
}

/// Replies go to [address], sent by a driver that speaks the service's own
/// protocol over a connection it holds, as a WhatsApp linked device does:
/// no web request is made, so there is no origin, path or redirect. The
/// driver alone reads [address] back into its service's own terms.
///
/// A reply's writer draws only content, so it can't name an address. This
/// type does not confine a reply by itself: anyone can construct one with
/// any address, as with the web cases. Confinement holds only if the
/// enforcer (1) checks that [address] is the trajectory's own address
/// before granting, since the module vouches for it, and (2) builds the
/// driver's `SendToAddress` itself, by `SendToAddress.answering` the
/// endpoint it granted, never from anything the writer or the module
/// handed it.
final class RepliesThroughDriverToAddress extends ReplyEndpoint {
  const RepliesThroughDriverToAddress(this.address);

  final AddressInExternalSystem address;

  @override
  bool operator ==(Object other) =>
      other is RepliesThroughDriverToAddress && other.address == address;

  @override
  int get hashCode => address.hashCode;

  @override
  String toString() => 'RepliesThroughDriverToAddress($address)';
}

/// The body fields that put a reply in its conversation, its [pins], each
/// with the exact string it holds, such as Slack's
/// `{"channel": "C0123ABC", "thread_ts": "1700000000.000100"}`; and
/// [textField], the one field a reply's text goes in.
///
/// A conversation whose text goes in a nested field, as WhatsApp Cloud's
/// `text.body` does, has none: a [BodyFieldName] names only a top-level
/// field, so its module emits no reply endpoint for it.
///
/// The pins are read by [pinned] or [pins], never as a map: a map takes a
/// `String` key and answers null, and spreads into JSON with keys that
/// aren't strings, and neither fails until it runs.
final class PinnedBodyFields {
  const PinnedBodyFields._(this._pins, this.textField);

  /// A conversation a reply can be sent to: [mustEqual], with the text in
  /// [textField]. Null when [mustEqual] is empty or pins [textField].
  static PinnedBodyFields? pinning(
    Map<BodyFieldName, String> mustEqual, {
    required BodyFieldName textField,
  }) => mustEqual.isEmpty || mustEqual.containsKey(textField)
      ? null
      : PinnedBodyFields._(Map.unmodifiable(mustEqual), textField);

  final Map<BodyFieldName, String> _pins;

  /// The string [name] is pinned to; null when it isn't pinned.
  String? pinned(BodyFieldName name) => _pins[name];

  /// Each pinned field's name and the string it holds.
  Iterable<(BodyFieldName, String)> get pins =>
      _pins.entries.map((e) => (e.key, e.value));

  /// The field a reply's text goes in.
  final BodyFieldName textField;

  /// The body of a reply carrying [text]: every pinned field and [text]
  /// under [textField], and nothing else.
  JsonObject replyBody(ReplyText text) =>
      JsonObject.of({..._pinsAsJson, textField.value: text.value});

  /// The pins as the JSON both a reply's body and the logbook carry.
  Map<String, String> get _pinsAsJson => {
    for (final (name, value) in pins) name.value: value,
  };

  @override
  bool operator ==(Object other) =>
      other is PinnedBodyFields &&
      other.textField == textField &&
      other._pins.length == _pins.length &&
      pins.every((p) => other.pinned(p.$1) == p.$2);

  @override
  int get hashCode => Object.hash(Object.hashAllUnordered(pins), textField);

  /// The pinned names and [textField], never a pin's value: a value is any
  /// string, so printing it could put a control character in a log.
  @override
  String toString() =>
      'PinnedBodyFields(${_pins.keys.join(', ')}, text: $textField)';
}

/// [endpoint] as JSON:
///
///     {"case": "under-web-address", "addressPrefix": <address prefix>}
///     {"case": "with-pinned-body-fields", "origin": <origin>,
///      "path": <path>, "pinned": <pinned body fields>}
///     {"case": "through-driver-to-address", "address": <address>}
///
/// `<pinned body fields>` is as [encodePinnedBodyFields] writes it, and
/// `<address>` is an [AddressInExternalSystem]'s text.
///
/// `<address prefix>` and `<origin>` are as is_web_address_vocabulary's
/// `encodeAddressPrefix` and `encodeOrigin` write them.
JsonObject encodeReplyEndpoint(ReplyEndpoint endpoint) =>
    JsonObject.of(switch (endpoint) {
      RepliesUnderWebAddress(:final prefix) => {
        'case': ReplyEndpointCase.underWebAddress.wire,
        'addressPrefix': encodeAddressPrefix(prefix),
      },
      RepliesWithPinnedBodyFields() => {
        'case': ReplyEndpointCase.withPinnedBodyFields.wire,
        ...encodePinnedEndpointFields(endpoint),
      },
      RepliesThroughDriverToAddress(:final address) => {
        'case': ReplyEndpointCase.throughDriverToAddress.wire,
        'address': address.value,
      },
    });

/// [pinned] as JSON:
///
///     {"mustEqual": {<name>: <string>, ...}, "textField": <name>}
JsonObject encodePinnedBodyFields(PinnedBodyFields pinned) => JsonObject.of({
  'mustEqual': JsonObject.of(pinned._pinsAsJson),
  'textField': pinned.textField.value,
});

/// [json] read back as the endpoint [encodeReplyEndpoint] wrote. A
/// [FormatException] naming [field] for anything it doesn't write: an
/// unknown case, a field missing, extra or malformed.
ReplyEndpoint decodeReplyEndpoint(Object? json, String field) {
  final object = StrictObjectReader.of(json, field);
  switch (object.kind()) {
    case ReplyEndpointCase.underWebAddress:
      object.allowOnly(const {'case', 'addressPrefix'});
      return RepliesUnderWebAddress(
        object.decoded(
          'addressPrefix',
          decodeAddressPrefix,
          RefusalReason.notAnAddressPrefix,
        ),
      );
    case ReplyEndpointCase.withPinnedBodyFields:
      object.allowOnly(const {'case', 'origin', 'path', 'pinned'});
      return readPinnedEndpoint(object);
    case ReplyEndpointCase.throughDriverToAddress:
      object.allowOnly(const {'case', 'address'});
      return RepliesThroughDriverToAddress(
        object.parsed(
          'address',
          AddressInExternalSystem.parse,
          RefusalReason.notAnAddressInExternalSystem,
        ),
      );
  }
}

/// [json] read back as the fields [encodePinnedBodyFields] wrote. A
/// [FormatException] naming [field] for anything else, including a name
/// outside [BodyFieldName]'s alphabet, an empty `mustEqual`, a `textField`
/// that is absent or null, or a `textField` that is also pinned.
PinnedBodyFields decodePinnedBodyFields(Object? json, String field) {
  final object = StrictObjectReader.of(json, field);
  object.allowOnly(const {'mustEqual', 'textField'});
  final equal = StrictObjectReader.of(
    object.raw('mustEqual'),
    object.nested('mustEqual'),
  );
  // A dictionary: its keys are data, so a refusal here never names one.
  final mustEqual = <BodyFieldName, String>{
    for (final name in equal.keys)
      BodyFieldName.parse(name) ??
          equal.refuse(RefusalReason.notABodyFieldName): switch (equal.raw(
        name,
      )) {
        final String value => value,
        _ => equal.refuse(RefusalReason.holdsAValueNotAString),
      },
  };
  final textField = object.parsed(
    'textField',
    BodyFieldName.parse,
    RefusalReason.noTextField,
  );
  return PinnedBodyFields.pinning(mustEqual, textField: textField) ??
      object.refuse(RefusalReason.noValidPinnedFields);
}
