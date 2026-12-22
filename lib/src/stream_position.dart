/// Where a streamed piece sits in its model call's stream.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;

/// A streamed piece's place: the model call it belongs to, named by the
/// id of the proposal that made the call, and its sequence number in that
/// call's stream, from 0.
///
/// The flight director fills it in from its own checked grant, never from a
/// drawing, as it does the trajectory's id. A receiver orders a call's
/// pieces and retractions by [seq], treats a skipped number as missing
/// preview text, and drops anything for a call once it has that call's
/// whole answer or its end.
final class StreamPosition {
  const StreamPosition._(this.call, this.seq);

  /// Piece [seq] of [call]'s stream; null when [seq] is negative.
  static StreamPosition? of(EntryId call, int seq) =>
      seq < 0 ? null : StreamPosition._(call, seq);

  final EntryId call;
  final int seq;

  /// This position as a post body carries it: `{"call": <hex>, "seq": <int>}`.
  JsonObject toJson() => JsonObject.of({'call': call.hex, 'seq': seq});

  @override
  bool operator ==(Object other) =>
      other is StreamPosition && other.call == call && other.seq == seq;

  @override
  int get hashCode => Object.hash(call, seq);

  @override
  String toString() => 'StreamPosition(${call.hex}, $seq)';
}
