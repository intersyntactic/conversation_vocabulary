/// The parts of a message our side writes for a connector: what is fixed,
/// what the conversation pins, and the named places the connector's
/// contents go in, with their JSON.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'refused.dart';
import 'shape_names.dart';

/// What one key of an [ObjectPart] holds: a [PostPart], or one that some
/// messages leave out, key and all.
sealed class PostField {
  const PostField();
}

/// A part that is in every message.
sealed class PostPart extends PostField {
  const PostPart();
}

/// Exactly [value], such as WhatsApp's `"messaging_product": "whatsapp"`,
/// `"preview_url": false`, or the field that says what kind of message this
/// is, which whoever signs a shape makes one of these and never a place.
final class FixedPart extends PostPart {
  const FixedPart(this.value);

  final JsonValue value;
}

/// The string the conversation pins at [name].
final class PinnedPart extends PostPart {
  const PinnedPart(this.name);

  final PinName name;
}

/// The posting trajectory's id in hex, such as the data of Teams' button
/// that closes it.
final class TrajectoryPart extends PostPart {
  const TrajectoryPart();
}

/// An object with [fields]' keys and no others.
final class ObjectPart extends PostPart {
  ObjectPart._(Map<String, PostField> fields)
    : fields = Map.unmodifiable(fields);

  /// Null when a key holds text JSON can't carry.
  static ObjectPart? of(Map<String, PostField> fields) =>
      fields.keys.every(isInterchangeText) ? ObjectPart._(fields) : null;

  final Map<String, PostField> fields;
}

/// A list of exactly [items], in order, such as a Teams message's one
/// attachment.
final class ListPart extends PostPart {
  ListPart(Iterable<PostPart> items) : items = List.unmodifiable(items);

  final List<PostPart> items;
}

/// What a connector may put in a place.
enum PlaceTakes {
  /// Any JSON, such as the blocks of a card. Nothing checks it. It can hold
  /// an image, whose address the platform or a reader's app fetches, so a
  /// connector's fault could carry a reply's text out in one. Use [text]
  /// where the platform lets a post be one.
  json('json'),

  /// A string and nothing else, such as Slack's `text`. What the platform
  /// reads in it (a mention, a link) is the connector's to escape.
  text('text');

  const PlaceTakes(this.wire);

  /// What a place takes, as a shape's JSON writes it.
  final String wire;

  /// The value whose [wire] is [s]; null unless one is.
  static PlaceTakes? parse(String s) {
    for (final takes in values) {
      if (takes.wire == s) return takes;
    }
    return null;
  }
}

/// A place the connector fills in every message, under [name].
final class PlacePart extends PostPart {
  const PlacePart(this.name, this.takes);

  final PlaceName name;
  final PlaceTakes takes;
}

/// A place the connector may leave empty: its key is then not in the
/// message.
final class PlaceThatMayBeLeftOut extends PostField {
  const PlaceThatMayBeLeftOut(this.place);

  final PlacePart place;
}

/// [part] in a post's last message, and no key at all in the others, such
/// as Teams' menu that closes the trajectory. Our side knows which message
/// is last, so a connector neither asks for it nor fills it in.
final class OnLastMessageOnly extends PostField {
  const OnLastMessageOnly(this.part);

  final PostPart part;
}

/// What a connector drew for one message: what goes in each place, by the
/// place's name. It is never a message, so it can name no address,
/// conversation, setting or kind of message.
final class MessageContents {
  MessageContents(Map<PlaceName, JsonValue> places)
    : places = Map.unmodifiable(places);

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault, a place by its position, for anything else.
  factory MessageContents.fromJson(JsonValue json) => MessageContents({
    for (final (:where, :key, :value) in json.asObject().decodedFields(
      (value) => value,
    ))
      PlaceName.parse(key) ?? refused(where, WantedValue.placeName): value,
  });

  final Map<PlaceName, JsonValue> places;

  /// These contents as JSON: `{<place name>: <what goes there>, ...}`. A
  /// [JsonFieldException] when together they are more than checked_json
  /// holds.
  JsonObject toJson() => JsonObject.of({
    for (final MapEntry(:key, :value) in places.entries)
      key.value: value.toJson(),
  });

  @override
  bool operator ==(Object other) =>
      other is MessageContents && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;

  /// The places filled, never what is in them.
  @override
  String toString() => 'MessageContents(${places.keys.join(', ')})';
}

/// The message [body] is once each pin is [pinned]'s value, each
/// trajectory's id is [trajectory]'s, and each place holds what [contents]
/// gives it. Each goes in as the value of the key it is written under, so
/// it can't add, replace or remove another.
///
/// Null when a pin is missing; when [contents] leave out a place that must
/// be filled, name one this message doesn't have, or put anything but a
/// string in one that takes text; or when the message is more than
/// checked_json holds.
JsonObject? writeMessage(
  ObjectPart body, {
  required String? Function(PinName) pinned,
  required TrajectoryId trajectory,
  required MessageContents contents,
  required bool isLast,
}) {
  final filled = <PlaceName>{};

  /// What [part] holds, as a one-field record so a JSON null is told apart
  /// from nothing to write.
  ({Object? json})? write(PostPart part) {
    switch (part) {
      case FixedPart(:final value):
        return (json: value.toJson());
      case PinnedPart(:final name):
        final value = pinned(name);
        return value == null ? null : (json: value);
      case TrajectoryPart():
        return (json: trajectory.hex);
      case ListPart(:final items):
        final written = <Object?>[];
        for (final item in items) {
          final value = write(item);
          if (value == null) return null;
          written.add(value.json);
        }
        return (json: written);
      case PlacePart(:final name, :final takes):
        final value = contents.places[name];
        if (value == null ||
            (takes == PlaceTakes.text && value is! JsonString)) {
          return null;
        }
        filled.add(name);
        return (json: value.toJson());
      case ObjectPart(:final fields):
        final written = <String, Object?>{};
        for (final MapEntry(:key, value: field) in fields.entries) {
          final part = switch (field) {
            final PostPart part => part,
            PlaceThatMayBeLeftOut(:final place) =>
              contents.places.containsKey(place.name) ? place : null,
            OnLastMessageOnly(:final part) => isLast ? part : null,
          };
          if (part == null) continue;
          final value = write(part);
          if (value == null) return null;
          written[key] = value.json;
        }
        return (json: written);
    }
  }

  final written = write(body);
  if (written == null || filled.length != contents.places.length) return null;
  try {
    return JsonObject.parse(written.json);
  } on JsonFieldException {
    return null; // deeper or larger than checked_json holds
  }
}

/// Every part [field] holds, itself first, through objects and lists.
Iterable<PostPart> partsIn(PostField field) sync* {
  final part = switch (field) {
    final PostPart part => part,
    PlaceThatMayBeLeftOut(:final place) => place,
    OnLastMessageOnly(:final part) => part,
  };
  yield part;
  switch (part) {
    case ObjectPart(:final fields):
      for (final field in fields.values) {
        yield* partsIn(field);
      }
    case ListPart(:final items):
      for (final item in items) {
        yield* partsIn(item);
      }
    case FixedPart() || PinnedPart() || TrajectoryPart() || PlacePart():
      break;
  }
}

/// [json] read back as the [ObjectPart] [encodeField] wrote.
ObjectPart decodeMessageBody(JsonValue json) => switch (_decodeField(json)) {
  final ObjectPart body => body,
  FixedPart() ||
  PinnedPart() ||
  TrajectoryPart() ||
  ListPart() ||
  PlacePart() ||
  PlaceThatMayBeLeftOut() ||
  OnLastMessageOnly() => refused(json.path, WantedValue.messageBody),
};

PostPart _decodePart(JsonValue json) => switch (_decodeField(json)) {
  final PostPart part => part,
  PlaceThatMayBeLeftOut() ||
  OnLastMessageOnly() => refused(json.path, WantedValue.partAlwaysThere),
};

PostField _decodeField(JsonValue json) {
  final field = json.asObject();
  if (field.length != 1) refused(json.path, WantedValue.messagePart);
  return field.strictly((r) {
    if (r.has('fixed')) return FixedPart(r.value('fixed'));
    if (r.has('pinned')) {
      return PinnedPart(
        parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
      );
    }
    if (r.has('trajectory')) {
      final trajectory = r.object('trajectory');
      if (trajectory.isNotEmpty) {
        refused(trajectory.path, WantedValue.messagePart);
      }
      return const TrajectoryPart();
    }
    if (r.has('object')) {
      final object = r.value('object');
      return ObjectPart.of({
            for (final (:key, :value, where: _)
                in object.asObject().decodedFields(_decodeField))
              key: value,
          }) ??
          refused(object.path, WantedValue.messagePart);
    }
    if (r.has('list')) {
      return ListPart([
        for (final item in r.value('list').asList()) _decodePart(item),
      ]);
    }
    if (r.has('place')) {
      return r.object('place').strictly((p) {
        final place = PlacePart(
          parsedOrRefused(
            p.value('name'),
            PlaceName.parse,
            WantedValue.placeName,
          ),
          parsedOrRefused(
            p.value('takes'),
            PlaceTakes.parse,
            WantedValue.placeTakes,
          ),
        );
        return p.boolean('mayBeLeftOut') ? PlaceThatMayBeLeftOut(place) : place;
      });
    }
    if (r.has('onLastMessageOnly')) {
      return OnLastMessageOnly(_decodePart(r.value('onLastMessageOnly')));
    }
    refused(json.path, WantedValue.messagePart);
  });
}

/// [field] as a shape's JSON writes it: an object with one field.
Map<String, Object?> encodeField(PostField field) => switch (field) {
  FixedPart(:final value) => {'fixed': value.toJson()},
  PinnedPart(:final name) => {'pinned': name.value},
  TrajectoryPart() => {'trajectory': <String, Object?>{}},
  ObjectPart(:final fields) => {
    'object': {
      for (final MapEntry(:key, :value) in fields.entries)
        key: encodeField(value),
    },
  },
  ListPart(:final items) => {
    'list': [for (final item in items) encodeField(item)],
  },
  PlacePart() => _encodePlace(field, mayBeLeftOut: false),
  PlaceThatMayBeLeftOut(:final place) => _encodePlace(
    place,
    mayBeLeftOut: true,
  ),
  OnLastMessageOnly(:final part) => {'onLastMessageOnly': encodeField(part)},
};

Map<String, Object?> _encodePlace(
  PlacePart place, {
  required bool mayBeLeftOut,
}) => {
  'place': {
    'name': place.name.value,
    'takes': place.takes.wire,
    'mayBeLeftOut': mayBeLeftOut,
  },
};
