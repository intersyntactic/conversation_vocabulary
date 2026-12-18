/// The bodies a connector's drawing program proposes for a granted post.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;

import 'refused.dart';

/// The JSON body of each request a post is to be sent as, in order, drawn
/// by the platform's connector for the post granted at [post], in
/// [trajectory].
///
/// It holds bodies alone: no address, method, account or pinned value, so a
/// drawing program can't name where a post goes. The flight director builds
/// each request from the endpoint it recorded and checks each body against
/// the shape (`GrantToPost.of`). It checks only the first drawing that
/// answers a grant and refuses any later one, so a second drawer can't race
/// a different body in after the first was checked; and it refuses a
/// drawing whose [trajectory] isn't the grant's, which catches a crossed
/// wire.
final class DrawnPost {
  DrawnPost._(this.trajectory, this.post, Iterable<JsonObject> bodies)
    : bodies = List.unmodifiable(bodies);

  /// The bodies drawn for [post]; null when there are none.
  static DrawnPost? of({
    required TrajectoryId trajectory,
    required EntryId post,
    required List<JsonObject> bodies,
  }) => bodies.isEmpty ? null : DrawnPost._(trajectory, post, bodies);

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write, or for no bodies.
  factory DrawnPost.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final bodies = r.value('bodies');
    return DrawnPost.of(
          trajectory: parsedOrRefused(
            r.value('trajectory'),
            TrajectoryId.parse,
            WantedValue.trajectoryId,
          ),
          post: parsedOrRefused(
            r.value('post'),
            EntryId.parse,
            WantedValue.entryId,
          ),
          bodies: [for (final body in bodies.asList()) body.asObject()],
        ) ??
        refused(bodies.path, WantedValue.oneOrMoreBodies);
  });

  final TrajectoryId trajectory;

  /// The logbook entry that granted the post these bodies draw.
  final EntryId post;

  final List<JsonObject> bodies;

  /// This drawing as JSON:
  ///
  ///     {"trajectory": <id>, "post": <entry id>, "bodies": [<object>, ...]}
  JsonObject toJson() => JsonObject.of({
    'trajectory': trajectory.hex,
    'post': post.hex,
    'bodies': bodies,
  });

  @override
  bool operator ==(Object other) =>
      other is DrawnPost &&
      other.trajectory == trajectory &&
      other.post == post &&
      other.bodies.length == bodies.length &&
      [for (var i = 0; i < bodies.length; i++) other.bodies[i] == bodies[i]]
          .every((same) => same);

  @override
  int get hashCode => Object.hash(trajectory, post, Object.hashAll(bodies));

  /// The trajectory, the grant and how many bodies, never a body's text.
  @override
  String toString() =>
      'DrawnPost(${trajectory.hex}, ${post.hex}, ${bodies.length} bodies)';
}
