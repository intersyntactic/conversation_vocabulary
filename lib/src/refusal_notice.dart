/// What a notice that something was refused says, and its JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;

import 'post_text.dart';

/// The [sentence] that tells a conversation what was refused, in the flight
/// director's own words, and whether the refusal [endsTurn]: true when no
/// reply is coming, such as when the reply itself was refused, and false when
/// the agent carries on.
///
/// Nobody approves it, so [sentence] never holds what an agent or a website
/// wrote. It may differ each time, such as by a number.
final class RefusalNotice {
  const RefusalNotice({required this.sentence, required this.endsTurn});

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything it doesn't write.
  factory RefusalNotice.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => RefusalNotice(
      sentence: decodePostText(r.value('sentence')),
      endsTurn: r.boolean('endsTurn'),
    ),
  );

  final PostText sentence;
  final bool endsTurn;

  /// This notice as JSON: `{"sentence": <text>, "endsTurn": <bool>}`.
  JsonObject toJson() => JsonObject.of({
    'sentence': encodePostText(sentence),
    'endsTurn': endsTurn,
  });

  @override
  bool operator ==(Object other) =>
      other is RefusalNotice &&
      other.sentence == sentence &&
      other.endsTurn == endsTurn;

  @override
  int get hashCode => Object.hash(sentence, endsTurn);

  @override
  String toString() => 'RefusalNotice($sentence, endsTurn: $endsTurn)';
}
