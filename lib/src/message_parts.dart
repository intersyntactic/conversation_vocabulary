/// The parts of a message our side writes: what is fixed, what the
/// conversation pins, and what only one kind of message has, such as the
/// places a connector fills in a post, with their JSON.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'card_body_node.dart' show decodeEscapeTable;
import 'escape_table.dart';
import 'refused.dart';
import 'shape_names.dart';

/// The kind of message a part may be in. A part only one kind has is a
/// [MessagePart] of that kind alone, so no other kind's shape can hold it.
sealed class MessageKind {}

/// An agent's post, and live text: what a connector fills has a place here.
abstract final class InAPost extends MessageKind {}

/// A notice that something was refused: our side's words, and no place for
/// anyone else's.
abstract final class InANotice extends MessageKind {}

/// What one key of an [ObjectPart] holds: a [MessagePart], or one that some
/// messages leave out, key and all.
sealed class MessageField<K extends MessageKind> {
  const MessageField();

  /// The part here, in a message that has one.
  MessagePart<K> get whenThere;
}

/// A part that is in every message.
sealed class MessagePart<K extends MessageKind> extends MessageField<K> {
  const MessagePart();

  @override
  MessagePart<K> get whenThere => this;
}

/// Exactly [value], such as WhatsApp's `"messaging_product": "whatsapp"`,
/// `"preview_url": false`, or the field that says what kind of message this
/// is, which whoever signs a shape makes one of these and never a place.
final class FixedPart<K extends MessageKind> extends MessagePart<K> {
  const FixedPart(this.value);

  final JsonValue value;
}

/// The string the conversation pins at [name].
final class PinnedPart<K extends MessageKind> extends MessagePart<K> {
  const PinnedPart(this.name);

  final PinName name;
}

/// The posting trajectory's id in hex, such as the data of Teams' button
/// that closes it.
final class TrajectoryPart<K extends MessageKind> extends MessagePart<K> {
  const TrajectoryPart();
}

/// An object with [fields]' keys and no others.
final class ObjectPart<K extends MessageKind> extends MessagePart<K> {
  ObjectPart._(Map<String, MessageField<K>> fields)
    : fields = Map.unmodifiable(fields);

  /// Null when a key holds text JSON can't carry.
  static ObjectPart<K>? of<K extends MessageKind>(
    Map<String, MessageField<K>> fields,
  ) => fields.keys.every(isInterchangeText) ? ObjectPart._(fields) : null;

  final Map<String, MessageField<K>> fields;
}

/// A list of exactly [items], in order, such as a Teams message's one
/// attachment.
final class ListPart<K extends MessageKind> extends MessagePart<K> {
  ListPart(Iterable<MessagePart<K>> items) : items = List.unmodifiable(items);

  final List<MessagePart<K>> items;
}

/// The whole sentence a notice says, in the flight director's words, escaped
/// by [escape] so the platform reads none of it as markup, and at most
/// [maxLength] UTF-16 code units once escaped, since a longer one would be
/// refused by the platform and nobody told.
final class SentencePart extends MessagePart<InANotice> {
  const SentencePart._(this.escape, this.maxLength);

  /// Null when [maxLength] is below 1, or [escape] holds text JSON can't
  /// carry.
  static SentencePart? of(EscapeTable escape, {required int maxLength}) =>
      maxLength < 1 ||
          !escape.replacements.every(
            (r) => isInterchangeText(r.$1) && isInterchangeText(r.$2),
          )
      ? null
      : SentencePart._(escape, maxLength);

  final EscapeTable escape;
  final int maxLength;

  /// [sentence] as this part writes it; null when it is too long.
  String? written(String sentence) {
    final escaped = escape.escape(sentence);
    return escaped.length > maxLength ? null : escaped;
  }
}

/// Whether the refusal a notice tells of ends the agent's turn: [ends] when
/// it does and [goesOn] when it doesn't, for an app that must know, such as
/// one still showing live text. The platform's own words, so the shape gives
/// them.
final class WhetherTurnEndsPart extends MessagePart<InANotice> {
  const WhetherTurnEndsPart._(this.ends, this.goesOn);

  /// Null when [ends] and [goesOn] are the same, which would tell an app
  /// nothing.
  static WhetherTurnEndsPart? of({
    required JsonValue ends,
    required JsonValue goesOn,
  }) => ends == goesOn ? null : WhetherTurnEndsPart._(ends, goesOn);

  final JsonValue ends;
  final JsonValue goesOn;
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
final class PlacePart extends MessagePart<InAPost> {
  const PlacePart(this.name, this.takes);

  final PlaceName name;
  final PlaceTakes takes;
}

/// A place the connector may leave empty: its key is then not in the
/// message.
final class PlaceThatMayBeLeftOut extends MessageField<InAPost> {
  const PlaceThatMayBeLeftOut(this.place);

  final PlacePart place;

  @override
  MessagePart<InAPost> get whenThere => place;
}

/// [part] in a post's last message, and no key at all in the others, such
/// as Teams' menu that closes the trajectory. Our side knows which message
/// is last, so a connector neither asks for it nor fills it in.
final class OnLastMessageOnly extends MessageField<InAPost> {
  const OnLastMessageOnly(this.part);

  final MessagePart<InAPost> part;

  @override
  MessagePart<InAPost> get whenThere => part;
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

/// The post, or live text, [body] is once each pin is [pinned]'s value, each
/// trajectory's id is [trajectory]'s, and each place holds what [contents]
/// gives it. Each goes in as the value of the key it is written under, so
/// it can't add, replace or remove another.
///
/// Null when a pin is missing; when [contents] leave out a place that must
/// be filled, name one this message doesn't have, or put anything but a
/// string in one that takes text; or when the message is more than
/// checked_json holds.
JsonObject? writePost(
  ObjectPart<InAPost> body, {
  required String? Function(PinName) pinned,
  required TrajectoryId trajectory,
  required MessageContents contents,
  required bool isLast,
}) {
  final filled = <PlaceName>{};
  final message = _write(
    body,
    pinned: pinned,
    trajectory: trajectory,
    present: (field) => switch (field) {
      PlaceThatMayBeLeftOut(:final place) =>
        contents.places.containsKey(place.name) ? place : null,
      OnLastMessageOnly(:final part) => isLast ? part : null,
      final MessagePart<InAPost> part => part,
    },
    ownValue: (part) {
      if (part is! PlacePart) return null;
      final value = contents.places[part.name];
      if (value == null ||
          (part.takes == PlaceTakes.text && value is! JsonString)) {
        return null;
      }
      filled.add(part.name);
      return value;
    },
  );
  return filled.length == contents.places.length ? message : null;
}

/// The notice [body] is once each pin is [pinned]'s value, each trajectory's
/// id is [trajectory]'s, and it says [sentence] and whether the turn ends.
/// Null when a pin is missing, when [sentence] is too long for its part, or
/// when the message is more than checked_json holds.
JsonObject? writeNotice(
  ObjectPart<InANotice> body, {
  required String? Function(PinName) pinned,
  required TrajectoryId trajectory,
  required String sentence,
  required bool endsTurn,
}) => _write(
  body,
  pinned: pinned,
  trajectory: trajectory,
  present: (field) => field is MessagePart<InANotice> ? field : null,
  ownValue: (part) => switch (part) {
    SentencePart() => switch (part.written(sentence)) {
      final written? => JsonValue.parse(written),
      null => null,
    },
    WhetherTurnEndsPart(:final ends, :final goesOn) => endsTurn ? ends : goesOn,
    FixedPart() ||
    PinnedPart() ||
    TrajectoryPart() ||
    ObjectPart() ||
    ListPart() => null, // every message has these
  },
);

/// The message [body] is, each part only its kind has holding [ownValue]'s
/// value, and each field left out, key and all, when [present] gives null.
/// Null when [ownValue] gives null or a pin is missing, or when the message
/// is more than checked_json holds.
JsonObject? _write<K extends MessageKind>(
  ObjectPart<K> body, {
  required String? Function(PinName) pinned,
  required TrajectoryId trajectory,
  required MessagePart<K>? Function(MessageField<K> field) present,
  required JsonValue? Function(MessagePart<K> part) ownValue,
}) {
  /// What [part] holds, as a one-field record so a JSON null is told apart
  /// from nothing to write.
  ({Object? json})? write(MessagePart<K> part) {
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
      case ObjectPart(:final fields):
        final written = <String, Object?>{};
        for (final MapEntry(:key, value: field) in fields.entries) {
          final part = present(field);
          if (part == null) continue;
          final value = write(part);
          if (value == null) return null;
          written[key] = value.json;
        }
        return (json: written);
      case PlacePart() || SentencePart() || WhetherTurnEndsPart():
        final value = ownValue(part);
        return value == null ? null : (json: value.toJson());
    }
  }

  final written = write(body);
  if (written == null) return null;
  try {
    return JsonObject.parse(written.json);
  } on JsonFieldException {
    return null; // deeper or larger than checked_json holds
  }
}

/// Every part [body] holds, itself first, through objects and lists, those
/// some messages leave out included.
Iterable<MessagePart<K>> partsIn<K extends MessageKind>(
  MessagePart<K> body,
) sync* {
  yield body;
  switch (body) {
    case ObjectPart(:final fields):
      for (final field in fields.values) {
        yield* partsIn(field.whenThere);
      }
    case ListPart(:final items):
      for (final item in items) {
        yield* partsIn(item);
      }
    case FixedPart() ||
        PinnedPart() ||
        TrajectoryPart() ||
        PlacePart() ||
        SentencePart() ||
        WhetherTurnEndsPart():
      break;
  }
}

/// [json] read back as the body [encodeField] wrote for a post or live text.
ObjectPart<InAPost> decodePostBody(JsonValue json) =>
    _decodeBody(json, _postsOwn);

/// [json] read back as the body [encodeField] wrote for a notice.
ObjectPart<InANotice> decodeNoticeBody(JsonValue json) =>
    _decodeBody(json, _noticesOwn);

/// Reads a field only one kind of message has; null when it is none of them.
typedef _OwnField<K extends MessageKind> = MessageField<K>? Function(
  RecordingJsonReader r,
);

MessageField<InAPost>? _postsOwn(RecordingJsonReader r) {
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
    return OnLastMessageOnly(
      _decodePart(r.value('onLastMessageOnly'), _postsOwn),
    );
  }
  return null;
}

MessageField<InANotice>? _noticesOwn(RecordingJsonReader r) {
  if (r.has('sentence')) {
    final sentence = r.value('sentence');
    return sentence.asObject().strictly(
      (s) =>
          SentencePart.of(
            decodeEscapeTable(s.value('escape')),
            maxLength: s.integer('maxLength'),
          ) ??
          refused(sentence.path, WantedValue.sentencePart),
    );
  }
  if (r.has('whetherTurnEnds')) {
    final either = r.value('whetherTurnEnds');
    return either.asObject().strictly(
      (e) =>
          WhetherTurnEndsPart.of(
            ends: e.value('ends'),
            goesOn: e.value('goesOn'),
          ) ??
          refused(either.path, WantedValue.whetherTurnEnds),
    );
  }
  return null;
}

ObjectPart<K> _decodeBody<K extends MessageKind>(
  JsonValue json,
  _OwnField<K> own,
) {
  final body = _decodeField(json, own);
  return body is ObjectPart<K>
      ? body
      : refused(json.path, WantedValue.messageBody);
}

MessagePart<K> _decodePart<K extends MessageKind>(
  JsonValue json,
  _OwnField<K> own,
) {
  final part = _decodeField(json, own);
  return part is MessagePart<K>
      ? part
      : refused(json.path, WantedValue.partAlwaysThere);
}

MessageField<K> _decodeField<K extends MessageKind>(
  JsonValue json,
  _OwnField<K> own,
) {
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
      return TrajectoryPart<K>();
    }
    if (r.has('object')) {
      final object = r.value('object');
      return ObjectPart.of<K>({
            for (final (:key, :value, where: _)
                in object.asObject().decodedFields(
                  (value) => _decodeField(value, own),
                ))
              key: value,
          }) ??
          refused(object.path, WantedValue.messagePart);
    }
    if (r.has('list')) {
      return ListPart([
        for (final item in r.value('list').asList()) _decodePart(item, own),
      ]);
    }
    return own(r) ?? refused(json.path, WantedValue.messagePart);
  });
}

/// [field] as a shape's JSON writes it: an object with one field.
Map<String, Object?> encodeField(MessageField field) => switch (field) {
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
  SentencePart(:final escape, :final maxLength) => {
    'sentence': {
      'escape': {for (final (from, to) in escape.replacements) from: to},
      'maxLength': maxLength,
    },
  },
  WhetherTurnEndsPart(:final ends, :final goesOn) => {
    'whetherTurnEnds': {'ends': ends.toJson(), 'goesOn': goesOn.toJson()},
  },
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
