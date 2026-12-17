/// A person's call on a message shown to them in a conversation.
library;

import 'package:checked_json/checked_json.dart';

import 'input_field_id.dart';
import 'received_text.dart';
import 'refused.dart';

/// A person's call on something shown to them, made before anyone knows
/// which node it was: a card press in Teams, a button in Slack.
///
/// It has no target and no author. The module that reads it knows only which
/// message was pressed, so whatever carries the verdict also carries that
/// message and who pressed it. Whoever knows which node the message showed
/// builds the annotations (`is_annotation_shapes`):
///
/// - [ApprovedVerdict]: a `NodeApproval` of that node.
/// - [HeldOffVerdict]: a `NodeSeenMark` of it, and a
///   `Withdrawal<NodeApproval>` of each approval of theirs that stands.
/// - [ProposedCorrectionVerdict]: a `NodeCorrection` of it, if
///   [ProposedCorrectionVerdict.inputs] parse as a value of its shape's value
///   type. If they don't, it is refused.
///
/// It is a thing that happened, so it is not `Withdrawable`: a press stays
/// pressed, and what is taken back is the annotation built from it. The
/// cases are past tense for the same reason, and are named for the call the
/// person made, so any press, button or reply that makes it reads the same.
///
/// It travels as JSON in a node's map form,
/// `{"shape": "<class name>", ...its fields}`, so the process that reads the
/// press can pass it on already built and the one that builds the annotations
/// decodes it.
sealed class VerdictOnShownMessage {
  const VerdictOnShownMessage();

  /// Every `shape` a [VerdictOnShownMessage] may decode from, for whoever
  /// checks that no two packages' top-level node shapes collide.
  /// [VerdictOnShownMessage.fromJson] accepts exactly the shapes in this set;
  /// a name added here without a decoder is a [StateError] when read.
  static const Set<String> shapeNames = {
    ApprovedVerdict.shapeName,
    HeldOffVerdict.shapeName,
    ProposedCorrectionVerdict.shapeName,
  };

  /// The verdict [json] holds, read strictly: an unknown shape, or a field
  /// missing, extra or of the wrong type, is a [JsonFieldException]. A
  /// refusal names a field by its path or position and never repeats a key
  /// or value the sender wrote.
  factory VerdictOnShownMessage.fromJson(JsonObject json) => json.strictly(
    (r) => switch (r.oneOf('shape', shapeNames, (name) => name)) {
      ApprovedVerdict.shapeName => const ApprovedVerdict(),
      HeldOffVerdict.shapeName => const HeldOffVerdict(),
      ProposedCorrectionVerdict.shapeName => ProposedCorrectionVerdict({
        for (final (:key, :value, :where)
            in r.object('inputs').decodedFields(decodeReceivedText))
          InputFieldId.parse(key) ?? refused(where, WantedValue.inputFieldId):
              value,
      }),
      // oneOf returns a member of shapeNames, so this is a name of ours.
      final name => throw StateError('$name is in shapeNames with no decoder'),
    },
  );

  /// This verdict in a node's map form, for `jsonEncode`.
  JsonObject toJson();
}

/// They approved what they were shown.
final class ApprovedVerdict extends VerdictOnShownMessage {
  const ApprovedVerdict();

  /// The `shape` this decodes and encodes as.
  static const String shapeName = 'ApprovedVerdict';

  @override
  JsonObject toJson() => JsonObject.of({'shape': shapeName});
}

/// They looked at what they were shown and held off on it.
final class HeldOffVerdict extends VerdictOnShownMessage {
  const HeldOffVerdict();

  /// The `shape` this decodes and encodes as.
  static const String shapeName = 'HeldOffVerdict';

  @override
  JsonObject toJson() => JsonObject.of({'shape': shapeName});
}

/// They proposed a new value for what they were shown, in the [inputs] their
/// client sent with it.
///
/// It carries text, not a `Value` (`is_node_vocabulary`): which value type a
/// correction needs depends on the shape shown, and that is known only once
/// the node is. Whoever learns the node reads the ids its shape's fields
/// name, parses them into its value type `V` and builds a
/// `NodeCorrection<V>`, or refuses them if they don't fit. Other ids may be
/// there too: a client can send what the person typed and the message's own
/// data as one set. They come from the person's client and are unchecked
/// until then.
///
/// Each value is what the person typed, so it is [ReceivedText]: kept with
/// U+FFFD in place of each character JSON can't hold. Each key is an
/// [InputFieldId] the card named, so like any id it is checked by its own
/// `parse` and refused there, never replaced.
final class ProposedCorrectionVerdict extends VerdictOnShownMessage {
  ProposedCorrectionVerdict(Map<InputFieldId, ReceivedText> inputs)
    : inputs = Map.unmodifiable(inputs);

  /// The text fields their client sent with the verdict, by input id.
  final Map<InputFieldId, ReceivedText> inputs;

  /// The `shape` this decodes and encodes as.
  static const String shapeName = 'ProposedCorrectionVerdict';

  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shapeName,
    'inputs': {
      for (final MapEntry(:key, :value) in inputs.entries)
        key.value: value.text,
    },
  });
}
