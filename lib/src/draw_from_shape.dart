/// Drawing a request body from a shape's data alone, for shapes that need no
/// drawing program of their own.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'escape_table.dart';
import 'post_endpoint.dart';
import 'post_shape.dart';
import 'post_text.dart';
import 'shape_names.dart';
import 'stream_position.dart';

/// The one request body [shape] makes of [text] for [to]: every literal as
/// it is, every pinned value from [to], every text slot holding [text]
/// with its line ends read as `\n` and escaped by the slot's table, the
/// trajectory's id, and [streamPosition] where the shape has a slot for it.
///
/// Null when the shape needs a drawing program of its own, since it has a
/// list, whose items a program must choose; when [to] isn't an endpoint the
/// shape admits; when [text] escaped is longer than a slot's `maxLength`,
/// or empty for a `nonEmpty` slot; when the shape has a stream position
/// slot and [streamPosition] is null; or when the body isn't a JSON object.
///
/// Pure: it holds no platform knowledge, only the shape's data, so the
/// flight director can draw a streamed piece with no connector program in
/// the path. What it draws, `GrantToPost.of` grants.
JsonObject? drawFromShape({
  required PostShape shape,
  required PostEndpoint to,
  required TrajectoryId trajectory,
  required PostText text,
  StreamPosition? streamPosition,
}) {
  if (to.platform != shape.platform || !shape.admitsPins(to.pinMap)) {
    return null;
  }
  final lines = withLineFeeds(text.value);
  final escaped = <EscapeTableName, String>{};

  /// The JSON [node] draws, as a one-field record so a JSON null is told
  /// apart from no drawing at all.
  ({Object? json})? draw(BodyNode node) {
    switch (node) {
      case LiteralNode(:final value):
        return (json: value.toJson());
      case ObjectNode(:final fields):
        final drawn = <String, Object?>{};
        for (final MapEntry(:key, :value) in fields.entries) {
          final field = draw(value);
          if (field == null) return null;
          drawn[key] = field.json;
        }
        return (json: drawn);
      case ListNode():
        return null;
      case PinnedNode(:final name):
        final pinned = to.pinned(name);
        return pinned == null ? null : (json: pinned);
      case TextNode(:final escape, :final maxLength, :final nonEmpty):
        final slot = escaped.putIfAbsent(
          escape,
          () =>
              shape.escapeTables[escape]!.escape(lines).text, // of resolves it
        );
        return slot.length > maxLength || (nonEmpty && slot.isEmpty)
            ? null
            : (json: slot);
      case TrajectoryNode():
        return (json: trajectory.hex);
      case StreamPositionNode():
        return streamPosition == null ? null : (json: streamPosition.toJson());
      case TemplateNode(:final name):
        return draw(shape.templates[name]!); // PostShape.of resolves it
    }
  }

  return switch (draw(shape.templates[shape.body]!)) {
    (:final json) => JsonObject.parse(json),
    null => null,
  };
}
