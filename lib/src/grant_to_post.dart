import 'dart:convert' show jsonEncode;

import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName;
import 'package:is_media_type/is_media_type.dart' show MediaType;
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

import 'approval_card_content.dart';
import 'approval_card_secret.dart';
import 'card_result.dart';
import 'message_parts.dart' show WholeCardIsTooLong;
import 'drawn_post.dart';
import 'post_address.dart';
import 'post_endpoint.dart';
import 'post_shape.dart';
import 'posted_message.dart';
import 'server_assigned_message_id.dart';
import 'refusal_notice.dart';
import 'refused.dart';

/// The content type of every post request: JSON with its charset. One
/// value, so whoever builds a post from its grant sends the same bytes.
final postContentType = MediaType.parse('application/json; charset=utf-8')!;
// a well-formed media type

/// A message the flight director granted, a post ([OrdinaryPostGrant]), an
/// approval card ([ApprovalCardGrant]), that card once answered
/// ([AnsweredCardGrant]) or a notice ([NoticeGrant]): carried by the shape's [driver]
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
        return switch (ApprovalCardGrant.of(
          shape: shape,
          to: to,
          asAccount: asAccount,
          trajectory: parsedOrRefused(
            r.value('trajectory'),
            TrajectoryId.parse,
            WantedValue.trajectoryId,
          ),
          content: ApprovalCardContent.fromJson(r.value('content')),
          cardSecrets: ApprovalCardSecrets.fromJson(r.value('cardSecrets')),
        )) {
          CardGranted(:final grant) => grant,
          CardNotGranted() => refused(json.path, WantedValue.approvalCardGrant),
        };
      case final AnsweredCardShape shape:
        return switch (AnsweredCardGrant._granting(
          shape: shape,
          asAccount: asAccount,
          trajectory: parsedOrRefused(
            r.value('trajectory'),
            TrajectoryId.parse,
            WantedValue.trajectoryId,
          ),
          content: ApprovalCardContent.fromJson(r.value('content')),
          posted: PostedMessage.answering(
            to,
            parsedOrRefused(
              r.value('changedMessage'),
              ServerAssignedMessageId.parse,
              WantedValue.serverAssignedMessageId,
            ),
          ),
          result: CardResult.fromJson(r.value('result')),
        )) {
          AnsweredCardGranted(:final grant) => grant,
          AnsweredCardNotGranted() => refused(
            json.path,
            WantedValue.answeredCardGrant,
          ),
        };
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

/// What came of granting a card: [CardGranted], or [CardNotGranted] with why.
sealed class CardGranting {
  const CardGranting();
}

final class CardGranted extends CardGranting {
  const CardGranted(this.grant);

  final ApprovalCardGrant grant;
}

/// Nothing was granted: the content is too long for the shape, or the shape
/// isn't for this conversation.
final class CardNotGranted extends CardGranting {
  const CardNotGranted(this.why);

  final CardNotWritten why;
}

/// An approval card granted under an [ApprovalCardShape]: our side wrote all
/// of it from [shape] and [content], so there is no drawing and no connector
/// had a say in what a person approves.
final class ApprovalCardGrant extends GrantToPost {
  const ApprovalCardGrant._(
    this.shape,
    super.to,
    super.asAccount,
    super.trajectory,
    this.content,
    this.cardSecrets,
    super.sending,
  ) : super._();

  /// The card that shows [content] at [to], granted as [asAccount] in
  /// [trajectory], its buttons carrying [cardSecrets]; or why there is none.
  static CardGranting of({
    required ApprovalCardShape shape,
    required PostEndpoint to,
    required Account asAccount,
    required TrajectoryId trajectory,
    required ApprovalCardContent content,
    required ApprovalCardSecrets cardSecrets,
  }) {
    final JsonObject message;
    switch (shape.write(
      to: to,
      trajectory: trajectory,
      content: content,
      secrets: cardSecrets,
    )) {
      case final CardNotWritten why:
        return CardNotGranted(why);
      case CardWritten(message: final written):
        message = written;
    }
    final sending = _sendingOf(shape, to, asAccount, [message]);
    if (sending == null) {
      return const CardNotGranted(CardNotForThisConversation());
    }
    final grant = _ifRecordable(
      ApprovalCardGrant._(
        shape,
        to,
        asAccount,
        trajectory,
        content,
        cardSecrets,
        sending,
      ),
    );
    return grant == null
        ? const CardNotGranted(CardTooLong(WholeCardIsTooLong()))
        : CardGranted(grant);
  }

  @override
  final ApprovalCardShape shape;

  /// What the card says, all of it shown.
  final ApprovalCardContent content;

  /// The secrets the card's buttons carry. They are in [sending]'s bodies and
  /// in [toJson], since a reader writes the card again.
  final ApprovalCardSecrets cardSecrets;

  /// This grant as the logbook holds it:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "trajectory": <id>,
  ///      "content": <card content>,
  ///      "cardSecrets": {"approve": <hex>, "refuse": <hex>}}
  ///
  /// It holds the card's secrets, so it must never reach the model or a log:
  /// see [ApprovalCardSecret].
  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'trajectory': trajectory.hex,
    'content': content.toJson(),
    'cardSecrets': cardSecrets.toJson(),
  });
}

/// What came of granting a change to an answered card: [AnsweredCardGranted],
/// or [AnsweredCardNotGranted] with why.
sealed class AnsweredCardGranting {
  const AnsweredCardGranting();
}

final class AnsweredCardGranted extends AnsweredCardGranting {
  const AnsweredCardGranted(this.grant);

  final AnsweredCardGrant grant;
}

/// Nothing was granted, so the card stays as it was: what it says is too long
/// for the shape, or the shape can't change that message.
final class AnsweredCardNotGranted extends AnsweredCardGranting {
  const AnsweredCardNotGranted(this.why);

  final CardNotWritten why;
}

/// A change to one approval card's message, granted under an
/// [AnsweredCardShape]: it says what the card said and how it ended, and has
/// no secret in it. Sending it twice changes nothing more.
final class AnsweredCardGrant extends GrantToPost {
  const AnsweredCardGrant._(
    this.shape,
    super.to,
    super.asAccount,
    super.trajectory,
    this.content,
    this.changedMessage,
    this.result,
    super.sending,
  ) : super._();

  /// The change of [card], which was posted as [posted] and ended as [result].
  /// Everything but how it looks, how it ended and which message it is comes
  /// from [card], so a change can name no other conversation, account,
  /// trajectory or words.
  ///
  /// **[posted] must be read from [card]'s own recorded outcome.** Nothing here
  /// can tell it from another message in the same conversation, and a change
  /// would replace that one.
  ///
  /// [CardNotForThisConversation] when [posted] isn't in [card]'s
  /// conversation, when [shape] names another driver than the one that posted
  /// it, or when it can't change that message.
  static AnsweredCardGranting of({
    required AnsweredCardShape shape,
    required ApprovalCardGrant card,
    required PostedMessage posted,
    required CardResult result,
  }) => posted.to != card.to || shape.driver != card.driver
      ? const AnsweredCardNotGranted(CardNotForThisConversation())
      : _granting(
          shape: shape,
          asAccount: card.asAccount,
          trajectory: card.trajectory,
          content: card.content,
          posted: posted,
          result: result,
        );

  static AnsweredCardGranting _granting({
    required AnsweredCardShape shape,
    required Account asAccount,
    required TrajectoryId trajectory,
    required ApprovalCardContent content,
    required PostedMessage posted,
    required CardResult result,
  }) {
    final JsonObject message;
    switch (shape.write(
      posted: posted,
      trajectory: trajectory,
      content: content,
      result: result,
    )) {
      case final CardNotWritten why:
        return AnsweredCardNotGranted(why);
      case CardWritten(message: final written):
        message = written;
    }
    final sending = _sendingOf(shape, posted.to, asAccount, [
      message,
    ], changed: posted.id);
    if (sending == null) {
      return const AnsweredCardNotGranted(CardNotForThisConversation());
    }
    final grant = _ifRecordable(
      AnsweredCardGrant._(
        shape,
        posted.to,
        asAccount,
        trajectory,
        content,
        posted.id,
        result,
        sending,
      ),
    );
    return grant == null
        ? const AnsweredCardNotGranted(CardTooLong(WholeCardIsTooLong()))
        : AnsweredCardGranted(grant);
  }

  @override
  final AnsweredCardShape shape;

  /// What the card said, and still says.
  final ApprovalCardContent content;

  /// The message that changes: the card's, in the conversation [to] names.
  final ServerAssignedMessageId changedMessage;

  final CardResult result;

  /// This grant as the logbook holds it:
  ///
  ///     {"shape": <post shape>, "to": <post endpoint>,
  ///      "asAccount": <account>, "trajectory": <id>,
  ///      "content": <card content>, "changedMessage": <message id>,
  ///      "result": <card result>}
  @override
  JsonObject toJson() => JsonObject.of({
    'shape': shape.toJson(),
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    'trajectory': trajectory.hex,
    'content': content.toJson(),
    'changedMessage': changedMessage.value,
    'result': result.toJson(),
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
      notice: notice,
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
  ///      "notice": {"sentence": <text>, "turn": <turn>}}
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
  List<JsonObject> bodies, {
  ServerAssignedMessageId? changed,
}) {
  switch (shape.delivery) {
    case PostAsWebRequests(:final address, :final response, :final method):
      final filled = address.filledIn(to.pinned, changed: changed);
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
              method: method.method,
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
      return PostSentAsWebRequests._(to, requests, response, changed);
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
    this._changed,
  ) : requests = List.unmodifiable(requests);

  final PostEndpoint _to;

  /// What is sent, in order: the only requests a driver may send.
  final List<GrantedRequest> requests;

  /// The message these change; null when they post new ones.
  final ServerAssignedMessageId? _changed;

  /// How each response is read: the shape's rule.
  final CreationReadingRule readingRule;

  /// What [sent], the outcome of each of [requests] in order, posted:
  /// [readingRule]'s reading, each id it read a message as. Fewer outcomes
  /// than [requests] is a post that stopped partway, even when every one
  /// sent posted, since the rest were never sent, unless [readingRule]
  /// found that nothing ran: that [NothingRan] is returned as it is. For a
  /// change, an answer that names any message but the one being changed is
  /// one that stopped partway; and a 2xx that names none is done, unless
  /// [readingRule] says the site tells success in the body.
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
    final read = switch (sent) {
      [Ran(output: SuccessfulResponse())]
          when _changed != null && readingRule.okField == null =>
        switch (readingRule.outcomeOf(sent)) {
          // A 2xx this rule can't read an id in is still a 2xx.
          StoppedPartway() => null,
          final read && (Ran() || NothingRan()) => read,
        },
      _ => readingRule.outcomeOf(sent),
    };
    if (read == null) return Ran([PostedMessage.answering(_to, _changed!)]);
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

  /// The message [id] names, or null when it isn't a message id, or isn't the
  /// message being changed.
  PostedMessage? _posted(CreatedId id) =>
      switch (ServerAssignedMessageId.parse(id.value)) {
        final id? when _changed == null || id == _changed =>
          PostedMessage.answering(_to, id),
        _ => null,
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
    why: [
      ?why,
      for (final id in refused) 'not the id of a message here: $id',
    ].join('; '),
    done: List.unmodifiable(messages),
    whatWouldFixIt: whatWouldFixIt,
  );
}

/// [id] as a `why` names it: by its length only, since the id is the
/// service's text and a `why` reaches log lines.
String _namedId(CreatedId id) => 'one of ${id.value.length} characters';
