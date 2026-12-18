/// Where posts into an event's conversation go, as its relay vouches for
/// it, and its form in the logbook: the platform and the values the
/// conversation pins.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, isInterchangeText;

import 'address_in_external_system.dart';
import 'refused.dart';
import 'shape_names.dart';

/// Where posts into a conversation go: its [platform] and the values the
/// conversation pins, such as Slack's `channel` and `thread_ts` or Teams'
/// `serviceUrl` and `conversation`.
///
/// It says where, never how: which of the platform's shapes a post takes is
/// each agency's choice, named in its rules. The values come only from the
/// relay's vouched admission, recorded when the trajectory starts; a drawing
/// program never supplies them, so it can't aim a post at another
/// conversation. `GrantToPost.of` checks them against the shape before
/// anything is sent: the same platform, and exactly the shape's pins.
final class PostEndpoint {
  PostEndpoint._(this.platform, Map<PinName, String> pins)
    : _pins = Map.unmodifiable(pins);

  /// Posts to [platform] with [pins]; null when there are none, or a value
  /// holds text JSON can't carry.
  static PostEndpoint? of(AddressSource platform, Map<PinName, String> pins) =>
      pins.isEmpty || !pins.values.every(isInterchangeText)
      ? null
      : PostEndpoint._(platform, pins);

  final AddressSource platform;

  final Map<PinName, String> _pins;

  /// The value pinned at [name]; null when it isn't pinned.
  String? pinned(PinName name) => _pins[name];

  /// Each pinned name and its value.
  Iterable<(PinName, String)> get pins =>
      _pins.entries.map((e) => (e.key, e.value));

  /// The pins as a map, for [PostShape.admitsPins].
  Map<PinName, String> get pinMap => _pins;

  @override
  bool operator ==(Object other) =>
      other is PostEndpoint &&
      other.platform == platform &&
      other._pins.length == _pins.length &&
      pins.every((p) => other.pinned(p.$1) == p.$2);

  @override
  int get hashCode => Object.hash(platform, Object.hashAllUnordered(pins));

  /// The platform and the pinned names, never a pinned value: a value is
  /// any string, so printing it could put a control character in a log.
  @override
  String toString() =>
      'PostEndpoint(${platform.prefix}, ${_pins.keys.join(', ')})';
}

/// [endpoint] as JSON:
/// `{"platform": <address source>, "pinned": {<name>: <string>, ...}}`.
JsonObject encodePostEndpoint(PostEndpoint endpoint) => JsonObject.of({
  'platform': endpoint.platform.prefix,
  'pinned': {for (final (name, value) in endpoint.pins) name.value: value},
});

/// [json] read back as the endpoint [encodePostEndpoint] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write, or for no pins. A pinned name is the sender's, so a
/// refusal names it by position: `pinned{2}`.
PostEndpoint decodePostEndpoint(JsonValue json) => json.asObject().strictly((
  r,
) {
  final pinned = r.value('pinned');
  return PostEndpoint.of(
        parsedOrRefused(
          r.value('platform'),
          AddressSource.parse,
          WantedValue.addressSource,
        ),
        {
          for (final (:where, :key, :value) in pinned.asObject().decodedFields(
            (v) => v.asString(),
          ))
            PinName.parse(key) ?? refused(where, WantedValue.pinName): value,
        },
      ) ??
      refused(pinned.path, WantedValue.oneOrMorePins);
});
