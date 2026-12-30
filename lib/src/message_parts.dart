/// The parts of a message our side writes: what is fixed, what the
/// conversation pins, and what only one kind of message has, such as the
/// places a connector fills in a post, with their JSON.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'approval_card_content.dart';
import 'approval_card_secret.dart';
import 'card_result.dart';
import 'card_text_layout.dart';
import 'escape_table.dart';
import 'post_text.dart';
import 'refused.dart';
import 'server_assigned_message_id.dart';
import 'shape_names.dart';

/// The kind of message a part may be in. A part only one kind has is a
/// [MessagePart] of that kind alone, so no other kind's shape can hold it.
sealed class MessageKind {}

/// An agent's post, and live text: what a connector fills has a place here.
abstract final class InAPost extends MessageKind {}

/// A notice that something was refused: our side's words, and no place for
/// anyone else's.
abstract final class InANotice extends MessageKind {}

/// A card about an action, before or after a person answers it: the card's own
/// words, and no place for a connector's.
sealed class ACardKind extends MessageKind {}

/// A card a person approves an action with, which holds its buttons' secrets.
abstract final class InACard extends ACardKind {}

/// That card once it is answered, which says how it ended and can hold no
/// secret, so it can have no button that works.
abstract final class InAnAnsweredCard extends ACardKind {}

/// What an [EachField] of a card repeats for each field.
abstract final class InACardField extends MessageKind {}

/// One block of a value a [ValueInBlocks] shows over several.
abstract final class InATextBlock extends MessageKind {}

/// What one key of an [ObjectPart] holds: a [MessagePart], or one that some
/// messages leave out, key and all.
sealed class MessageField<K extends MessageKind> {
  const MessageField();

  /// The part here, in a message that has one.
  MessagePart<K> get whenThere;
}

/// What stands at one place of a [ListPart]: a [MessagePart], one item, or
/// what a card repeats, as many as its content needs.
sealed class ListEntry<K extends MessageKind> {}

/// A part that is in every message.
sealed class MessagePart<K extends MessageKind> extends MessageField<K>
    implements ListEntry<K> {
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

/// A list of [entries], in order, such as a Teams message's one attachment.
/// Nothing is ever left out of it.
final class ListPart<K extends MessageKind> extends MessagePart<K> {
  ListPart(Iterable<ListEntry<K>> entries)
    : entries = List.unmodifiable(entries),
      most = null;

  ListPart._ofAtMost(Iterable<ListEntry<K>> entries, this.most)
    : entries = List.unmodifiable(entries);

  /// A list that holds at most [most] items once each entry has as many as
  /// the content needs, such as Slack's 50 blocks. Null when [most] is below
  /// the number of [entries].
  static ListPart<K>? ofAtMost<K extends MessageKind>(
    int most,
    List<ListEntry<K>> entries,
  ) => most < entries.length ? null : ListPart._ofAtMost(entries, most);

  final List<ListEntry<K>> entries;

  /// The most items; null when the shape sets no limit.
  final int? most;
}

/// How one of a card's texts is written: escaped by the shape's table
/// [escape], and at most [maxLength] UTF-16 code units once written. When
/// [wrapEvery] isn't null, a run with no space or line end gets a
/// [placeToWrap] after that many characters, so an app can't cut it off at
/// the edge of a card.
final class CardTextStyle {
  const CardTextStyle._(this.escape, this.maxLength, this.wrapEvery);

  /// Null when [maxLength] or [wrapEvery] is below 1.
  static CardTextStyle? of(
    EscapeTableName escape, {
    required int maxLength,
    int? wrapEvery,
  }) => maxLength < 1 || (wrapEvery != null && wrapEvery < 1)
      ? null
      : CardTextStyle._(escape, maxLength, wrapEvery);

  final EscapeTableName escape;
  final int maxLength;
  final int? wrapEvery;
}

/// The whole of the agent's reason, in a place of its own.
final class WhyPart<K extends ACardKind> extends MessagePart<K> {
  const WhyPart(this.style);

  final CardTextStyle style;
}

/// The secret an approval card's [button] carries, a string.
///
/// This package can't tell what a button is, so whoever signs a shape checks
/// that each secret sits in its own button's data and nowhere else: in data
/// both buttons send, or anywhere a person sees, a refusal would carry the
/// secret that approves.
final class CardSecretPart extends MessagePart<InACard> {
  const CardSecretPart(this.button);

  final CardButton button;
}

/// How an answered card ended: `Approved by <name>`, `Refused by <name>` or
/// `Timed out`.
final class CardResultPart extends MessagePart<InAnAnsweredCard> {
  const CardResultPart(this.style);

  final CardTextStyle style;
}

/// The id of the message being changed, a string, for a platform that takes it
/// in the body, such as Slack's `ts`. The grant fills it in from what was
/// posted.
final class ChangedMessagePart extends MessagePart<InAnAnsweredCard> {
  const ChangedMessagePart();
}

/// Which of a card's lists of fields an [EachField] shows.
enum CardFields {
  whatItDoes('whatItDoes'),
  change('change');

  const CardFields(this.wire);

  /// The list as a shape's JSON names it.
  final String wire;

  /// The list whose [wire] is [s]; null unless one is.
  static CardFields? parse(String s) {
    for (final fields in values) {
      if (fields.wire == s) return fields;
    }
    return null;
  }

  /// These fields of [content].
  List<CardField> of(ApprovalCardContent content) => switch (this) {
    CardFields.whatItDoes => content.whatItDoes,
    CardFields.change => content.change,
  };
}

/// [entries] once for every one of [fields], in order: each shows the field's
/// label once and its value once. Every field is always there.
final class EachField<K extends ACardKind> implements ListEntry<K> {
  EachField(this.fields, Iterable<ListEntry<InACardField>> entries)
    : entries = List.unmodifiable(entries);

  final CardFields fields;
  final List<ListEntry<InACardField>> entries;
}

/// A field's label, which is Latin letters and spaces and needs no escaping.
final class FieldLabelPart extends MessagePart<InACardField> {
  const FieldLabelPart();
}

/// The whole of a field's value.
final class FieldValuePart extends MessagePart<InACardField> {
  const FieldValuePart(this.style);

  final CardTextStyle style;
}

/// The whole of a field's value over as many items as it takes, for a
/// platform whose blocks are shorter than a value may be: each is [block],
/// which holds one [TextBlockPart]. `textInBlocks` says where it is cut.
final class ValueInBlocks implements ListEntry<InACardField> {
  const ValueInBlocks(this.block);

  final MessagePart<InATextBlock> block;
}

/// The part of a value one block of a [ValueInBlocks] shows.
final class TextBlockPart extends MessagePart<InATextBlock> {
  const TextBlockPart(this.style);

  final CardTextStyle style;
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
  final message = _Writer<InAPost>(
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
  ).message(body);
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
}) => _Writer<InANotice>(
  pinned: pinned,
  trajectory: trajectory,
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
    ListPart() ||
    // Every message has those, and only a card this.
    WhyPart<ACardKind>() => null,
  },
).message(body);

/// What keeps a card's content from fitting its layout, so whoever asked for
/// the action can be told what to shorten.
sealed class WhatIsTooLong {
  const WhatIsTooLong();
}

/// The agent's reason.
final class WhyIsTooLong extends WhatIsTooLong {
  const WhyIsTooLong();
}

/// The value of the field labelled [label].
final class FieldIsTooLong extends WhatIsTooLong {
  const FieldIsTooLong(this.label);

  final CardLabel label;
}

/// The words that say how the card ended, a person's name among them.
final class ResultIsTooLong extends WhatIsTooLong {
  const ResultIsTooLong();
}

/// The fields and the blocks their values take, together more than a list of
/// the layout holds.
final class TooManyBlocks extends WhatIsTooLong {
  const TooManyBlocks();
}

/// The whole card, more bytes than the layout allows or than a logbook entry
/// can hold.
final class WholeCardIsTooLong extends WhatIsTooLong {
  const WholeCardIsTooLong();
}

/// The card [body] is, saying all of [content], or what of it is too long.
/// Every [CardTextStyle] in it names one of [escapeTables], and [pinned]
/// gives every pin in it. [secrets] are there for a card that has buttons, and
/// [result] and [changed] for one that is answered.
({JsonObject? card, WhatIsTooLong? tooLong}) writeCard<K extends ACardKind>(
  ObjectPart<K> body, {
  required Map<EscapeTableName, EscapeTable> escapeTables,
  required String? Function(PinName) pinned,
  required TrajectoryId trajectory,
  required ApprovalCardContent content,
  ApprovalCardSecrets? secrets,
  CardResult? result,
  ServerAssignedMessageId? changed,
}) {
  JsonValue? string(String? text) =>
      text == null ? null : JsonValue.parse(text);
  WhatIsTooLong? tooLong;
  Null isTooLong(WhatIsTooLong what) {
    tooLong ??= what;
    return null;
  }

  EscapeTable table(CardTextStyle style) =>
      escapeTables[style.escape]!; // the shape's `of` resolves every name

  JsonValue? whole(PostText text, CardTextStyle style, WhatIsTooLong what) {
    final written = wholeText(text.value, table(style), style.wrapEvery);
    return written.length > style.maxLength
        ? isTooLong(what)
        : JsonValue.parse(written);
  }

  _Writer<Kind> writer<Kind extends MessageKind>({
    required JsonValue? Function(MessagePart<Kind> part) ownValue,
    List<Object?>? Function(ListEntry<Kind> entry)? repeated,
  }) => _Writer(
    pinned: pinned,
    trajectory: trajectory,
    ownValue: ownValue,
    repeated: repeated,
    tooManyItems: () => isTooLong(const TooManyBlocks()),
  );

  List<Object?>? valueInBlocks(CardField field, ValueInBlocks value) {
    final style = _textBlocksIn(value.block).single.style; // of: exactly one
    final blocks = textInBlocks(
      field.shown.value,
      table(style),
      style.maxLength,
      wrapEvery: style.wrapEvery,
    );
    if (blocks == null) return isTooLong(FieldIsTooLong(field.label));
    return _all([
      for (final block in blocks)
        () => writer<InATextBlock>(
          ownValue: (part) =>
              part is TextBlockPart ? JsonValue.parse(block) : null,
        ).write(value.block),
    ]);
  }

  List<Object?>? eachField(EachField each) {
    final items = <Object?>[];
    for (final field in each.fields.of(content)) {
      final written = writer<InACardField>(
        ownValue: (part) => switch (part) {
          FieldLabelPart() => JsonValue.parse(field.label.value),
          FieldValuePart(:final style) => whole(
            field.shown,
            style,
            FieldIsTooLong(field.label),
          ),
          FixedPart() ||
          PinnedPart() ||
          TrajectoryPart() ||
          ObjectPart() ||
          ListPart() ||
          // Every message has those, and only a card itself this.
          WhyPart<ACardKind>() => null,
        },
        repeated: (entry) =>
            entry is ValueInBlocks ? valueInBlocks(field, entry) : null,
      ).items(each.entries);
      if (written == null) return null;
      items.addAll(written);
    }
    return items;
  }

  final card = writer<K>(
    ownValue: (part) => switch (part) {
      WhyPart(:final style) => whole(content.why, style, const WhyIsTooLong()),
      CardSecretPart(:final button) => string(secrets?[button].hex),
      CardResultPart(:final style) =>
        result == null
            ? null
            : whole(result.words, style, const ResultIsTooLong()),
      ChangedMessagePart() => string(changed?.value),
      FixedPart() ||
      PinnedPart() ||
      TrajectoryPart() ||
      ObjectPart() ||
      ListPart() => null, // every message has these
    },
    repeated: (entry) => switch (entry) {
      final EachField<ACardKind> each => eachField(each),
      ValueInBlocks() || MessagePart() => null,
    },
  ).message(body);
  return (
    card: card,
    // Every pin is there and every other way to fail is told, so a card that
    // couldn't be written is one checked_json can't hold.
    tooLong: card == null ? tooLong ?? const WholeCardIsTooLong() : null,
  );
}

/// What each of [items] gives, in order; null when one gives null.
List<Object?>? _all(List<({Object? json})? Function()> items) {
  final written = <Object?>[];
  for (final item in items) {
    final value = item();
    if (value == null) return null;
    written.add(value.json);
  }
  return written;
}

Iterable<TextBlockPart> _textBlocksIn(MessagePart<InATextBlock> block) =>
    partsIn(block).whereType<TextBlockPart>();

/// Writes a message, each part only its kind has holding [ownValue]'s value.
final class _Writer<K extends MessageKind> {
  _Writer({
    required this.pinned,
    required this.trajectory,
    required this.ownValue,
    this.present,
    this.repeated,
    this.tooManyItems,
  });

  final String? Function(PinName) pinned;
  final TrajectoryId trajectory;

  /// What a part only this kind has holds; null when it can't be written.
  final JsonValue? Function(MessagePart<K> part) ownValue;

  /// The part a field holds in this message, or null when it is left out, key
  /// and all. When this is null, every field is there.
  final MessagePart<K>? Function(MessageField<K> field)? present;

  /// The items of a list entry that isn't one part; null when they can't be
  /// written.
  final List<Object?>? Function(ListEntry<K> entry)? repeated;

  /// Called when a list would hold more items than it may.
  final void Function()? tooManyItems;

  /// The message [body] is; null when a part of it can't be written, or when
  /// it is more than checked_json holds.
  JsonObject? message(ObjectPart<K> body) {
    final written = write(body);
    if (written == null) return null;
    try {
      return JsonObject.parse(written.json);
    } on JsonFieldException {
      return null; // deeper or larger than checked_json holds
    }
  }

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
      case ListPart(:final entries, :final most):
        final written = items(entries);
        if (written == null) return null;
        if (most != null && written.length > most) {
          tooManyItems?.call();
          return null;
        }
        return (json: written);
      case ObjectPart(:final fields):
        final written = <String, Object?>{};
        for (final MapEntry(:key, value: field) in fields.entries) {
          final part = present == null ? field.whenThere : present!(field);
          if (part == null) continue;
          final value = write(part);
          if (value == null) return null;
          written[key] = value.json;
        }
        return (json: written);
      case PlacePart() ||
          SentencePart() ||
          WhetherTurnEndsPart() ||
          WhyPart<ACardKind>() ||
          CardSecretPart() ||
          CardResultPart() ||
          ChangedMessagePart() ||
          FieldLabelPart() ||
          FieldValuePart() ||
          TextBlockPart():
        final value = ownValue(part);
        return value == null ? null : (json: value.toJson());
    }
  }

  /// The items [entries] are, in order; null when one can't be written.
  List<Object?>? items(List<ListEntry<K>> entries) {
    final written = <Object?>[];
    for (final entry in entries) {
      if (entry is MessagePart<K>) {
        final value = write(entry);
        if (value == null) return null;
        written.add(value.json);
      } else {
        final items = repeated?.call(entry);
        if (items == null) return null;
        written.addAll(items);
      }
    }
    return written;
  }
}

/// Everything [entry] holds, itself first: through objects and lists, what a
/// card repeats, and the parts some messages leave out.
Iterable<ListEntry> partsIn(ListEntry entry) sync* {
  yield entry;
  switch (entry) {
    case ObjectPart(:final fields):
      for (final field in fields.values) {
        yield* partsIn(field.whenThere);
      }
    case ListPart(:final entries):
      for (final entry in entries) {
        yield* partsIn(entry);
      }
    case EachField(:final entries):
      for (final entry in entries) {
        yield* partsIn(entry);
      }
    case ValueInBlocks(:final block):
      yield* partsIn(block);
    case FixedPart() ||
        PinnedPart() ||
        TrajectoryPart() ||
        PlacePart() ||
        SentencePart() ||
        WhetherTurnEndsPart() ||
        WhyPart() ||
        CardSecretPart() ||
        CardResultPart() ||
        ChangedMessagePart() ||
        FieldLabelPart() ||
        FieldValuePart() ||
        TextBlockPart():
      break;
  }
}

/// [json] read back as the body [encodeField] wrote for a post or live text.
ObjectPart<InAPost> decodePostBody(JsonValue json) =>
    _decodeBody(json, _postsOwn);

/// [json] read back as the body [encodeField] wrote for a notice.
ObjectPart<InANotice> decodeNoticeBody(JsonValue json) =>
    _decodeBody(json, _noticesOwn);

/// [json] read back as the body [encodeField] wrote for a card.
ObjectPart<InACard> decodeCardBody(JsonValue json) =>
    _decodeBody(json, _cardsOwn);

/// [json] read back as the body [encodeField] wrote for an answered card.
ObjectPart<InAnAnsweredCard> decodeAnsweredCardBody(JsonValue json) =>
    _decodeBody(json, _answeredCardsOwn);

/// Reads what only one kind of message has: [field], a value in an object or
/// a list, and [entry], a list entry that isn't a part. Each gives null when
/// the object read is none of them.
typedef _Own<K extends MessageKind> = ({
  MessageField<K>? Function(RecordingJsonReader r) field,
  ListEntry<K>? Function(RecordingJsonReader r) entry,
});

const _Own<InAPost> _postsOwn = (field: _postField, entry: _noEntry);
const _Own<InANotice> _noticesOwn = (field: _noticeField, entry: _noEntry);
const _Own<InACard> _cardsOwn = (field: _cardField, entry: _cardEntry);
const _Own<InAnAnsweredCard> _answeredCardsOwn = (
  field: _answeredCardField,
  entry: _cardEntry,
);
const _Own<InACardField> _fieldsOwn = (field: _fieldField, entry: _fieldEntry);
const _Own<InATextBlock> _blocksOwn = (field: _blockField, entry: _noEntry);

Null _noEntry(RecordingJsonReader r) => null;

MessageField<InACard>? _cardField(RecordingJsonReader r) {
  if (r.has('why')) return WhyPart(_decodeStyle(r.value('why')));
  if (r.has('cardSecret')) {
    return CardSecretPart(
      parsedOrRefused(
        r.value('cardSecret'),
        CardButton.parse,
        WantedValue.cardButton,
      ),
    );
  }
  return null;
}

MessageField<InAnAnsweredCard>? _answeredCardField(RecordingJsonReader r) {
  if (r.has('why')) return WhyPart(_decodeStyle(r.value('why')));
  if (r.has('result')) return CardResultPart(_decodeStyle(r.value('result')));
  if (r.has('changedMessage')) {
    final changed = r.object('changedMessage');
    if (changed.isNotEmpty) refused(changed.path, WantedValue.messagePart);
    return const ChangedMessagePart();
  }
  return null;
}

ListEntry<K>? _cardEntry<K extends ACardKind>(RecordingJsonReader r) =>
    r.has('eachField')
    ? r
          .object('eachField')
          .strictly(
            (e) => EachField(
              parsedOrRefused(
                e.value('of'),
                CardFields.parse,
                WantedValue.cardFields,
              ),
              _decodeEntries(e.value('show'), _fieldsOwn),
            ),
          )
    : null;

MessageField<InACardField>? _fieldField(RecordingJsonReader r) {
  if (r.has('fieldLabel')) {
    final label = r.object('fieldLabel');
    if (label.isNotEmpty) refused(label.path, WantedValue.messagePart);
    return const FieldLabelPart();
  }
  if (r.has('fieldValue')) {
    return FieldValuePart(_decodeStyle(r.value('fieldValue')));
  }
  return null;
}

ListEntry<InACardField>? _fieldEntry(RecordingJsonReader r) =>
    r.has('valueInBlocks')
    ? ValueInBlocks(_decodePart(r.value('valueInBlocks'), _blocksOwn))
    : null;

MessageField<InATextBlock>? _blockField(RecordingJsonReader r) =>
    r.has('textBlock')
    ? TextBlockPart(_decodeStyle(r.value('textBlock')))
    : null;

ListPart<K>? _limitedList<K extends MessageKind>(
  RecordingJsonReader r,
  _Own<K> own,
) {
  if (!r.has('listOfAtMost')) return null;
  final list = r.value('listOfAtMost');
  return list.asObject().strictly(
    (l) =>
        ListPart.ofAtMost(
          l.integer('most'),
          _decodeEntries(l.value('items'), own),
        ) ??
        refused(list.path, WantedValue.listOfAtMost),
  );
}

CardTextStyle _decodeStyle(JsonValue json) => json.asObject().strictly(
  (r) =>
      CardTextStyle.of(
        parsedOrRefused(
          r.value('escape'),
          EscapeTableName.parse,
          WantedValue.escapeTableName,
        ),
        maxLength: r.integer('maxLength'),
        wrapEvery: r.has('wrapEvery') ? r.integer('wrapEvery') : null,
      ) ??
      refused(json.path, WantedValue.cardTextStyle),
);

/// [json] read back as an escape table a shape wrote.
EscapeTable decodeEscapeTable(JsonValue json) {
  final table = json.asObject();
  return EscapeTable.of({
        for (final (:key, :value, where: _) in table.decodedFields(
          (v) => v.asString(),
        ))
          key: value,
      }) ??
      refused(json.path, WantedValue.escapeTable);
}

/// [table] as a shape's JSON writes it.
Map<String, String> encodeEscapeTable(EscapeTable table) => {
  for (final (from, to) in table.replacements) from: to,
};

MessageField<InAPost>? _postField(RecordingJsonReader r) {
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

MessageField<InANotice>? _noticeField(RecordingJsonReader r) {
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

ObjectPart<K> _decodeBody<K extends MessageKind>(JsonValue json, _Own<K> own) {
  final body = _decodeField(json, own);
  return body is ObjectPart<K>
      ? body
      : refused(json.path, WantedValue.messageBody);
}

MessagePart<K> _decodePart<K extends MessageKind>(JsonValue json, _Own<K> own) {
  final part = _decodeField(json, own);
  return part is MessagePart<K>
      ? part
      : refused(json.path, WantedValue.partAlwaysThere);
}

MessageField<K> _decodeField<K extends MessageKind>(
  JsonValue json,
  _Own<K> own,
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
      return ListPart(_decodeEntries(r.value('list'), own));
    }
    return _limitedList(r, own) ??
        own.field(r) ??
        refused(json.path, WantedValue.messagePart);
  });
}

List<ListEntry<K>> _decodeEntries<K extends MessageKind>(
  JsonValue json,
  _Own<K> own,
) => [
  for (final entry in json.asList())
    if (entry.asObject() case final object when _isEntry(object))
      object.strictly(
        (r) => own.entry(r) ?? refused(entry.path, WantedValue.messagePart),
      )
    else
      _decodePart(entry, own),
];

/// Whether [json] is an entry of a list that isn't a part, for some kind.
bool _isEntry(JsonObject json) =>
    json.has('eachField') || json.has('valueInBlocks');

/// [entry] as a shape's JSON writes it: an object with one field.
Map<String, Object?> _encodeEntry(ListEntry entry) => switch (entry) {
  final MessagePart part => encodeField(part),
  EachField(:final fields, :final entries) => {
    'eachField': {
      'of': fields.wire,
      'show': [for (final entry in entries) _encodeEntry(entry)],
    },
  },
  ValueInBlocks(:final block) => {'valueInBlocks': encodeField(block)},
};

Map<String, Object?> _encodeStyle(CardTextStyle style) => {
  'escape': style.escape.value,
  'maxLength': style.maxLength,
  'wrapEvery': ?style.wrapEvery,
};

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
  ListPart(:final entries, :final most) => switch ([
    for (final entry in entries) _encodeEntry(entry),
  ]) {
    final items when most == null => {'list': items},
    final items => {
      'listOfAtMost': {'most': most, 'items': items},
    },
  },
  PlacePart() => _encodePlace(field, mayBeLeftOut: false),
  PlaceThatMayBeLeftOut(:final place) => _encodePlace(
    place,
    mayBeLeftOut: true,
  ),
  OnLastMessageOnly(:final part) => {'onLastMessageOnly': encodeField(part)},
  WhyPart(:final style) => {'why': _encodeStyle(style)},
  CardSecretPart(:final button) => {'cardSecret': button.wire},
  CardResultPart(:final style) => {'result': _encodeStyle(style)},
  ChangedMessagePart() => {'changedMessage': <String, Object?>{}},
  FieldLabelPart() => {'fieldLabel': <String, Object?>{}},
  FieldValuePart(:final style) => {'fieldValue': _encodeStyle(style)},
  TextBlockPart(:final style) => {'textBlock': _encodeStyle(style)},
  SentencePart(:final escape, :final maxLength) => {
    'sentence': {'escape': encodeEscapeTable(escape), 'maxLength': maxLength},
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
