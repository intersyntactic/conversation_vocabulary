/// What an approval card says, and its JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, isInterchangeText;

import 'post_text.dart';
import 'refused.dart';
import 'shown_text.dart';
import 'stored_order.dart';

/// The name of one thing a card says about an action, such as `Path`: 1 to 24
/// Latin letters and single spaces, starting and ending with a letter. The
/// flight director's own words, never an agent's.
final class CardLabel {
  const CardLabel._(this.value);

  /// [s] as a label; null unless it is one.
  static CardLabel? parse(String s) =>
      s.length <= 24 && _label.hasMatch(s) ? CardLabel._(s) : null;

  static final _label = RegExp(r'^[A-Za-z]+(?: [A-Za-z]+)*$');

  final String value;

  @override
  bool operator ==(Object other) => other is CardLabel && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// What stands before a value that would show nothing: an empty one, or one
/// of nothing but spaces and line ends, which follow it. No value can spell
/// it, since a `⟨` in one is always shown as a mark.
const blankValue = '⟨blank⟩';

/// One thing a card says about an action: a [label] and its value, each shown
/// in a place of its own, so a long value can't wrap into something that
/// reads as another line of the card.
final class CardField {
  const CardField._(this.label, this.shown);

  /// [label] and [value], as they are; null when [value] holds text JSON
  /// can't carry. An empty [value], or one of nothing but spaces, is shown as
  /// [blankValue] and what it holds.
  static CardField? of(CardLabel label, String value) {
    if (!isInterchangeText(value)) return null;
    final marked = inStoredOrder(showHiddenCharacters(value));
    // Never blank: a value that would show nothing starts with a word.
    return CardField._(
      label,
      PostText.parse(_showsNothing(marked) ? '$blankValue$marked' : marked)!,
    );
  }

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything else, a value that hides something
  /// included.
  factory CardField.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final value = r.value('value');
    final shown = decodePostText(value);
    return CardField._(
      parsedOrRefused(r.value('label'), CardLabel.parse, WantedValue.cardLabel),
      _isShown(shown.value)
          ? shown
          : refused(value.path, WantedValue.shownTextInOrder),
    );
  });

  static final _nothing = RegExp(r'^[ \n]*$');

  static bool _showsNothing(String marked) => _nothing.hasMatch(marked);

  static bool _isShown(String shown) =>
      shown.startsWith(blankValue) &&
          _showsNothing(shown.substring(blankValue.length)) ||
      isInStoredOrder(shown) && showsEveryCharacter(withoutOrderMarks(shown));

  final CardLabel label;

  /// The value as a card shows it: with its hidden characters shown as marks,
  /// and its right-to-left words kept in stored order.
  final PostText shown;

  /// This field as JSON: `{"label": <label>, "value": <the value shown>}`.
  JsonObject toJson() =>
      JsonObject.of({'label': label.value, 'value': encodePostText(shown)});

  @override
  bool operator ==(Object other) =>
      other is CardField && other.label == label && other.shown == shown;

  @override
  int get hashCode => Object.hash(label, shown);

  @override
  String toString() => 'CardField($label, $shown)';
}

/// What a card a person approves an action with says, each part kept to its
/// own places so one can't stand in for another:
///
/// - [why]: the agent's own words for why it asks, shown as the agent's;
/// - [whatItDoes]: the flight director's account of the action, made from
///   the action itself, never the agent's words;
/// - [change]: the action exactly as it will be granted, but with its
///   hidden characters shown. An approval binds to the action itself, never
///   to this.
///
/// The values of [whatItDoes] and [change] are drawn in the order they are
/// stored, held there by U+200E marks around right-to-left characters, so no
/// two words swap places (`inStoredOrder`). An Arabic or Hebrew sentence in
/// them then has its words in stored order from left to right, not in its
/// reading order. [why] keeps its natural order: nobody approves it, and it
/// is there to be read. A card shape keeps it in an element of its own, since
/// an app may take an element's direction from its first letter.
///
/// Every text has each character that draws as nothing, or changes how the
/// text around it reads, shown as a mark such as `⟨U+202E⟩`, so nobody
/// approves something they can't see. Made only by [showing], which marks
/// them, or by [ApprovalCardContent.fromJson], which refuses a text it
/// didn't.
final class ApprovalCardContent {
  ApprovalCardContent._(
    this.why,
    Iterable<CardField> whatItDoes,
    Iterable<CardField> change,
  ) : whatItDoes = List.unmodifiable(whatItDoes),
      change = List.unmodifiable(change);

  /// A card that says these, with the hidden characters of [why] shown as the
  /// fields' already are. Null when [whatItDoes] or [change] is empty, since
  /// a person must see what they approve.
  static ApprovalCardContent? showing({
    required PostText why,
    required List<CardField> whatItDoes,
    required List<CardField> change,
  }) => whatItDoes.isEmpty || change.isEmpty
      ? null
      : ApprovalCardContent._(
          // Not blank, since why wasn't and a mark isn't, and interchange text.
          PostText.parse(showHiddenCharacters(why.value))!,
          whatItDoes,
          change,
        );

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything else.
  factory ApprovalCardContent.fromJson(JsonValue json) =>
      json.asObject().strictly((r) {
        List<CardField> fields(JsonValue json) {
          final fields = [
            for (final field in json.asList()) CardField.fromJson(field),
          ];
          return fields.isEmpty
              ? refused(json.path, WantedValue.oneOrMoreCardFields)
              : fields;
        }

        final why = r.value('why');
        final shown = decodePostText(why);
        return ApprovalCardContent._(
          showsEveryCharacter(shown.value)
              ? shown
              : refused(why.path, WantedValue.shownText),
          fields(r.value('whatItDoes')),
          fields(r.value('change')),
        );
      });

  final PostText why;
  final List<CardField> whatItDoes;
  final List<CardField> change;

  /// This card as JSON:
  ///
  ///     {"why": <text>, "whatItDoes": [<field>, ...], "change": [<field>, ...]}
  JsonObject toJson() => JsonObject.of({
    'why': encodePostText(why),
    'whatItDoes': [for (final field in whatItDoes) field.toJson()],
    'change': [for (final field in change) field.toJson()],
  });

  @override
  bool operator ==(Object other) =>
      other is ApprovalCardContent && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;

  @override
  String toString() =>
      'ApprovalCardContent($why, ${whatItDoes.length} and ${change.length} '
      'fields)';
}
