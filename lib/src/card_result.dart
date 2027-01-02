/// How an approval card ended, and its JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue, isInterchangeText;

import 'post_text.dart';
import 'refused.dart';
import 'shown_text.dart';
import 'stored_order.dart';

/// The most characters of a name every answered card has room for: the most an
/// agency's rules let a person's name have (`RulesTable.longestPersonName`).
const longestPersonNameOnACard = 64;

/// The name of a person who answered a card, as a card shows it: on one line,
/// with its hidden characters shown as marks. From the agency's own list of
/// people, never the name a platform gives, which people can change
/// themselves.
final class CardPersonName {
  const CardPersonName._(this.shown);

  /// [name] as a card shows it; null when it is blank, holds a line end, or
  /// holds text JSON can't carry.
  static CardPersonName? of(String name) =>
      name.trim().isEmpty || name.contains('\n') || !isInterchangeText(name)
      ? null
      : CardPersonName._(showHiddenCharacters(name));

  /// [s] read back as a name [of] made; null when it is none.
  static CardPersonName? parse(String s) =>
      s.trim().isEmpty ||
          s.contains('\n') ||
          !isInterchangeText(s) ||
          !showsEveryCharacter(s)
      ? null
      : CardPersonName._(s);

  final String shown;

  @override
  bool operator ==(Object other) =>
      other is CardPersonName && other.shown == shown;

  @override
  int get hashCode => shown.hashCode;

  @override
  String toString() => 'CardPersonName(code points: ${shown.runes.length})';
}

/// How a card ended, which is all it says of what followed: never whether the
/// action then worked.
sealed class CardResult {
  const CardResult();

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything else.
  factory CardResult.fromJson(JsonValue json) => json.asObject().strictly((r) {
    CardPersonName name(JsonValue json) =>
        parsedOrRefused(json, CardPersonName.parse, WantedValue.cardPersonName);
    if (r.has('approvedBy')) return CardApproved(name(r.value('approvedBy')));
    if (r.has('refusedBy')) return CardRefused(name(r.value('refusedBy')));
    if (r.has('timedOut') && r.object('timedOut').isEmpty) {
      return const CardTimedOut();
    }
    refused(json.path, WantedValue.cardResult);
  });

  /// This result as JSON: `{"approvedBy": <name>}`, `{"refusedBy": <name>}` or
  /// `{"timedOut": {}}`.
  JsonObject toJson();

  /// What the card says: `Approved by <name>`, `Refused by <name>` or
  /// `Timed out`, its words kept in the order they are stored.
  PostText get words;

  @override
  bool operator ==(Object other) =>
      other is CardResult && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;
}

/// [by] approved it.
final class CardApproved extends CardResult {
  const CardApproved(this.by);

  /// What stands before the name.
  static const before = 'Approved by ';

  final CardPersonName by;

  @override
  JsonObject toJson() => JsonObject.of({'approvedBy': by.shown});

  @override
  PostText get words => _words('$before${by.shown}');
}

/// [by] refused it.
final class CardRefused extends CardResult {
  const CardRefused(this.by);

  /// What stands before the name.
  static const before = 'Refused by ';

  final CardPersonName by;

  @override
  JsonObject toJson() => JsonObject.of({'refusedBy': by.shown});

  @override
  PostText get words => _words('$before${by.shown}');
}

/// Nobody answered in time.
final class CardTimedOut extends CardResult {
  const CardTimedOut();

  @override
  JsonObject toJson() => JsonObject.of({'timedOut': const <String, Object?>{}});

  @override
  PostText get words => _words('Timed out');
}

PostText _words(String words) =>
    PostText.parse(inStoredOrder(words))!; // starts with a word of ours
