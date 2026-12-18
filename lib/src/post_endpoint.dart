/// Where posts into an event's conversation go, as its relay vouches for
/// it, and its form in the logbook: a signed-off post shape and the values
/// the conversation pins. No case names a chat service; a relay turns its
/// service's ids into pinned values.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;

import 'post_shape.dart';
import 'refused.dart';
import 'shape_names.dart';

/// Posts of [shape], filled in with the conversation's pinned values, such
/// as Slack's `channel` and `thread_ts` or Teams' `serviceUrl` and
/// `conversation`.
///
/// The values come only from the relay's vouched admission, recorded when
/// the trajectory starts; a drawing program never supplies them, so it
/// can't aim a post at another conversation.
///
/// Made by [of], which checks the values against the shape, or read back
/// by [decodePostEndpoint], which can't, since the logbook holds the
/// shape's id and not the shape: `GrantToPost.of` checks them again with
/// the shape before anything is sent.
final class PostEndpoint {
  PostEndpoint._(this.shape, Map<PinName, String> pins)
    : _pins = Map.unmodifiable(pins);

  /// Posts of [shape] with [pins]; null unless [PostShape.admitsPins]
  /// admits them.
  static PostEndpoint? of(PostShape shape, Map<PinName, String> pins) =>
      shape.admitsPins(pins) ? PostEndpoint._(shape.id, pins) : null;

  /// The signed-off shape these posts take.
  final PostShapeId shape;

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
      other.shape == shape &&
      other._pins.length == _pins.length &&
      pins.every((p) => other.pinned(p.$1) == p.$2);

  @override
  int get hashCode => Object.hash(shape, Object.hashAllUnordered(pins));

  /// The shape and the pinned names, never a pinned value: a value is any
  /// string, so printing it could put a control character in a log.
  @override
  String toString() => 'PostEndpoint(${shape.hex}, ${_pins.keys.join(', ')})';
}

/// [endpoint] as JSON: `{"shape": <shape id>, "pinned": {<name>: <string>}}`.
JsonObject encodePostEndpoint(PostEndpoint endpoint) => JsonObject.of({
  'shape': endpoint.shape.hex,
  'pinned': {for (final (name, value) in endpoint.pins) name.value: value},
});

/// [json] read back as the endpoint [encodePostEndpoint] wrote. A
/// [JsonFieldException] naming the path to the fault for anything it
/// doesn't write. A pinned name is the sender's, so a refusal names it by
/// position: `pinned{2}`.
PostEndpoint decodePostEndpoint(JsonValue json) => json.asObject().strictly(
  (r) => PostEndpoint._(
    parsedOrRefused(
      r.value('shape'),
      PostShapeId.parse,
      WantedValue.postShapeId,
    ),
    {
      for (final (:where, :key, :value)
          in r.object('pinned').decodedFields((v) => v.asString()))
        PinName.parse(key) ?? refused(where, WantedValue.pinName): value,
    },
  ),
);
