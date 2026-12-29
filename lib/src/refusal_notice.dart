/// What a notice that something was refused says, and its JSON.
library;

import 'package:checked_json/checked_json.dart'
    show JsonFieldException, JsonObject, JsonValue;

import 'post_text.dart';

/// What a refusal leaves of the agent's turn.
enum TurnAfterRefusal {
  /// The agent carries on, and a reply may still come.
  goesOn('goesOn'),

  /// No reply is coming, such as when the reply itself was refused.
  ends('ends'),

  /// No reply is coming and the agent has stopped, so a person must start
  /// again.
  agentStopped('agentStopped');

  const TurnAfterRefusal(this.wire);

  /// The value as JSON writes it.
  final String wire;

  /// Whether no reply is coming.
  bool get isOver => this != goesOn;
}

/// The [sentence] that tells a conversation what was refused, in the flight
/// director's own words, and what the refusal leaves of the agent's [turn].
/// When the agent has stopped, the notice also says how a person starts
/// again, where its shape has words for that (`NoticeShape.toStartAgain`).
///
/// Nobody approves it, so [sentence] never holds what an agent or a website
/// wrote. It may differ each time, such as by a number.
final class RefusalNotice {
  const RefusalNotice({required this.sentence, required this.turn});

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything it doesn't write.
  factory RefusalNotice.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => RefusalNotice(
      sentence: decodePostText(r.value('sentence')),
      turn: r.oneOf('turn', TurnAfterRefusal.values, (turn) => turn.wire),
    ),
  );

  final PostText sentence;
  final TurnAfterRefusal turn;

  /// This notice as JSON, its turn `goesOn`, `ends` or `agentStopped`:
  ///
  ///     {"sentence": <text>, "turn": <turn>}
  JsonObject toJson() =>
      JsonObject.of({'sentence': encodePostText(sentence), 'turn': turn.wire});

  @override
  bool operator ==(Object other) =>
      other is RefusalNotice &&
      other.sentence == sentence &&
      other.turn == turn;

  @override
  int get hashCode => Object.hash(sentence, turn);

  @override
  String toString() => 'RefusalNotice($sentence, ${turn.wire})';
}
