/// A connector's answer to a granted post: the bodies it drew, or a refusal
/// to draw them.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;

import 'refused.dart';

/// What a connector's drawing program answers to the post granted at
/// [post], in [trajectory]: a [DrawnPost], or a [RefusedToDraw] when the
/// post doesn't fit its platform. The flight director takes the first
/// answer to a grant, either kind, and refuses any later one.
sealed class AnswerToPostGrant {
  const AnswerToPostGrant();

  /// [json] read back as [toJson] wrote it: a drawing when it has
  /// `bodies`, a refusal when it has `refused`. A [JsonFieldException]
  /// naming the path to the fault for anything else.
  factory AnswerToPostGrant.fromJson(JsonValue json) =>
      json.asObject().strictly(
        (r) => r.has('refused') ? RefusedToDraw._read(r) : DrawnPost._read(r),
      );

  TrajectoryId get trajectory;

  /// The logbook entry that granted the post this answers.
  EntryId get post;

  JsonObject toJson();
}

/// Why a connector refused to draw a granted post: a closed set, so a
/// refusal tells the agent which of a few named reasons held and nothing
/// more.
enum WhyNotDrawn {
  /// The post takes more requests than the shape allows, or a piece longer
  /// than a request can hold.
  tooLong('too-long'),

  /// The connector can't draw for the shape the post was granted under,
  /// such as a variant signed off after the connector was built.
  unknownShape('unknown-shape');

  const WhyNotDrawn(this.wire);

  /// The reason as its JSON writes it.
  final String wire;

  /// The reason whose [wire] is [s]; null unless one is.
  static WhyNotDrawn? parse(String s) {
    for (final why in values) {
      if (why.wire == s) return why;
    }
    return null;
  }
}

/// A connector's refusal to draw the post granted at [post], for [why].
/// The flight director turns it into a deny carrying [why], so the agent
/// hears its post didn't go and why.
final class RefusedToDraw extends AnswerToPostGrant {
  const RefusedToDraw({
    required this.trajectory,
    required this.post,
    required this.why,
  });

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write.
  factory RefusedToDraw.fromJson(JsonValue json) =>
      json.asObject().strictly(_read);

  static RefusedToDraw _read(RecordingJsonReader r) => RefusedToDraw(
    trajectory: parsedOrRefused(
      r.value('trajectory'),
      TrajectoryId.parse,
      WantedValue.trajectoryId,
    ),
    post: parsedOrRefused(r.value('post'), EntryId.parse, WantedValue.entryId),
    why: parsedOrRefused(
      r.value('refused'),
      WhyNotDrawn.parse,
      WantedValue.whyNotDrawn,
    ),
  );

  @override
  final TrajectoryId trajectory;

  @override
  final EntryId post;

  final WhyNotDrawn why;

  /// This refusal as JSON:
  ///
  ///     {"trajectory": <id>, "post": <entry id>, "refused": <reason>}
  @override
  JsonObject toJson() => JsonObject.of({
    'trajectory': trajectory.hex,
    'post': post.hex,
    'refused': why.wire,
  });

  @override
  bool operator ==(Object other) =>
      other is RefusedToDraw &&
      other.trajectory == trajectory &&
      other.post == post &&
      other.why == why;

  @override
  int get hashCode => Object.hash(trajectory, post, why);

  @override
  String toString() =>
      'RefusedToDraw(${trajectory.hex}, ${post.hex}, ${why.wire})';
}

/// The JSON body of each request a post is to be sent as, in order, drawn
/// by the platform's connector for the post granted at [post], in
/// [trajectory].
///
/// It holds bodies alone: no address, method, account or pinned value, so a
/// drawing program can't name where a post goes. The flight director builds
/// each request from the endpoint it recorded and checks each body against
/// the shape (`GrantToPost.of`). It checks only the first answer to a grant
/// and refuses any later one, so a second drawer can't race a different
/// body in after the first was checked; and it refuses a drawing whose
/// [trajectory] isn't the grant's, which catches a crossed wire.
final class DrawnPost extends AnswerToPostGrant {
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
  factory DrawnPost.fromJson(JsonValue json) => json.asObject().strictly(_read);

  static DrawnPost _read(RecordingJsonReader r) {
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
  }

  @override
  final TrajectoryId trajectory;

  /// The logbook entry that granted the post these bodies draw.
  @override
  final EntryId post;

  final List<JsonObject> bodies;

  /// This drawing as JSON:
  ///
  ///     {"trajectory": <id>, "post": <entry id>, "bodies": [<object>, ...]}
  @override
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
