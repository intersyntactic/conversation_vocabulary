/// Where posts into an event's conversation go, as its module vouches for
/// it, and its form in the logbook. One case for each way a post can be
/// kept to its conversation: by the web address it is sent to, by fields
/// its body must carry, or by the address a driver sends it to. No case
/// names a chat service; a module turns its service's ids into one of these.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, isInterchangeText;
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
import 'post_endpoint_case.dart';
import 'post_text.dart';

/// Where posts into an event's conversation go: a [WebPostEndpoint], sent
/// as a web request, or [PostsThroughDriverToAddress], sent by a driver
/// that speaks the service's own protocol.
sealed class PostEndpoint {
  const PostEndpoint();
}

/// Posts sent as web requests: [PostsUnderWebAddress] or
/// [PostsWithPinnedBodyFields].
sealed class WebPostEndpoint extends PostEndpoint {
  const WebPostEndpoint();

  /// The site this endpoint's posts are sent to.
  Origin get origin;
}

/// Posts go under [prefix], a web address that names the conversation, as
/// Teams' Bot Connector takes them: a post's request is confined to its
/// conversation by where it is sent.
final class PostsUnderWebAddress extends WebPostEndpoint {
  const PostsUnderWebAddress(this.prefix);

  final AddressPrefix prefix;

  /// [prefix]'s origin.
  @override
  Origin get origin => prefix.origin;

  @override
  bool operator ==(Object other) =>
      other is PostsUnderWebAddress && other.prefix == prefix;

  @override
  int get hashCode => prefix.hashCode;

  /// Whether a request to [path] on [to] is under [prefix].
  bool admitsAddress(Origin to, WebPath path) => prefix.covers(to, path);

  @override
  String toString() => 'PostsUnderWebAddress($prefix)';
}

/// Posts go to exactly [path] on [origin], as a JSON body of [pinned]'s
/// fields and the post's text, as services that take every post at one
/// address and name the conversation in the body do: Slack's
/// `chat.postMessage` pins `channel` and `thread_ts`. A service whose text
/// goes in a nested field gets no endpoint (see [PinnedBodyFields]).
///
/// No writer authors a request to one: the enforcer builds each from the
/// post's text alone, with [PinnedBodyFields.postBody], so the body can
/// hold nothing but the pins and the text.
final class PostsWithPinnedBodyFields extends WebPostEndpoint {
  const PostsWithPinnedBodyFields._(this.origin, this.path, this.pinned);

  /// Posts to [path] on [origin] whose body carries [pinned]; null when
  /// [path] has a query or is the origin's bare address, since a service
  /// may read a conversation from a query.
  static PostsWithPinnedBodyFields? at({
    required Origin origin,
    required WebPath path,
    required PinnedBodyFields pinned,
  }) => path == WebPath.root || path.value.contains('?')
      ? null
      : PostsWithPinnedBodyFields._(origin, path, pinned);

  @override
  final Origin origin;

  /// The one path a post is sent to, with no query.
  final WebPath path;

  /// The fields that name the conversation, and the field a post's text
  /// goes in.
  final PinnedBodyFields pinned;

  @override
  bool operator ==(Object other) =>
      other is PostsWithPinnedBodyFields &&
      other.origin == origin &&
      other.path == path &&
      other.pinned == pinned;

  @override
  int get hashCode => Object.hash(origin, path, pinned);

  @override
  String toString() => 'PostsWithPinnedBodyFields($origin, $path, $pinned)';
}

/// Posts go to [address], sent by a driver that speaks the service's own
/// protocol over a connection it holds, as a WhatsApp linked device does:
/// no web request is made, so there is no origin, path or redirect. The
/// driver alone reads [address] back into its service's own terms.
///
/// A post's writer draws only content, so it can't name an address. This
/// type does not confine a post by itself: anyone can construct one with
/// any address, as with the web cases. Confinement holds only if the
/// enforcer (1) checks that [address] is the trajectory's own address
/// before granting, since the module vouches for it, and (2) builds the
/// driver's `SendToAddress` itself, by `SendToAddress.answering` the
/// endpoint it granted, never from anything the writer or the module
/// handed it.
final class PostsThroughDriverToAddress extends PostEndpoint {
  const PostsThroughDriverToAddress(this.address);

  final AddressInExternalSystem address;

  @override
  bool operator ==(Object other) =>
      other is PostsThroughDriverToAddress && other.address == address;

  @override
  int get hashCode => address.hashCode;

  @override
  String toString() => 'PostsThroughDriverToAddress($address)';
}

/// The body fields that put a post in its conversation, its [pins], each
/// with the exact string it holds, such as Slack's
/// `{"channel": "C0123ABC", "thread_ts": "1700000000.000100"}`; and
/// [textField], the one field a post's text goes in.
///
/// A conversation whose text goes in a nested field, as WhatsApp Cloud's
/// `text.body` does, has none: a [BodyFieldName] names only a top-level
/// field, so its module emits no post endpoint for it.
///
/// The pins are read by [pinned] or [pins], never as a map: a map takes a
/// `String` key and answers null, and spreads into JSON with keys that
/// aren't strings, and neither fails until it runs.
final class PinnedBodyFields {
  const PinnedBodyFields._(this._pins, this.textField);

  /// A conversation a post can be sent to: [mustEqual], with the text in
  /// [textField]. Null when [mustEqual] is empty or pins [textField], or
  /// when a pinned value holds a lone surrogate or a noncharacter, which
  /// JSON can't carry.
  static PinnedBodyFields? pinning(
    Map<BodyFieldName, String> mustEqual, {
    required BodyFieldName textField,
  }) =>
      mustEqual.isEmpty ||
          mustEqual.containsKey(textField) ||
          !mustEqual.values.every(isInterchangeText)
      ? null
      : PinnedBodyFields._(Map.unmodifiable(mustEqual), textField);

  final Map<BodyFieldName, String> _pins;

  /// The string [name] is pinned to; null when it isn't pinned.
  String? pinned(BodyFieldName name) => _pins[name];

  /// Each pinned field's name and the string it holds.
  Iterable<(BodyFieldName, String)> get pins =>
      _pins.entries.map((e) => (e.key, e.value));

  /// The field a post's text goes in.
  final BodyFieldName textField;

  /// The body of a post carrying [text]: every pinned field and [text]
  /// under [textField], and nothing else.
  JsonObject postBody(PostText text) =>
      JsonObject.of({..._pinsAsJson, textField.value: text.value});

  /// The pins as the JSON both a post's body and the logbook carry.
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
JsonObject encodePostEndpoint(PostEndpoint endpoint) =>
    JsonObject.of(switch (endpoint) {
      PostsUnderWebAddress(:final prefix) => {
        'case': PostEndpointCase.underWebAddress.wire,
        'addressPrefix': encodeAddressPrefix(prefix),
      },
      PostsWithPinnedBodyFields() => {
        'case': PostEndpointCase.withPinnedBodyFields.wire,
        ...encodePinnedEndpointFields(endpoint),
      },
      PostsThroughDriverToAddress(:final address) => {
        'case': PostEndpointCase.throughDriverToAddress.wire,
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

/// [json] read back as the endpoint [encodePostEndpoint] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write: an unknown case, a field missing, extra or malformed.
PostEndpoint decodePostEndpoint(JsonValue json) => json.asObject().strictly(
  (r) => switch (parsedOrRefused(
    r.value('case'),
    PostEndpointCase.parse,
    WantedValue.postEndpointCase,
  )) {
    PostEndpointCase.underWebAddress => PostsUnderWebAddress(
      decodeAddressPrefix(r.value('addressPrefix')),
    ),
    PostEndpointCase.withPinnedBodyFields => readPinnedEndpoint(r),
    PostEndpointCase.throughDriverToAddress => PostsThroughDriverToAddress(
      parsedOrRefused(
        r.value('address'),
        AddressInExternalSystem.parse,
        WantedValue.addressInExternalSystem,
      ),
    ),
  },
);

/// [json] read back as the fields [encodePinnedBodyFields] wrote. A
/// [JsonFieldException] naming the path to the fault for anything else,
/// including a name outside [BodyFieldName]'s alphabet, an empty
/// `mustEqual`, a `textField` that is absent or null, or a `textField` that
/// is also pinned. A name in `mustEqual` is the sender's, so a refusal
/// names it by position: `mustEqual{2}`.
PinnedBodyFields decodePinnedBodyFields(JsonValue json) =>
    json.asObject().strictly((r) {
      final mustEqual = <BodyFieldName, String>{
        for (final (:where, :key, :value)
            in r.object('mustEqual').decodedFields((v) => v.asString()))
          BodyFieldName.parse(key) ?? refused(where, WantedValue.bodyFieldName):
              value,
      };
      final textField = parsedOrRefused(
        r.value('textField'),
        BodyFieldName.parse,
        WantedValue.bodyFieldName,
      );
      return PinnedBodyFields.pinning(mustEqual, textField: textField) ??
          refused(json.path, WantedValue.pinnedBodyFields);
    });
