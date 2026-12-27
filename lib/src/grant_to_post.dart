import 'dart:convert' show jsonEncode;

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

import 'drawn_post.dart';
import 'escape_table.dart';
import 'post_content.dart';
import 'post_endpoint.dart';
import 'post_shape.dart';
import 'posted_message.dart';
import 'server_assigned_message_id.dart';
import 'refused.dart';
import 'shape_names.dart';
import 'stream_position.dart';

/// The content type of every post request: JSON with its charset. One
/// value, so whoever builds a post from its grant sends the same bytes.
final postContentType = ContentType.parse('application/json; charset=utf-8')!;
// a well-formed media type

/// A post the flight director granted: [drawn]'s bodies, each sent as one
/// POST to the address [shape] and [to] fill in, as [asAccount], following
/// no redirect, and read by the shape's [CreationReadingRule].
///
/// Made only by [of], which is the check, and the logbook keeps only what
/// [of] was given, so whoever reads it back builds the same requests
/// through the same check.
final class GrantToPost {
  GrantToPost._(
    this.shape,
    this.to,
    this.asAccount,
    this.content,
    this.drawn,
    this.streamPosition,
    Iterable<GrantedRequest> requests,
  ) : requests = List.unmodifiable(requests);

  /// [drawn] granted as [asAccount] to post [content] to [to], or null
  /// unless every check holds:
  ///
  /// - [to] is an endpoint of [shape]'s platform, and its pins are exactly
  ///   the ones [shape] needs, a pinned base within the shape's;
  /// - [drawn] is for [trajectory], and has at most the shape's
  ///   [PostShape.maxRequestsPerPost] bodies;
  /// - each body fits the shape's body template, with every pinned value
  ///   equal to [to]'s and every trajectory id equal to [trajectory]'s hex;
  /// - each text slot is no longer than its `maxLength` in UTF-16 code
  ///   units, not empty when it says `nonEmpty`, and EQUAL to its escape
  ///   table applied to a contiguous run of [content]'s text or of its
  ///   footer, never straddling the two, after `\r\n` and `\r` become `\n`;
  ///   or, when [shape] has a [PostShape.footerJoin], of the text, that join
  ///   and the footer as one.
  ///
  /// There is no rule about order or fidelity: a drawing may drop, reorder
  /// or repeat text, which the connector's own tests answer for.
  static GrantToPost? of({
    required PostShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required PostContent content,
    required DrawnPost drawn,
    StreamPosition? streamPosition,
  }) {
    if (to.platform != shape.platform ||
        !shape.admitsPins(to.pinMap) ||
        drawn.trajectory != trajectory ||
        drawn.bodies.length > shape.maxRequestsPerPost) {
      return null;
    }
    final address = shape.address.filledIn(to.pinned);
    if (address == null) return null;
    final check = _BodyCheck(shape, to, trajectory, streamPosition, content);
    final body = shape.templates[shape.body]!; // PostShape.of resolves it
    if (!drawn.bodies.every((b) => check.fitsBody(body, b))) return null;
    final requests = <GrantedRequest>[];
    for (final b in drawn.bodies) {
      // Never null: a fitting body holds only the shape's checked literals
      // and approved text, all interchange text.
      final text = TextRequestBody.of(jsonEncode(b), postContentType);
      if (text == null) return null;
      requests.add(
        GrantedRequest.under(
          ProposedRequest.change(
            address.origin,
            method: ChangingMethod.post,
            path: address.path,
            account: asAccount,
            body: text,
            keep: BodyToKeep.text,
          ),
          const FollowsNoRedirect(),
          keeps: shape.response.keeps,
        )!, // FollowsNoRedirect is granted to any request, and a rule's
        // KeepsJsonFields to any that keeps text, as this one does.
      );
    }
    return GrantToPost._(
      shape,
      to,
      asAccount,
      content,
      drawn,
      streamPosition,
      requests,
    );
  }

  /// [json] read back as [toJson] wrote it, through [of], so a reader builds
  /// exactly the requests the flight director granted. A
  /// [JsonFieldException] naming the path to the fault for anything
  /// [toJson] doesn't write, or for a grant [of] refuses.
  factory GrantToPost.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final drawn = DrawnPost.fromJson(r.value('drawn'));
    return GrantToPost.of(
          shape: PostShape.fromJson(r.value('shape')),
          to: decodePostEndpoint(r.value('to')),
          asAccount: parsedOrRefused(
            r.value('asAccount'),
            Account.parse,
            WantedValue.account,
          ),
          trajectory: drawn.trajectory,
          content: decodePostContent(r.value('content')),
          drawn: drawn,
          streamPosition: r.has('streamPosition')
              ? _decodeStreamPosition(r.value('streamPosition'))
              : null,
        ) ??
        refused(json.path, WantedValue.grantToPost);
  });

  /// The shape the post was granted under: the one the agency's rules name
  /// for [to]'s platform.
  final PostShape shape;

  /// The trajectory's own endpoint, never one a proposal names.
  final PostEndpoint to;

  /// The account the rules let a post to [to] go as.
  final Account asAccount;

  /// What was approved: every text slot is a run of it.
  final PostContent content;

  /// What the connector drew, as [of] checked it.
  final DrawnPost drawn;

  /// The streamed piece's position every `streamPosition` slot holds; null
  /// for a post that isn't a streamed piece, whose shape then may have no
  /// such slot.
  final StreamPosition? streamPosition;

  /// What is sent, in order: the only requests a driver may send.
  final List<GrantedRequest> requests;

  /// How each response is read: the shape's rule.
  CreationReadingRule get readingRule => shape.response;

  /// This grant as the logbook holds it, never the requests built from it,
  /// which [GrantToPost.fromJson] builds again through [of]:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "content": <post content>,
  ///      "drawn": <drawn post>, "streamPosition": <position>?}
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'content': encodePostContent(content),
    'drawn': drawn.toJson(),
    'streamPosition': ?streamPosition?.toJson(),
  });

  /// What [sent], the outcome of each of [requests] in order, posted:
  /// [readingRule]'s reading, each id it read a message as. Fewer outcomes
  /// than [requests] is a post that stopped partway, even when every one
  /// sent posted, since the rest were never sent, unless [readingRule]
  /// found that nothing ran: that [NothingRan] is returned as it is.
  ///
  /// Throws an [ArgumentError] when [sent] holds more outcomes than
  /// [requests]: a driver sends only a grant's requests, so that can only be
  /// a fault in the driver, and no outcome is made up for it.
  Outcome<List<PostedMessage>> outcomeOf(List<Outcome<WebResponse>> sent) {
    final granted = requests.length;
    if (sent.length > granted) {
      throw ArgumentError.value(
        sent.length,
        'sent',
        'more outcomes than the $granted requests granted',
      );
    }
    final read = readingRule.outcomeOf(sent);
    if (sent.length == granted) return _postedMessages(read, _posted);
    final first = sent.length + 1;
    final unsent = first == granted
        ? 'request $granted of $granted has no outcome'
        : 'requests $first to $granted of $granted have no outcome';
    return _postedMessages(switch (read) {
      NothingRan() => read,
      Ran(:final output) => StoppedPartway(
        why: unsent,
        done: output,
        whatWouldFixIt: null,
      ),
      StoppedPartway(:final why, :final done, :final whatWouldFixIt) =>
        StoppedPartway(
          why: '$why; $unsent',
          done: done,
          whatWouldFixIt: whatWouldFixIt,
        ),
    }, _posted);
  }

  /// The message [id] names, or null when it isn't a message id.
  PostedMessage? _posted(CreatedId id) =>
      switch (ServerAssignedMessageId.parse(id.value)) {
        final id? => PostedMessage.answering(to, id),
        null => null,
      };
}

/// [json] read back as [StreamPosition.toJson] wrote it.
StreamPosition _decodeStreamPosition(JsonValue json) =>
    json.asObject().strictly(
      (r) =>
          StreamPosition.of(
            parsedOrRefused(
              r.value('call'),
              EntryId.parse,
              WantedValue.entryId,
            ),
            r.integer('seq'),
          ) ??
          refused(json.path, WantedValue.streamPosition),
    );

/// The strings a text slot of [shape] is cut from for [content], each read
/// with `\r\n` and `\r` as `\n`: the text and the footer as two, so no run
/// straddles them; or, when [shape] has a [PostShape.footerJoin], the text,
/// the join and the footer as one; or the text alone when there is no
/// footer. [GrantToPost.of] checks every slot against these, so a drawing
/// program that cuts from them cuts what the check accepts.
List<String> textSlotSources(PostShape shape, PostContent content) => switch ((
  content.footer,
  shape.footerJoin,
)) {
  (final footer?, final join?) => [
    withLineFeeds(content.text.value) + join.text + withLineFeeds(footer.value),
  ],
  (final footer?, null) => [
    withLineFeeds(content.text.value),
    withLineFeeds(footer.value),
  ],
  (null, _) => [withLineFeeds(content.text.value)],
};

/// Whether a drawn body fits a shape, for one grant.
final class _BodyCheck {
  _BodyCheck(
    this._shape,
    this._to,
    this._trajectory,
    this._position,
    PostContent content,
  ) : _sources = textSlotSources(_shape, content);

  final PostShape _shape;
  final PostEndpoint _to;
  final TrajectoryId _trajectory;
  final StreamPosition? _position;

  /// What each text slot must be a run of: see [textSlotSources].
  final List<String> _sources;

  /// Each source escaped by each table, made when a slot first needs it.
  final _escaped = <EscapeTableName, List<EscapedText>>{};

  /// Each node already asked about a place in the body being checked, and
  /// the answer, so every pair is worked out once: a list item tried against
  /// every template, nested, would otherwise cost time exponential in its
  /// depth.
  final _answered = <(BodyNode, String), bool>{};

  /// Whether [value], one whole request body, fits [node].
  bool fitsBody(BodyNode node, JsonValue value) {
    _answered.clear();
    return _fits(node, value, '');
  }

  /// Whether [value], at [place] in the body, fits [node]. [place] names
  /// the value's position from the body's top, a key by its length and
  /// text so no two places share a name.
  bool _fits(BodyNode node, JsonValue value, String place) =>
      _answered[(node, place)] ??= switch (node) {
        LiteralNode(value: final literal) => value == literal,
        ObjectNode(:final fields) => switch (_objectOf(value)) {
          final object? =>
            object.length == fields.length &&
                _literalsFirst(fields).every((field) {
                  final found = object.valueAtKeyFromData(field.key);
                  return found != null &&
                      _fits(
                        field.value,
                        found,
                        '$place/${field.key.length}:${field.key}',
                      );
                }),
          null => false,
        },
        ListNode(:final items, :final min, :final max) => switch (_listOf(
          value,
        )) {
          final list? =>
            list.length >= min &&
                list.length <= max &&
                list.indexed.every(
                  (item) => items.any(
                    (name) =>
                        _fits(_template(name), item.$2, '$place[${item.$1}]'),
                  ),
                ),
          null => false,
        },
        PinnedNode(:final name) => _stringOf(value) == _to.pinned(name),
        TextNode() => switch (_stringOf(value)) {
          final slot? => _holdsText(node, slot),
          null => false,
        },
        TrajectoryNode() => _stringOf(value) == _trajectory.hex,
        StreamPositionNode() => switch ((_position, _objectOf(value))) {
          (final position?, final object?) => object == position.toJson(),
          _ => false,
        },
        TemplateNode(:final name) => _fits(_template(name), value, place),
      };

  BodyNode _template(TemplateName name) =>
      _shape.templates[name]!; // PostShape.of resolves every name

  bool _holdsText(TextNode node, String slot) {
    if (slot.length > node.maxLength || (node.nonEmpty && slot.isEmpty)) {
      return false;
    }
    final escaped = _escaped.putIfAbsent(node.escape, () {
      final table = _shape.escapeTables[node.escape]!; // resolved by of
      return [for (final source in _sources) table.escape(source)];
    });
    return escaped.any((source) => source.holdsRun(slot));
  }
}

/// [value]'s text when it is a string.
String? _stringOf(JsonValue value) => switch (value) {
  JsonString(:final value) => value,
  JsonNumber() ||
  JsonBoolean() ||
  JsonNull() ||
  JsonList() ||
  JsonObject() => null,
};

/// [value] when it is an object.
JsonObject? _objectOf(JsonValue value) => switch (value) {
  final JsonObject object => object,
  JsonString() ||
  JsonNumber() ||
  JsonBoolean() ||
  JsonNull() ||
  JsonList() => null,
};

/// [value] when it is a list.
JsonList? _listOf(JsonValue value) => switch (value) {
  final JsonList list => list,
  JsonString() ||
  JsonNumber() ||
  JsonBoolean() ||
  JsonNull() ||
  JsonObject() => null,
};

/// [fields] with literal ones first, so a body of the wrong kind, such as a
/// card element of another `type`, is turned away before its text is
/// searched.
Iterable<MapEntry<String, BodyNode>> _literalsFirst(
  Map<String, BodyNode> fields,
) => [
  ...fields.entries.where((f) => f.value is LiteralNode),
  ...fields.entries.where((f) => f.value is! LiteralNode),
];

/// [created] with each id turned into a message by [posted]. An id [posted]
/// refuses (null) was still posted, so it turns [Ran] into [StoppedPartway]
/// and is named in `why` by its length, and every other message read is
/// kept; a `done` that can't be told stays null; [NothingRan] passes
/// through.
Outcome<List<PostedMessage>> _postedMessages(
  Outcome<List<CreatedId>> created,
  PostedMessage? Function(CreatedId id) posted,
) {
  final List<CreatedId> ids;
  final String? why;
  final WhatWouldFixIt? whatWouldFixIt;
  switch (created) {
    case NothingRan():
      return created;
    case Ran(:final output):
      (ids, why, whatWouldFixIt) = (output, null, null);
    case StoppedPartway(
      done: null,
      why: final stopped,
      whatWouldFixIt: final fix,
    ):
      return StoppedPartway(why: stopped, done: null, whatWouldFixIt: fix);
    case StoppedPartway(
      :final done?,
      why: final stopped,
      whatWouldFixIt: final fix,
    ):
      (ids, why, whatWouldFixIt) = (done, stopped, fix);
  }
  final messages = <PostedMessage>[];
  final refused = <String>[];
  for (final id in ids) {
    switch (posted(id)) {
      case final message?:
        messages.add(message);
      case null:
        refused.add(_namedId(id));
    }
  }
  if (why == null && refused.isEmpty) return Ran(List.unmodifiable(messages));
  return StoppedPartway(
    why: [?why, for (final id in refused) 'not a message id: $id'].join('; '),
    done: List.unmodifiable(messages),
    whatWouldFixIt: whatWouldFixIt,
  );
}

/// [id] as a `why` names it: by its length only, since the id is the
/// service's text and a `why` reaches log lines.
String _namedId(CreatedId id) => 'one of ${id.value.length} characters';
