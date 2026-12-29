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
import 'card_body_node.dart';
import 'drawn_post.dart';
import 'escape_table.dart';
import 'post_address.dart';
import 'post_content.dart';
import 'post_endpoint.dart';
import 'post_shape.dart';
import 'posted_message.dart';
import 'server_assigned_message_id.dart';
import 'refusal_notice.dart';
import 'refused.dart';
import 'shape_names.dart';

/// The content type of every post request: JSON with its charset. One
/// value, so whoever builds a post from its grant sends the same bytes.
final postContentType = ContentType.parse('application/json; charset=utf-8')!;
// a well-formed media type

/// A message the flight director granted, a post ([OrdinaryPostGrant]), an
/// approval card ([ApprovalCardGrant]) or a notice ([NoticeGrant]): carried by the shape's [driver]
/// as [sending] says, as web requests to the address [shape] and [to] fill
/// in, as [asAccount], or as bodies to the conversation [to] pins.
///
/// Each kind is made only by its own `of`, and the logbook keeps only what
/// that was given, so whoever reads a grant back builds the same requests the
/// same way.
sealed class GrantToPost {
  const GrantToPost._(this.to, this.asAccount, this.trajectory, this.sending);

  /// [json] read back as [toJson] wrote it, through the `of` its shape's kind
  /// calls for, so a reader builds exactly the requests the flight director
  /// granted. A [JsonFieldException] naming the path to the fault for
  /// anything [toJson] doesn't write, or for a grant `of` refuses.
  factory GrantToPost.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final shapeJson = r.value('shape');
    final to = decodePostEndpoint(r.value('to'));
    final asAccount = parsedOrRefused(
      r.value('asAccount'),
      Account.parse,
      WantedValue.account,
    );
    switch (PostShape.fromJson(shapeJson)) {
      case final OrdinaryPostShape shape:
        final drawn = DrawnPost.fromJson(r.value('drawn'));
        return OrdinaryPostGrant.of(
              shape: shape,
              to: to,
              asAccount: asAccount,
              trajectory: drawn.trajectory,
              drawn: drawn,
            ) ??
            refused(json.path, WantedValue.ordinaryPostGrant);
      case final ApprovalCardShape shape:
        final drawn = DrawnApprovalCard.fromJson(r.value('drawn'));
        return ApprovalCardGrant.of(
              shape: shape,
              to: to,
              asAccount: asAccount,
              trajectory: drawn.trajectory,
              content: decodeApprovalCardContent(r.value('content')),
              drawn: drawn,
              cardSecrets: ApprovalCardSecrets.fromJson(r.value('cardSecrets')),
            ) ??
            refused(json.path, WantedValue.approvalCardGrant);
      case final NoticeShape shape:
        return NoticeGrant.of(
              shape: shape,
              to: to,
              asAccount: asAccount,
              trajectory: parsedOrRefused(
                r.value('trajectory'),
                TrajectoryId.parse,
                WantedValue.trajectoryId,
              ),
              notice: RefusalNotice.fromJson(r.value('notice')),
            ) ??
            refused(json.path, WantedValue.noticeGrant);
      case LiveTextShape():
        refused(shapeJson.path, WantedValue.shapeAGrantGoesUnder);
    }
  });

  /// The shape the message was granted under: the one the agency's rules
  /// name for [to]'s platform.
  PostShape get shape;

  /// The trajectory's own endpoint, never one a proposal names.
  final PostEndpoint to;

  /// The account the rules let a message to [to] go as.
  final Account asAccount;

  /// The trajectory the message is posted in.
  final TrajectoryId trajectory;

  /// How the message leaves: the only requests, or bodies, its driver may
  /// send.
  final PostSending sending;

  /// The driver the message is addressed to: the shape's.
  DriverName get driver => shape.driver;

  /// This grant as the logbook holds it, never the requests built from it,
  /// which [GrantToPost.fromJson] builds again.
  JsonObject toJson();
}

/// A post granted under an [OrdinaryPostShape]: our side wrote each message
/// from [shape], [to] and the contents [drawn] gives by place.
///
/// What a grant settles is where the post goes and what is fixed in it. It
/// says nothing about what the places hold, which nobody checks against what
/// the agent wrote, so it doesn't hold the agent's text.
final class OrdinaryPostGrant extends GrantToPost {
  const OrdinaryPostGrant._(
    this.shape,
    super.to,
    super.asAccount,
    super.trajectory,
    this.drawn,
    super.sending,
  ) : super._();

  /// [drawn] granted as [asAccount] to post to [to], or null unless [shape]
  /// admits [to] (its platform, and exactly the pins it needs, a pinned base
  /// within the shape's and a pinned segment one its `oneOf` lists, when it
  /// has one); [drawn] is for [trajectory]; and it has at most the shape's
  /// [OrdinaryPostShape.maxRequestsPerPost] messages, each filling exactly
  /// the places its message has, one that takes text with a string. Null too
  /// when the grant is deeper or larger than a logbook entry can hold.
  static OrdinaryPostGrant? of({
    required OrdinaryPostShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required DrawnPost drawn,
  }) {
    if (drawn.trajectory != trajectory) return null;
    final messages = shape.messages(
      to: to,
      trajectory: trajectory,
      contents: drawn.contents,
    );
    if (messages == null) return null;
    final sending = _sendingOf(shape, to, asAccount, messages);
    if (sending == null) return null;
    return _ifRecordable(
      OrdinaryPostGrant._(shape, to, asAccount, trajectory, drawn, sending),
    );
  }

  @override
  final OrdinaryPostShape shape;

  /// What the connector put in each place.
  final DrawnPost drawn;

  /// This grant as the logbook holds it:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "drawn": <drawn post>}
  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'drawn': drawn.toJson(),
  });
}

/// An approval card granted under an [ApprovalCardShape]: one message, every
/// part of it checked against [shape] and [content].
final class ApprovalCardGrant extends GrantToPost {
  const ApprovalCardGrant._(
    this.shape,
    super.to,
    super.asAccount,
    super.trajectory,
    this.content,
    this.drawn,
    this.cardSecrets,
    super.sending,
  ) : super._();

  /// [drawn] granted as [asAccount] to show [content] at [to], or null
  /// unless every check holds:
  ///
  /// - [shape] admits [to]: its platform, and exactly the pins it needs, a
  ///   pinned base within the shape's and a pinned segment one its `oneOf`
  ///   lists, when it has one;
  /// - [drawn] is for [trajectory];
  /// - its body fits the shape's body template, with every pinned value
  ///   equal to [to]'s and every trajectory id equal to [trajectory]'s hex;
  /// - each text slot is no longer than its `maxLength` in UTF-16 code
  ///   units, not empty when it says `nonEmpty`, and EQUAL to its escape
  ///   table applied to the WHOLE of the one card text the slot names
  ///   ([cardText]), so the agent's `why` never fills a slot meant for the
  ///   flight director's, and no slot shows part of a text;
  /// - it holds each button's mark exactly once, which that button's secret
  ///   then replaces.
  static ApprovalCardGrant? of({
    required ApprovalCardShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required ApprovalCardContent content,
    required DrawnApprovalCard drawn,
    required ApprovalCardSecrets cardSecrets,
  }) {
    if (!shape.admits(to) || drawn.trajectory != trajectory) return null;
    if (!_CardCheck(shape, to, trajectory, content).fits(drawn.body)) {
      return null;
    }
    final sent = _withSecrets(drawn.body, cardSecrets);
    if (sent == null) return null;
    final sending = _sendingOf(shape, to, asAccount, [sent]);
    if (sending == null) return null;
    return _ifRecordable(
      ApprovalCardGrant._(
        shape,
        to,
        asAccount,
        trajectory,
        content,
        drawn,
        cardSecrets,
        sending,
      ),
    );
  }

  @override
  final ApprovalCardShape shape;

  /// What the card shows: every text slot is the whole of the text its source
  /// names.
  final ApprovalCardContent content;

  /// What the connector drew, as [of] checked it.
  final DrawnApprovalCard drawn;

  /// The secrets the card's buttons carry. They are in [sending]'s bodies and
  /// in [toJson], since a reader rebuilds those bodies, and nowhere else:
  /// [drawn] holds a mark in each one's place.
  final ApprovalCardSecrets cardSecrets;

  /// This grant as the logbook holds it:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "content": <card content>,
  ///      "drawn": <drawn card>,
  ///      "cardSecrets": {"approve": <hex>, "refuse": <hex>}}
  ///
  /// It holds the card's secrets, so it must never reach the model or a log:
  /// see [ApprovalCardSecret].
  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'content': encodeApprovedText(content),
    'drawn': drawn.toJson(),
    'cardSecrets': cardSecrets.toJson(),
  });
}

/// A notice granted under a [NoticeShape]: our side wrote all of it, so there
/// is no drawing and no connector had a say in it.
final class NoticeGrant extends GrantToPost {
  const NoticeGrant._(
    this.shape,
    super.to,
    super.asAccount,
    super.trajectory,
    this.notice,
    super.sending,
  ) : super._();

  /// [notice] granted as [asAccount] to tell [to], in [trajectory]. Null when
  /// [shape] doesn't admit [to], which [PostShape.admits] tells apart; when
  /// the sentence, escaped, is longer than [shape] takes, so a shorter one is
  /// needed; or when the grant is more than a logbook entry can hold.
  static NoticeGrant? of({
    required NoticeShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required RefusalNotice notice,
  }) {
    final message = shape.message(
      to: to,
      trajectory: trajectory,
      sentence: notice.sentence,
      endsTurn: notice.endsTurn,
    );
    if (message == null) return null;
    final sending = _sendingOf(shape, to, asAccount, [message]);
    if (sending == null) return null;
    return _ifRecordable(
      NoticeGrant._(shape, to, asAccount, trajectory, notice, sending),
    );
  }

  @override
  final NoticeShape shape;

  final RefusalNotice notice;

  /// This grant as the logbook holds it:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "trajectory": <id>,
  ///      "notice": {"sentence": <text>, "endsTurn": <bool>}}
  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'trajectory': trajectory.hex,
    'notice': notice.toJson(),
  });
}

/// [grant], or null when a logbook entry couldn't hold its JSON within
/// checked_json's limits, with room left for what the entry puts around it:
/// what a connector drew may fit them alone and not inside a grant.
G? _ifRecordable<G extends GrantToPost>(G grant) {
  try {
    Object? entry = [grant.toJson(), for (var i = 0; i < 1000; i++) null];
    for (var level = 0; level < 10; level++) {
      entry = [entry];
    }
    JsonObject.of({'entry': entry});
    return grant;
  } on JsonFieldException {
    return null;
  }
}

/// How [bodies] leave under [shape], which admits [to]: null when the
/// address [to] fills in isn't one.
PostSending? _sendingOf(
  PostShape shape,
  PostEndpoint to,
  Account asAccount,
  List<JsonObject> bodies,
) {
  switch (shape.delivery) {
    case PostAsWebRequests(:final address, :final response):
      final filled = address.filledIn(to.pinned);
      if (filled == null) return null;
      final requests = <GrantedRequest>[];
      for (final b in bodies) {
        // Never null: a JsonObject holds only interchange text.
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
      return PostSentAsWebRequests._(to, requests, response);
    case BodiesToPinnedConversation(:final conversation):
      return PostBodiesToConversation._(
        to,
        PinnedConversation._(to.pinned(conversation)!), // admits: there
        bodies,
      );
  }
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
/// web request. Made only for a [GrantToPost], from the endpoint the relay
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

/// The card text [source] names, with `\r\n` and `\r` as `\n`: what a card's
/// text slot must hold the whole of, escaped by the slot's table. A drawing
/// program that draws from this draws what [ApprovalCardGrant.of] accepts.
String cardText(ApprovalCardContent content, TextSource source) =>
    withLineFeeds(
      switch (source) {
        TextSource.why => content.why,
        TextSource.whatItDoes => content.whatItDoes,
        TextSource.change => content.change,
      }.value,
    );

/// [body], which fits a card shape, with each mark a [CardSecretNode] left
/// replaced by its button's secret; null unless each button's is there
/// exactly once. [ApprovalCardShape.of] lets nothing but that node spell a mark in a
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

/// Whether a drawn card fits its shape, for one grant.
final class _CardCheck {
  _CardCheck(this._shape, this._to, this._trajectory, this._content);

  final ApprovalCardShape _shape;
  final PostEndpoint _to;
  final TrajectoryId _trajectory;

  /// What every text slot holds one of the texts of.
  final ApprovalCardContent _content;

  /// Each node already asked about a place in the body, and the answer, so
  /// every pair is worked out once.
  final _answered = <(BodyNode, String), bool>{};

  /// Whether [body], the whole card, fits the shape's body template.
  bool fits(JsonObject body) => _fits(TemplateNode(_shape.body), body, '');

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
        ListInOrderNode(:final items) => switch (_listOf(value)) {
          final list? =>
            list.length == items.length &&
                list.indexed.every(
                  (item) => _fits(
                    _template(items[item.$1]),
                    item.$2,
                    '$place[${item.$1}]',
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
        CardSecretNode(:final mark) => _objectOf(value) == mark,
        TemplateNode(:final name) => _fits(_template(name), value, place),
      };

  BodyNode _template(TemplateName name) =>
      _shape.templates[name]!; // ApprovalCardShape.of resolves every name

  /// Whether [slot] is the whole of the text [node] names: a run of the
  /// flight director's account could say the opposite of the account.
  bool _holdsText(TextNode node, String slot) =>
      slot.length <= node.maxLength &&
      !(node.nonEmpty && slot.isEmpty) &&
      _shape
              .escapeTables[node.escape]! // ApprovalCardShape.of resolves it
              .escape(cardText(_content, node.source)) ==
          slot;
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
