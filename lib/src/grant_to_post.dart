import 'dart:convert' show jsonEncode;

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

import 'approval_card_secret.dart';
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
import 'text_in_parts.dart';

/// The content type of every post request: JSON with its charset. One
/// value, so whoever builds a post from its grant sends the same bytes.
final postContentType = ContentType.parse('application/json; charset=utf-8')!;
// a well-formed media type

/// A post the flight director granted: [drawn]'s bodies, carried by the
/// shape's [driver] as [sending] says, as web requests to the address
/// [shape] and [to] fill in, as [asAccount], or as bodies to the
/// conversation [to] pins.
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
    this.cardSecrets,
    this.sending,
  );

  /// [drawn] granted as [asAccount] to post [content] to [to], or null
  /// unless every check holds:
  ///
  /// - [content] is a card only when [shape] is a card shape, and has
  ///   [cardSecrets] exactly when it is a card, each body then holding
  ///   each button's secret exactly once;
  /// - [to] is an endpoint of [shape]'s platform, and its pins are exactly
  ///   the ones [shape] needs, a pinned base within the shape's;
  /// - [drawn] is for [trajectory], and has at most the shape's
  ///   [PostShape.maxRequestsPerPost] bodies;
  /// - each body fits the shape's body template, with every pinned value
  ///   equal to [to]'s and every trajectory id equal to [trajectory]'s hex;
  /// - each text slot is no longer than its `maxLength` in UTF-16 code
  ///   units, not empty when it says `nonEmpty`, and EQUAL to its escape
  ///   table applied to a contiguous run of one of the strings
  ///   [textSlotSources] gives for the slot's source: a post's text or
  ///   footer, never straddling the two unless [shape] has a
  ///   [PostShape.footerJoin]; or, for a card, the WHOLE of the one card
  ///   text the slot names, so the agent's `why` never fills a slot meant
  ///   for the flight director's;
  /// - a card text the shape shows in parts is there whole: exactly the
  ///   parts `textInParts` makes, in order, and no more than its place's
  ///   `max`, so a drawing never chooses where a text is cut.
  ///
  /// There is no rule about order or fidelity: a drawing may drop, reorder
  /// or repeat text, which the connector's own tests answer for.
  static GrantToPost? of({
    required PostShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required ApprovedText content,
    required DrawnPost drawn,
    StreamPosition? streamPosition,
    ApprovalCardSecrets? cardSecrets,
  }) {
    if (to.platform != shape.platform ||
        !shape.admitsPins(to.pinMap) ||
        drawn.trajectory != trajectory ||
        drawn.bodies.length > shape.maxRequestsPerPost) {
      return null;
    }
    // A card goes only under a card shape, which PostShape.of makes show
    // its account and change in every body.
    if (content is ApprovalCardContent &&
        !shape.textSlots.any((slot) => slot.source != TextSource.post)) {
      return null;
    }
    if ((content is ApprovalCardContent) != (cardSecrets != null)) return null;
    final check = _BodyCheck(shape, to, trajectory, streamPosition, content);
    final body = shape.templates[shape.body]!; // PostShape.of resolves it
    if (!drawn.bodies.every((b) => check.fitsBody(body, b))) return null;
    final bodies = <JsonObject>[];
    for (final b in drawn.bodies) {
      final sent = cardSecrets == null ? b : _withSecrets(b, cardSecrets);
      if (sent == null) return null;
      bodies.add(sent);
    }
    final PostSending sending;
    switch (shape.delivery) {
      case PostAsWebRequests(:final address, :final response):
        final filled = address.filledIn(to.pinned);
        if (filled == null) return null;
        final requests = <GrantedRequest>[];
        for (final b in bodies) {
          // Never null: a fitting body holds only the shape's checked
          // literals and approved text, all interchange text.
          final text = TextRequestBody.of(jsonEncode(b), postContentType);
          if (text == null) return null;
          requests.add(
            GrantedRequest.under(
              ProposedRequest.change(
                filled.origin,
                method: ChangingMethod.post,
                path: filled.path,
                account: asAccount,
                body: text,
                keep: BodyToKeep.text,
              ),
              const FollowsNoRedirect(),
              keeps: response.keeps,
            )!, // FollowsNoRedirect is granted to any request, and a rule's
            // KeepsJsonFields to any that keeps text, as this one does.
          );
        }
        sending = PostSentAsWebRequests._(to, requests, response);
      case BodiesToPinnedConversation(:final conversation):
        sending = PostBodiesToConversation._(
          to,
          PinnedConversation._(to.pinned(conversation)!), // admitsPins: there
          bodies,
        );
    }
    return GrantToPost._(
      shape,
      to,
      asAccount,
      content,
      drawn,
      streamPosition,
      cardSecrets,
      sending,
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
          content: decodeApprovedText(r.value('content')),
          drawn: drawn,
          streamPosition: r.has('streamPosition')
              ? _decodeStreamPosition(r.value('streamPosition'))
              : null,
          cardSecrets: r.has('cardSecrets')
              ? ApprovalCardSecrets.fromJson(r.value('cardSecrets'))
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

  /// What was approved: every text slot is a run of the part its source
  /// names.
  final ApprovedText content;

  /// What the connector drew, as [of] checked it.
  final DrawnPost drawn;

  /// The streamed piece's position every `streamPosition` slot holds; null
  /// for a post that isn't a streamed piece, whose shape then may have no
  /// such slot.
  final StreamPosition? streamPosition;

  /// The secrets an approval card's buttons carry; null for a post. They are
  /// in [sending]'s bodies and in [toJson], since a reader rebuilds those
  /// bodies, and nowhere else: [drawn] holds a mark in each one's place.
  final ApprovalCardSecrets? cardSecrets;

  /// How the post leaves: the only requests, or bodies, its driver may
  /// send.
  final PostSending sending;

  /// The driver the post is addressed to: the shape's.
  DriverName get driver => shape.driver;

  /// This grant as the logbook holds it, never the requests built from it,
  /// which [GrantToPost.fromJson] builds again through [of]:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "content": <approved text>,
  ///      "drawn": <drawn post>, "streamPosition": <position>?,
  ///      "cardSecrets": {"approve": <hex>, "refuse": <hex>}?}
  ///
  /// A card's JSON holds its secrets, so it must never reach the model or a
  /// log: see [ApprovalCardSecret].
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'content': encodeApprovedText(content),
    'drawn': drawn.toJson(),
    'streamPosition': ?streamPosition?.toJson(),
    'cardSecrets': ?cardSecrets?.toJson(),
  });
}

/// How a granted post leaves: as web requests ([PostSentAsWebRequests]), or
/// as bodies its driver hands to a pinned conversation
/// ([PostBodiesToConversation]).
sealed class PostSending {
  const PostSending();
}

/// The post as [requests], sent in order, each response read by
/// [readingRule].
final class PostSentAsWebRequests extends PostSending {
  PostSentAsWebRequests._(
    this._to,
    Iterable<GrantedRequest> requests,
    this.readingRule,
  ) : requests = List.unmodifiable(requests);

  final PostEndpoint _to;

  /// What is sent, in order: the only requests a driver may send.
  final List<GrantedRequest> requests;

  /// How each response is read: the shape's rule.
  final CreationReadingRule readingRule;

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
        final id? => PostedMessage.answering(_to, id),
        null => null,
      };
}

/// The post as [bodies], in order, which its driver hands to the
/// conversation [conversation] names; no web request is made.
final class PostBodiesToConversation extends PostSending {
  PostBodiesToConversation._(
    this._to,
    this.conversation,
    Iterable<JsonObject> bodies,
  ) : bodies = List.unmodifiable(bodies);

  final PostEndpoint _to;

  /// The conversation the endpoint pins, where the driver hands [bodies].
  final PinnedConversation conversation;

  /// The bodies the grant checked, each a JSON object.
  final List<JsonObject> bodies;

  /// The message this post became once its driver delivered it, named by
  /// [allow], the logbook entry that allowed it, as the driver names the
  /// message to the conversation; null unless the post is one body, since
  /// two bodies under one entry would be two messages with one name.
  PostedMessage? postedAs(EntryId allow) => bodies.length == 1
      ? PostedMessage.answering(
          _to,
          ServerAssignedMessageId.parse(allow.hex)!, // 64 hex characters
        )
      : null;
}

/// A conversation as an endpoint pins it, for a post handed to it with no
/// web request. Made only by [GrantToPost.of], from the endpoint the relay
/// vouched for, so it names nothing a drawing chose.
final class PinnedConversation {
  const PinnedConversation._(this.value);

  /// The conversation's id, as the endpoint pins it.
  final String value;

  @override
  bool operator ==(Object other) =>
      other is PinnedConversation && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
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

/// The strings a text slot of [shape] whose source is [source] is cut from,
/// for [content], each read with `\r\n` and `\r` as `\n`; null when
/// [content] has no such text, as a card has no post text.
///
/// For a post's [TextSource.post]: the text and the footer as two, so no
/// run straddles them; or, when [shape] has a [PostShape.footerJoin], the
/// text, the join and the footer as one; or the text alone when there is
/// no footer. For a card's: the one text the source names.
/// [GrantToPost.of] checks every slot against these, so a drawing program
/// that cuts from them cuts what the check accepts.
List<String>? textSlotSources(
  PostShape shape,
  ApprovedText content,
  TextSource source,
) => switch ((source, content)) {
  (TextSource.post, PostContent(:final text, :final footer)) => switch ((
    footer,
    shape.footerJoin,
  )) {
    (final footer?, final join?) => [
      withLineFeeds(text.value) + join.text + withLineFeeds(footer.value),
    ],
    (final footer?, null) => [
      withLineFeeds(text.value),
      withLineFeeds(footer.value),
    ],
    (null, _) => [withLineFeeds(text.value)],
  },
  (TextSource.why, ApprovalCardContent(:final why)) => [
    withLineFeeds(why.value),
  ],
  (TextSource.whatItDoes, ApprovalCardContent(:final whatItDoes)) => [
    withLineFeeds(whatItDoes.value),
  ],
  (TextSource.change, ApprovalCardContent(:final change)) => [
    withLineFeeds(change.value),
  ],
  _ => null,
};

/// Whether each text of [card] that [shape] has slots for fits at least one
/// of them whole, escaped, in one slot or in parts. When false, no drawing
/// can show the card, so the agent can be told before one is asked for.
/// When true, a drawing may still be refused as too long: a platform may
/// limit a whole message, which its connector measures and a shape doesn't
/// say.
bool cardTextsFitSlots(PostShape shape, ApprovalCardContent card) {
  final fits = <TextSource, bool>{};
  for (final slot in shape.textSlots) {
    final texts = textSlotSources(shape, card, slot.source);
    if (texts == null) return false; // a post's slot shows no card
    fits[slot.source] =
        (fits[slot.source] ?? false) ||
        texts.every(
          (text) => switch (slot.maxParts) {
            null => slot.escape.escape(text).text.length <= slot.maxLength,
            final most => switch (textInParts(
              text,
              slot.escape,
              slot.maxLength,
            )) {
              final parts? => parts.length <= most,
              null => false,
            },
          },
        );
  }
  return fits.isNotEmpty && !fits.containsValue(false);
}

/// [body], which fits a card shape, with each mark a [CardSecretNode] left
/// replaced by its button's secret; null unless each button's is there
/// exactly once. [PostShape.of] lets nothing but that node spell a mark in a
/// card, so no text or literal is ever replaced.
JsonObject? _withSecrets(JsonObject body, ApprovalCardSecrets secrets) {
  final marks = {
    for (final button in CardButton.values)
      CardSecretNode(button).mark: secrets[button].hex,
  };
  final placed = <String>[];
  String? secretFor(JsonObject object) {
    final secret = marks[object];
    if (secret != null) placed.add(secret);
    return secret;
  }

  Object? filled(JsonValue json) => switch (json) {
    final JsonObject object =>
      secretFor(object) ??
          {
            for (final (:key, :value, where: _) in object.decodedFields(filled))
              key: value,
          },
    final JsonList list => [for (final item in list) filled(item)],
    JsonString() ||
    JsonNumber() ||
    JsonBoolean() ||
    JsonNull() => json.toJson(),
  };
  final sent = JsonObject.of({
    for (final (:key, :value, where: _) in body.decodedFields(filled))
      key: value,
  });
  return placed.length == marks.length && placed.toSet().length == marks.length
      ? sent
      : null;
}

/// Whether a drawn body fits a shape, for one grant.
final class _BodyCheck {
  _BodyCheck(
    this._shape,
    this._to,
    this._trajectory,
    this._position,
    this._content,
  );

  final PostShape _shape;
  final PostEndpoint _to;
  final TrajectoryId _trajectory;
  final StreamPosition? _position;

  /// What every text slot is cut from: see [textSlotSources].
  final ApprovedText _content;

  /// The strings each source gives, escaped by each table, made when a slot
  /// first needs them.
  final _escaped = <(EscapeTableName, TextSource), List<EscapedText>>{};

  /// Each node already asked about a place in the body being checked, and
  /// the answer, so every pair is worked out once: a list item tried against
  /// every template, nested, would otherwise cost time exponential in its
  /// depth.
  final _answered = <(BodyNode, String, String?), bool>{};

  /// The parts of each text shown in parts, made when first needed; null
  /// when the text doesn't fit its place.
  final _parts = <TextInParts, List<String>?>{};

  /// Whether [value], one whole request body, fits [node].
  bool fitsBody(BodyNode node, JsonValue value) {
    _answered.clear();
    return _fits(node, value, '');
  }

  /// Whether [value], at [place] in the body, fits [node]. [place] names
  /// the value's position from the body's top, a key by its length and
  /// text so no two places share a name. [part] is what a [TextPartNode]
  /// must hold: the part of a card's text whose item this is in.
  bool _fits(BodyNode node, JsonValue value, String place, [String? part]) =>
      _answered[(node, place, part)] ??= switch (node) {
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
                        part,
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
        ListInOrderNode(:final places) => switch ((
          _listOf(value),
          _itemsOf(places),
        )) {
          (final list?, final items?) =>
            list.length == items.length &&
                list.indexed.every(
                  (item) => _fits(
                    _template(items[item.$1].template),
                    item.$2,
                    '$place[${item.$1}]',
                    items[item.$1].part ?? part,
                  ),
                ),
          _ => false,
        },
        TextPartNode() => part != null && _stringOf(value) == part,
        PinnedNode(:final name) => _stringOf(value) == _to.pinned(name),
        TextNode() => switch (_stringOf(value)) {
          final slot? => _holdsText(node, slot),
          null => false,
        },
        TrajectoryNode() => _stringOf(value) == _trajectory.hex,
        CardSecretNode(:final mark) => _objectOf(value) == mark,
        StreamPositionNode() => switch ((_position, _objectOf(value))) {
          (final position?, final object?) => object == position.toJson(),
          _ => false,
        },
        TemplateNode(:final name) => _fits(_template(name), value, place, part),
      };

  /// What each item of a list holding [places] must fit, and the part of a
  /// text it holds; null when a text doesn't fit its place.
  List<({TemplateName template, String? part})>? _itemsOf(
    List<PlaceInOrder> places,
  ) {
    final items = <({TemplateName template, String? part})>[];
    for (final place in places) {
      switch (place) {
        case OneItem(:final template):
          items.add((template: template, part: null));
        case TextInParts(:final template):
          final parts = _parts.putIfAbsent(place, () => _partsFor(place));
          if (parts == null) return null;
          items.addAll([
            for (final part in parts) (template: template, part: part),
          ]);
      }
    }
    return items;
  }

  List<String>? _partsFor(TextInParts place) {
    final text = textSlotSources(_shape, _content, place.source);
    if (text == null) return null;
    final slot = _shape.partSlot(place);
    final parts = textInParts(
      text.single, // a card's source is one text
      _shape.escapeTables[slot.escape]!, // resolved by of
      slot.maxLength,
    );
    return parts == null || parts.length > place.max ? null : parts;
  }

  BodyNode _template(TemplateName name) =>
      _shape.templates[name]!; // PostShape.of resolves every name

  bool _holdsText(TextNode node, String slot) {
    if (slot.length > node.maxLength || (node.nonEmpty && slot.isEmpty)) {
      return false;
    }
    final escaped = _escaped.putIfAbsent((node.escape, node.source), () {
      final table = _shape.escapeTables[node.escape]!; // resolved by of
      return [
        for (final source
            in textSlotSources(_shape, _content, node.source) ?? <String>[])
          table.escape(source),
      ];
    });
    return switch (node.source) {
      TextSource.post => escaped.any((source) => source.holdsRun(slot)),
      // A card shows each of its texts whole: a run of the flight
      // director's account could say the opposite of the account.
      TextSource.why ||
      TextSource.whatItDoes ||
      TextSource.change => escaped.any((source) => source.text == slot),
    };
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
