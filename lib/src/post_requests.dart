import 'dart:convert' show jsonEncode;

import 'package:checked_json/checked_json.dart';
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

import 'posted_message.dart';
import 'refused.dart';
import 'post_content.dart';
import 'post_endpoint.dart';
import 'post_text.dart';

/// Writes the web requests that send a post to an endpoint of kind [E],
/// one whose address confines the conversation, such as Teams', and says
/// how their responses are read. Pure: it holds no secret and sends
/// nothing, so the web requests driver knows nothing of the chat service.
///
/// The airlock decides on the whole [PostContent], its footer included,
/// and on the endpoint. Every request [draw] writes must be at an address
/// that endpoint admits, which the airlock checks before any is sent. It
/// carries no account: the airlock sets the one it granted. How the text is
/// split into messages the service will take is this writer's, so one post
/// may be several requests, sent in order.
///
/// [readingRule] reads only the id the service gave each message, never a
/// [PostedMessage]: that is made from the endpoint the airlock granted, so
/// the logbook's conversation is the grant's, never the writer's.
///
/// A [PostsWithPinnedBodyFields] endpoint's requests are the airlock's to
/// build, so its writer is a [WritesPinnedBodyPostRequests], which draws
/// only text; a post a driver sends is written by
/// [WritesPostContentForDriver].
abstract interface class WritesPostRequests<E extends PostsUnderWebAddress> {
  /// The requests that post [content] to [to], in the order they are to be
  /// sent. [trajectory] is the one posting, as the trusted side knows it,
  /// for anything in the post that answers back to it, such as a button to
  /// close it; never taken from the proposal.
  ///
  /// Returns [] for content it can't write; it shouldn't throw. The airlock
  /// denies the post as one that does not fit its endpoint for either,
  /// before anything is sent.
  List<ProposedRequest> draw(
    E to,
    TrajectoryId trajectory,
    PostContent content,
  );

  /// How the responses to [draw]'s requests are read: which answers mean
  /// the service refused and posted nothing, such as Teams' 4xx, and where
  /// a response names the message it posted. The grant records it, so the
  /// decision says how its post is read.
  CreationReadingRule get readingRule;
}

/// Splits a post to an endpoint that takes every post at one address and
/// names the conversation in the body, such as Slack's, into the text of
/// each message, and says how their responses are read.
///
/// It writes no request. The airlock builds each one: a POST to the
/// endpoint's origin and path whose body is the endpoint's
/// [PinnedBodyFields.postBody] of one piece, its pins and that text and
/// nothing else, so no writer can aim a post at another conversation or
/// add a field to it.
///
/// Several services can share this endpoint kind, so the airlock picks the
/// writer by the endpoint's address: each writer names the [addresses] it
/// writes to, and no two writers given to one airlock may name the same one.
abstract interface class WritesPinnedBodyPostRequests {
  /// The addresses this writer's posts are sent to, such as
  /// `https://slack.com` with `/api/chat.postMessage`.
  Set<({Origin origin, WebPath path})> get addresses;

  /// [content] as the text of each message to post to [to], in order,
  /// each within the service's limits. [trajectory] is the one posting, as
  /// the trusted side knows it.
  ///
  /// Returns [] for content it can't write; it shouldn't throw. The airlock
  /// denies the post as one that does not fit its endpoint for either,
  /// before anything is sent.
  List<PostText> draw(
    PostsWithPinnedBodyFields to,
    TrajectoryId trajectory,
    PostContent content,
  );

  /// How the responses to the airlock's requests are read: which answers
  /// mean the service refused and posted nothing, such as Slack's
  /// `"ok": false` with an error it lists as a refusal, and where a
  /// response names the message it posted. The grant records it.
  CreationReadingRule get readingRule;
}

/// What an allowed post sends, to [to] as [asAccount]: drawn when it is
/// decided, so the decision is the approved form and a driver sends exactly
/// what the airlock decided on, never the proposal's content. Each case is
/// made only by its `of`, from what its endpoint's writer drew, and the
/// logbook keeps only that, so whoever reads it back rebuilds the same
/// requests through the same `of`.
sealed class GrantToPost {
  const GrantToPost();

  /// [json] read back as [toJson] wrote it, through the `of` of its
  /// endpoint's case, so a reader builds exactly the requests the airlock
  /// decided on. A [JsonFieldException] naming the path to the fault for
  /// anything [toJson] doesn't write: a field missing or extra, a reading
  /// rule absent or unreadable, or a grant its case's `of` refuses.
  ///
  /// It reads every case, a post through a driver included; a reader that
  /// sends only web requests reads with [GrantToPostAsWebRequests.fromJson].
  factory GrantToPost.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final to = decodePostEndpoint(r.value('to'));
    final asAccount = _grantedAccount(r);
    final GrantToPost? granted = switch (to) {
      WebPostEndpoint() => _grantedAsWebRequests(r, to, asAccount),
      PostsThroughDriverToAddress() => GrantToPostThroughDriver.of(
        to,
        asAccount: asAccount,
        pieces: [
          for (final piece in r.value('pieces').asList()) decodePostText(piece),
        ],
      ),
    };
    return granted ?? refused(json.path, WantedValue.grantToPost);
  });

  /// The trajectory's own endpoint, never one the proposal names.
  PostEndpoint get to;

  /// The account the rules let a post to [to] go as.
  Account get asAccount;

  /// This grant as the logbook holds it: where, as whom, and what its
  /// writer drew, never the requests built from it, which
  /// [GrantToPost.fromJson] builds again through the same `of`.
  ///
  ///     {"to": <post endpoint>, "asAccount": <account>, ...}
  ///
  /// followed, under a web address, by `"drawn": [<proposed request>, ...]`
  /// and `"readingRule": <creation reading rule>`; with pinned body fields,
  /// by `"pieces": [<post text>, ...]` and `"readingRule"`; and through a
  /// driver, by `"pieces"` alone.
  JsonObject toJson() => JsonObject.of({
    'to': encodePostEndpoint(to),
    'asAccount': encodeAccount(asAccount),
    ...switch (this) {
      GrantToPostUnderWebAddress(:final _drawn, :final readingRule) => {
        'drawn': [for (final r in _drawn) encodeProposedRequest(r)],
        'readingRule': readingRule.toJson(),
      },
      GrantToPostWithPinnedBody(:final _pieces, :final readingRule) => {
        'pieces': [for (final p in _pieces) p.value],
        'readingRule': readingRule.toJson(),
      },
      GrantToPostThroughDriver(:final pieces) => {
        'pieces': [for (final p in pieces) p.value],
      },
    },
  });
}

/// The account a granted post goes as, at `asAccount`.
Account _grantedAccount(RecordingJsonReader r) =>
    parsedOrRefused(r.value('asAccount'), Account.parse, WantedValue.account);

/// The rest of a grant to [to] read through its case's `of`; null when that
/// `of` refuses it.
GrantToPostAsWebRequests? _grantedAsWebRequests(
  RecordingJsonReader r,
  WebPostEndpoint to,
  Account asAccount,
) => switch (to) {
  PostsUnderWebAddress() => GrantToPostUnderWebAddress.of(
    to,
    asAccount: asAccount,
    drawn: [
      for (final request in r.value('drawn').asList())
        decodeProposedRequest(request),
    ],
    readingRule: CreationReadingRule.fromJson(r.value('readingRule')),
  ),
  PostsWithPinnedBodyFields() => GrantToPostWithPinnedBody.of(
    to,
    asAccount: asAccount,
    pieces: [
      for (final piece in r.value('pieces').asList()) decodePostText(piece),
    ],
    readingRule: CreationReadingRule.fromJson(r.value('readingRule')),
  ),
};

/// A post the airlock sends as web requests: [GrantToPostUnderWebAddress]
/// or [GrantToPostWithPinnedBody]. A decision that only sends web requests
/// holds one of these, so it can't hold a post through a driver.
sealed class GrantToPostAsWebRequests extends GrantToPost {
  const GrantToPostAsWebRequests();

  /// [json] read back as [GrantToPost.toJson] wrote it, as
  /// [GrantToPost.fromJson] reads it, except that a post through a
  /// driver is refused at its `to`.
  factory GrantToPostAsWebRequests.fromJson(JsonValue json) =>
      json.asObject().strictly((r) {
        final toJson = r.value('to');
        final to = switch (decodePostEndpoint(toJson)) {
          final WebPostEndpoint to => to,
          PostsThroughDriverToAddress() => refused(
            toJson.path,
            WantedValue.webPostEndpoint,
          ),
        };
        return _grantedAsWebRequests(r, to, _grantedAccount(r)) ??
            refused(json.path, WantedValue.grantToPost);
      });

  @override
  WebPostEndpoint get to;

  /// What is sent, in order: the only requests a driver may send.
  List<GrantedRequest> get requests;

  /// How each response is read: the writer's rule, recorded with the grant.
  CreationReadingRule get readingRule;

  /// What [sent], the outcome of each of [requests] in order, posted:
  /// [readingRule]'s reading, each id it read a message as this case takes
  /// it. Fewer outcomes than [requests] is a post that stopped partway,
  /// even when every one sent posted, since the rest were never sent,
  /// unless [readingRule] found that nothing ran: that [NothingRan] is
  /// returned as it is.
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

  /// The message [id] names, or null when this case can't take it.
  PostedMessage? _posted(CreatedId id);
}

/// A post under a web address, such as Teams': the requests its
/// [WritesPostRequests] drew, each sent as [asAccount] and bound to stay
/// under the endpoint's prefix if it is redirected, and read by
/// [readingRule].
final class GrantToPostUnderWebAddress extends GrantToPostAsWebRequests {
  GrantToPostUnderWebAddress._(
    this.to,
    this.asAccount,
    this._drawn,
    this.requests,
    this.readingRule,
  );

  /// [drawn] granted to go to [to] as [asAccount] and be read by
  /// [readingRule], each keeping only the fields the rule reads, whatever
  /// the writer asked to keep; null when there are none, or one is not a
  /// POST, since a post only creates a message, or carries anything but
  /// text, since a post says only text, or names its own account,
  /// or [GrantedRequest.under] refuses to bind it to stay under [to]'s
  /// prefix, which it does for any request that prefix doesn't cover.
  static GrantToPostUnderWebAddress? of(
    PostsUnderWebAddress to, {
    required Account asAccount,
    required List<ProposedRequest> drawn,
    required CreationReadingRule readingRule,
  }) {
    if (drawn.isEmpty) return null;
    final staysUnder = RedirectsStayUnder(to.prefix);
    final requests = <GrantedRequest>[];
    for (final request in drawn) {
      // A request outside the prefix is refused by `under` below. A post
      // is text: a built file, or no body, never goes out under a post grant.
      final body = request.body;
      if (request.method.changing != ChangingMethod.post ||
          request.account != null ||
          body is! TextRequestBody) {
        return null;
      }
      final granted = GrantedRequest.under(
        ProposedRequest.change(
          request.origin,
          method: ChangingMethod.post,
          path: request.path,
          account: asAccount,
          body: body,
          keep: BodyToKeep.text,
        ),
        staysUnder,
        keeps: readingRule.keeps,
      );
      if (granted == null) return null;
      requests.add(granted);
    }
    return GrantToPostUnderWebAddress._(
      to,
      asAccount,
      List.unmodifiable(drawn),
      List.unmodifiable(requests),
      readingRule,
    );
  }

  @override
  final PostsUnderWebAddress to;

  @override
  final Account asAccount;

  /// The requests as the writer drew them, with no account and no redirect
  /// rule: kept only for the logbook, which rebuilds [requests] from them,
  /// so no driver can send them in place of [requests].
  final List<ProposedRequest> _drawn;

  @override
  final List<GrantedRequest> requests;

  @override
  final CreationReadingRule readingRule;

  /// A message under [to]. An id that isn't a [ServerAssignedMessageId]
  /// stops the outcome partway, since that message was posted but can't be
  /// recorded.
  @override
  PostedMessage? _posted(CreatedId id) =>
      switch (ServerAssignedMessageId.parse(id.value)) {
        final id? => PostedUnderWebAddress.answering(to, id),
        null => null,
      };
}

/// The content type of every pinned-body post, as conversation
/// vocabulary's post-body design (D3) fixes it: JSON with its charset, as
/// Slack's Web API asks for. One value, so whoever builds a post from its
/// grant sends the same bytes.
final pinnedPostContentType = ContentType.parse(
  'application/json; charset=utf-8',
)!; // a well-formed media type

/// A post to an endpoint that names its conversation in the body, such as
/// Slack's: the text of each message its [WritesPinnedBodyPostRequests]
/// drew, each sent as one POST whose body is the endpoint's
/// [PinnedBodyFields.postBody] of that text, following no redirect, and
/// read by [readingRule].
final class GrantToPostWithPinnedBody extends GrantToPostAsWebRequests {
  GrantToPostWithPinnedBody._(
    this.to,
    this.asAccount,
    this._pieces,
    this.requests,
    this.readingRule,
  );

  /// [pieces] granted to go to [to] as [asAccount] and be read by
  /// [readingRule], each keeping only the fields the rule reads; null when
  /// there are none.
  static GrantToPostWithPinnedBody? of(
    PostsWithPinnedBodyFields to, {
    required Account asAccount,
    required List<PostText> pieces,
    required CreationReadingRule readingRule,
  }) {
    if (pieces.isEmpty) return null;
    final requests = <GrantedRequest>[];
    for (final piece in pieces) {
      final body = TextRequestBody.of(
        jsonEncode(to.pinned.postBody(piece)),
        pinnedPostContentType,
      );
      // Never null: a piece and the pinned values are interchange text.
      if (body == null) return null;
      requests.add(
        GrantedRequest.under(
          ProposedRequest.change(
            to.origin,
            method: ChangingMethod.post,
            path: to.path,
            account: asAccount,
            body: body,
            keep: BodyToKeep.text,
          ),
          const FollowsNoRedirect(),
          keeps: readingRule.keeps,
        )!, // FollowsNoRedirect is granted to any request, and a rule's
        // KeepsJsonFields to any that keeps text, as this one does.
      );
    }
    return GrantToPostWithPinnedBody._(
      to,
      asAccount,
      List.unmodifiable(pieces),
      List.unmodifiable(requests),
      readingRule,
    );
  }

  @override
  final PostsWithPinnedBodyFields to;

  @override
  final Account asAccount;

  /// The text of each message, kept only for the logbook, which rebuilds
  /// [requests] from it, so no driver can send the text without its pins.
  final List<PostText> _pieces;

  @override
  final List<GrantedRequest> requests;

  @override
  final CreationReadingRule readingRule;

  /// A message posted to [to]. An id is taken only when it is all `A`-`Z`,
  /// `a`-`z`, `0`-`9`, `.`, `_` or `-`, and not `.` or `..`; any other
  /// stops the outcome partway naming the id's length, since that message
  /// was posted but its id can't be trusted to name it.
  @override
  PostedMessage? _posted(CreatedId id) =>
      switch (_pinnedBodyMessageId.hasMatch(id.value)
      ? ServerAssignedMessageId.parse(id.value)
      : null) {
        final id? => PostedWithPinnedBodyFields.answering(to, id),
        null => null,
      };
}

/// A pinned-body post's message id: only the characters Slack's `ts` uses,
/// and never `.` or `..` alone, since a module can put it back into an
/// address unescaped, where those name a directory.
final _pinnedBodyMessageId = RegExp(r'^(?!\.{1,2}$)[A-Za-z0-9._-]+$');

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

/// A post a driver sends, such as a WhatsApp linked device: the text of
/// each message its [WritesPostContentForDriver] drew, to the address the
/// endpoint holds.
final class GrantToPostThroughDriver extends GrantToPost {
  GrantToPostThroughDriver._(this.to, this.asAccount, this.pieces);

  /// [pieces] granted to go to [to] as [asAccount]; null when there are
  /// none.
  static GrantToPostThroughDriver? of(
    PostsThroughDriverToAddress to, {
    required Account asAccount,
    required List<PostText> pieces,
  }) => pieces.isEmpty
      ? null
      : GrantToPostThroughDriver._(to, asAccount, List.unmodifiable(pieces));

  @override
  final PostsThroughDriverToAddress to;

  @override
  final Account asAccount;

  /// The text of each message, in order.
  final List<PostText> pieces;
}

/// Writes the content of a post that a driver sends, such as a WhatsApp
/// linked device, rather than the airlock as web requests.
///
/// It draws only the pieces of text, never an address: the airlock attaches
/// the address it granted, unread, so no writer can aim a post at another
/// conversation.
///
/// The airlock decides on the whole [PostContent], footer included, and
/// draws after. So [draw] must be pure: the same content always draws the
/// same pieces, since a driver derives each message's id from the grant
/// and the piece's index, and deciding again must draw them again.
abstract interface class WritesPostContentForDriver {
  /// [content] as the messages to send, in order, each within the
  /// service's length limit. The footer joins the last piece when both
  /// fit, and is a piece of its own when they don't; it is split like the
  /// text only when it alone is over the limit.
  ///
  /// Returns [] for content it can't write; it shouldn't throw. The airlock
  /// denies the post as one that does not fit its endpoint, before
  /// anything is sent, since [GrantToPostThroughDriver.of] grants no
  /// pieces as nothing.
  List<PostText> draw(PostContent content);
}
