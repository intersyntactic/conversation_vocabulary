/// A connector's answer to a request to draw a post or a card: what it
/// drew, or a refusal to draw it.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;

import 'post_message_parts.dart';
import 'refused.dart';

/// What a connector's drawing program answers to the flight director's
/// [drawingRequest], in [trajectory]: a [DrawnPost], a [DrawnApprovalCard],
/// or a [RefusedToDraw] when it can't be drawn for its platform. The request
/// grants nothing; the flight director decides once it has the drawing. It
/// takes the first answer to a request, of any kind, and refuses any later
/// one.
sealed class AnswerToDrawingRequest {
  const AnswerToDrawingRequest();

  /// [json] read back as [toJson] wrote it: a refusal when it has `refused`,
  /// a card when it has `card`, a post otherwise. A [JsonFieldException]
  /// naming the path to the fault for anything else.
  factory AnswerToDrawingRequest.fromJson(JsonValue json) =>
      json.asObject().strictly(
        (r) => r.has('refused')
            ? RefusedToDraw._read(r)
            : r.has('card')
            ? DrawnApprovalCard._read(r)
            : DrawnPost._read(r),
      );

  TrajectoryId get trajectory;

  /// The logbook entry that asked for the drawing.
  EntryId get drawingRequest;

  JsonObject toJson();
}

TrajectoryId _readTrajectory(RecordingJsonReader r) => parsedOrRefused(
  r.value('trajectory'),
  TrajectoryId.parse,
  WantedValue.trajectoryId,
);

EntryId _readDrawingRequest(RecordingJsonReader r) => parsedOrRefused(
  r.value('drawingRequest'),
  EntryId.parse,
  WantedValue.entryId,
);

/// Why a connector refused to draw: a closed set, so a refusal tells the
/// agent which of a few reasons held, with the numbers that explain it, and
/// nothing more.
sealed class WhyNotDrawn {
  const WhyNotDrawn();

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything else.
  factory WhyNotDrawn.fromJson(JsonValue json) => json.asObject().strictly((r) {
    if (r.has('tooManyMessages')) {
      return TooManyMessages.of(r.integer('tooManyMessages')) ??
          refused(json.path, WantedValue.whyNotDrawn);
    }
    if (r.has('tooLong')) {
      return r
          .object('tooLong')
          .strictly(
            (t) =>
                TooLong.of(
                  length: t.integer('length'),
                  most: t.integer('most'),
                ) ??
                refused(json.path, WantedValue.whyNotDrawn),
          );
    }
    if (r.has('unknownShape') && r.object('unknownShape').isEmpty) {
      return const UnknownShape();
    }
    refused(json.path, WantedValue.whyNotDrawn);
  });

  /// This reason as JSON, an object with one field:
  ///
  ///     {"tooManyMessages": <messages>}
  ///     {"tooLong": {"length": <int>, "most": <int>}}
  ///     {"unknownShape": {}}
  JsonObject toJson();

  @override
  bool operator ==(Object other) =>
      other is WhyNotDrawn && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;

  @override
  String toString() => 'WhyNotDrawn(${toJson()})';
}

/// The post would take [messages] messages, more than its shape allows. The
/// limit isn't here, since the flight director knows it.
final class TooManyMessages extends WhyNotDrawn {
  const TooManyMessages._(this.messages);

  /// Null when [messages] is below 2, since one is never too many.
  static TooManyMessages? of(int messages) =>
      messages < 2 ? null : TooManyMessages._(messages);

  final int messages;

  @override
  JsonObject toJson() => JsonObject.of({'tooManyMessages': messages});
}

/// A text is [length] long and the platform takes [most], both in the
/// connector's own units, for a platform where a longer text can't become
/// more messages.
final class TooLong extends WhyNotDrawn {
  const TooLong._(this.length, this.most);

  /// Null unless [length] is over [most] and [most] is 0 or more.
  static TooLong? of({required int length, required int most}) =>
      most < 0 || length <= most ? null : TooLong._(length, most);

  final int length;
  final int most;

  @override
  JsonObject toJson() => JsonObject.of({
    'tooLong': {'length': length, 'most': most},
  });
}

/// The connector can't draw for the shape the request names, such as a
/// variant signed off after the connector was built.
final class UnknownShape extends WhyNotDrawn {
  const UnknownShape();

  @override
  JsonObject toJson() =>
      JsonObject.of({'unknownShape': const <String, Object?>{}});
}

/// A connector's refusal to draw what [drawingRequest] asked for, for [why].
/// The flight director turns it into a deny carrying [why], so the agent
/// hears its post didn't go and why.
final class RefusedToDraw extends AnswerToDrawingRequest {
  const RefusedToDraw({
    required this.trajectory,
    required this.drawingRequest,
    required this.why,
  });

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write.
  factory RefusedToDraw.fromJson(JsonValue json) =>
      json.asObject().strictly(_read);

  static RefusedToDraw _read(RecordingJsonReader r) => RefusedToDraw(
    trajectory: _readTrajectory(r),
    drawingRequest: _readDrawingRequest(r),
    why: WhyNotDrawn.fromJson(r.value('refused')),
  );

  @override
  final TrajectoryId trajectory;

  @override
  final EntryId drawingRequest;

  final WhyNotDrawn why;

  /// This refusal as JSON:
  ///
  ///     {"trajectory": <id>, "drawingRequest": <entry id>, "refused": <why>}
  @override
  JsonObject toJson() => JsonObject.of({
    'trajectory': trajectory.hex,
    'drawingRequest': drawingRequest.hex,
    'refused': why.toJson(),
  });

  @override
  bool operator ==(Object other) =>
      other is RefusedToDraw &&
      other.trajectory == trajectory &&
      other.drawingRequest == drawingRequest &&
      other.why == why;

  @override
  int get hashCode => Object.hash(trajectory, drawingRequest, why);

  @override
  String toString() =>
      'RefusedToDraw(${trajectory.hex}, ${drawingRequest.hex}, $why)';
}

/// What goes in the places of each message of a post, in order, drawn by the
/// platform's connector for [drawingRequest], in [trajectory].
///
/// It holds contents alone, by place: no message, address, method, account,
/// setting or pinned value, so a drawing program can't name where a post
/// goes or what kind of message it is. Our side writes each message from the
/// shape (`OrdinaryPostGrant.of`). Nothing checks the contents. The flight
/// director takes only the first answer to a request, so a second drawer
/// can't race other contents in; and it refuses a drawing whose [trajectory]
/// isn't the request's, which catches a crossed wire.
final class DrawnPost extends AnswerToDrawingRequest {
  DrawnPost._(
    this.trajectory,
    this.drawingRequest,
    Iterable<MessageContents> contents,
  ) : contents = List.unmodifiable(contents);

  /// The [contents] of each message drawn for [drawingRequest]; null when
  /// there are none.
  static DrawnPost? of({
    required TrajectoryId trajectory,
    required EntryId drawingRequest,
    required List<MessageContents> contents,
  }) => contents.isEmpty
      ? null
      : DrawnPost._(trajectory, drawingRequest, contents);

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write, or for no
  /// messages.
  factory DrawnPost.fromJson(JsonValue json) => json.asObject().strictly(_read);

  static DrawnPost _read(RecordingJsonReader r) {
    final contents = r.value('contents');
    return DrawnPost.of(
          trajectory: _readTrajectory(r),
          drawingRequest: _readDrawingRequest(r),
          contents: [
            for (final one in contents.asList()) MessageContents.fromJson(one),
          ],
        ) ??
        refused(contents.path, WantedValue.oneOrMoreMessages);
  }

  @override
  final TrajectoryId trajectory;

  /// The logbook entry that asked for these contents.
  @override
  final EntryId drawingRequest;

  final List<MessageContents> contents;

  /// This drawing as JSON:
  ///
  ///     {"trajectory": <id>, "drawingRequest": <entry id>,
  ///      "contents": [{<place name>: <any JSON>, ...}, ...]}
  @override
  JsonObject toJson() => JsonObject.of({
    'trajectory': trajectory.hex,
    'drawingRequest': drawingRequest.hex,
    'contents': [for (final one in contents) one.toJson()],
  });

  @override
  bool operator ==(Object other) =>
      other is DrawnPost && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;

  /// The trajectory, the request and how many messages, never what is in
  /// them.
  @override
  String toString() =>
      'DrawnPost(${trajectory.hex}, ${drawingRequest.hex}, '
      '${contents.length} messages)';
}

/// The whole JSON [body] of an approval card, drawn by the platform's
/// connector for [drawingRequest], in [trajectory], with a mark where each
/// button's secret goes. The flight director grants it only when every part
/// is what the card's shape and texts say (`ApprovalCardGrant.of`).
final class DrawnApprovalCard extends AnswerToDrawingRequest {
  const DrawnApprovalCard({
    required this.trajectory,
    required this.drawingRequest,
    required this.body,
  });

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write.
  factory DrawnApprovalCard.fromJson(JsonValue json) =>
      json.asObject().strictly(_read);

  static DrawnApprovalCard _read(RecordingJsonReader r) => DrawnApprovalCard(
    trajectory: _readTrajectory(r),
    drawingRequest: _readDrawingRequest(r),
    body: r.object('card'),
  );

  @override
  final TrajectoryId trajectory;

  /// The logbook entry that asked for this card.
  @override
  final EntryId drawingRequest;

  final JsonObject body;

  /// This drawing as JSON:
  ///
  ///     {"trajectory": <id>, "drawingRequest": <entry id>, "card": <object>}
  @override
  JsonObject toJson() => JsonObject.of({
    'trajectory': trajectory.hex,
    'drawingRequest': drawingRequest.hex,
    'card': body,
  });

  @override
  bool operator ==(Object other) =>
      other is DrawnApprovalCard && other.toJson() == toJson();

  @override
  int get hashCode => toJson().hashCode;

  /// The trajectory and the request, never the card's text.
  @override
  String toString() =>
      'DrawnApprovalCard(${trajectory.hex}, ${drawingRequest.hex})';
}
