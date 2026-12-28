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
/// list, whose items a program must choose, or slots cut from a card's
/// texts rather than a post's; when [to] isn't an endpoint the
/// shape admits; when [text] escaped is longer than a slot's `maxLength`,
/// or empty for a `nonEmpty` slot; when the shape has a stream position
/// slot and [streamPosition] is null; when a template holds itself, which
/// would draw a body with no end; when the body would be deeper or larger
/// than checked_json holds; or when the body isn't a JSON object.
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
  final open = <TemplateName>{};
  var values = 0;

  /// The JSON [node] draws, as a one-field record so a JSON null is told
  /// apart from no drawing at all. [level] is the nesting level an object
  /// drawn here sits at, counted as checked_json counts it, the body's own
  /// object being 1.
  ({Object? json})? draw(BodyNode node, int level) {
    if (++values > jsonValueCountLimit) return null;
    switch (node) {
      case LiteralNode(:final value):
        return (json: value.toJson());
      case ObjectNode(:final fields):
        if (level > jsonObjectNestingLimit) return null;
        final drawn = <String, Object?>{};
        for (final MapEntry(:key, :value) in fields.entries) {
          final field = draw(value, level + 1);
          if (field == null) return null;
          drawn[key] = field.json;
        }
        return (json: drawn);
      case ListInOrderNode(:final places):
        if (level > jsonObjectNestingLimit) return null;
        final drawn = <Object?>[];
        for (final place in places) {
          if (place is TextInParts) return null;
          final item = draw(TemplateNode(place.template), level + 1);
          if (item == null) return null;
          drawn.add(item.json);
        }
        return (json: drawn);
      case ListNode() || CardSecretNode() || TextPartNode():
        return null;
      case PinnedNode(:final name):
        final pinned = to.pinned(name);
        return pinned == null ? null : (json: pinned);
      case TextNode(source: != TextSource.post):
        return null;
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
        if (!open.add(name)) return null;
        final drawn = draw(shape.templates[name]!, level); // of resolves it
        open.remove(name);
        return drawn;
    }
  }

  final drawn = draw(TemplateNode(shape.body), 1);
  if (drawn == null) return null;
  try {
    return JsonObject.parse(drawn.json);
  } on JsonFieldException {
    // The counts above stop a body with no end early; a literal stands for
    // more values and levels than they count, so checked_json, which
    // measures exactly, has the last word on the limits.
    return null;
  }
}
