/// A post shape: how one platform's messages of one kind look on the wire,
/// as data a connector declares and Nick signs off, so no core program links
/// a connector's code.
///
/// A shape says which driver carries a message and how (as a web request to
/// an address, or as a body to a pinned conversation), and what its JSON body
/// is. What a connector may decide differs by kind:
///
/// - [OrdinaryPostShape], an agent's post: everything is fixed or pinned but
///   named places. The connector hands back what goes in each place, our side
///   writes the message, and nothing checks what the places hold.
/// - [ApprovalCardShape], a card a person approves an action with: no places,
///   and no connector draws it. Our side fills in the card's words.
/// - [LiveTextShape], a reply while it is written: one place, for the text.
/// - [AnsweredCardShape], what replaces that card once it is answered: how it
///   ended, and no secrets.
/// - [NoticeShape], our side's word that something was refused: no places, and
///   no connector draws it.
library;

import 'dart:convert' show jsonEncode, utf8;

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart' show Sha256Name, sha256;
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName, LiveText;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'approval_card_content.dart';
import 'approval_card_secret.dart';
import 'card_result.dart';
import 'card_text_layout.dart';
import 'escape_table.dart';
import 'message_parts.dart';
import 'platform_name.dart';
import 'post_address.dart';
import 'post_endpoint.dart';
import 'posted_message.dart';
import 'refusal_notice.dart';
import 'refused.dart';
import 'server_assigned_message_id.dart';
import 'shape_names.dart';
import 'shown_text.dart';

/// A shape's name: the sha256 of its JSON as [PostShape.toJson] writes it,
/// keys in RFC 8785's order, so the same shape always has the same name.
final class PostShapeId extends Sha256Name {
  PostShapeId._(super.digest);

  /// [s] as a shape id; null unless it is a sha256 in lower-case hex.
  static PostShapeId? parse(String s) => switch (Sha256Name.digestOfHex(s)) {
    final d? => PostShapeId._(d),
    null => null,
  };
}

/// How one [platform]'s messages of one kind look: which [driver] carries
/// them, how ([delivery]), and what their JSON body is.
///
/// It names no headers: the request's content type is set where it is
/// granted, and its account by the web driver. It always pins something,
/// since a shape that pins nothing would send every conversation's messages
/// to one place.
sealed class PostShape {
  PostShape._(this.platform, this.driver, this.delivery);

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything it doesn't write, and one naming the
  /// whole shape when its parts don't make one.
  factory PostShape.fromJson(JsonValue json) => json.asObject().strictly((r) {
    final platform = parsedOrRefused(
      r.value('platform'),
      PlatformName.parse,
      WantedValue.platformName,
    );
    final driver = parsedOrRefused(
      r.value('driver'),
      DriverName.parse,
      WantedValue.driverName,
    );
    if (r.has('liveText')) {
      return LiveTextShape.of(
            platform: platform,
            driver: driver,
            delivery: decodeToConversation(r.value('toConversation')),
            body: r
                .object('liveText')
                .strictly((t) => decodePostBody(t.value('body'))),
          ) ??
          refused(json.path, WantedValue.liveTextShape);
    }
    final delivery = r.has('toConversation')
        ? decodeToConversation(r.value('toConversation'))
        : decodeWebRequests(r.value('webRequests'));
    if (r.has('answeredCard')) {
      return r
          .object('answeredCard')
          .strictly(
            (c) =>
                AnsweredCardShape.of(
                  platform: platform,
                  driver: driver,
                  delivery: delivery,
                  escapeTables: _decodeEscapeTables(c),
                  body: decodeAnsweredCardBody(c.value('body')),
                  mostBytes: c.has('mostBytes') ? c.integer('mostBytes') : null,
                  pinsNotUsed: c.has('pinsNotUsed')
                      ? _decodePinsNotUsed(c.value('pinsNotUsed'))
                      : const {},
                ) ??
                refused(json.path, WantedValue.answeredCardShape),
          );
    }
    if (r.has('notice')) {
      return NoticeShape.of(
            platform: platform,
            driver: driver,
            delivery: delivery,
            body: r
                .object('notice')
                .strictly((n) => decodeNoticeBody(n.value('body'))),
          ) ??
          refused(json.path, WantedValue.noticeShape);
    }
    if (r.has('approvalCard')) {
      return r
          .object('approvalCard')
          .strictly(
            (c) =>
                ApprovalCardShape.of(
                  platform: platform,
                  driver: driver,
                  delivery: delivery,
                  escapeTables: _decodeEscapeTables(c),
                  body: decodeCardBody(c.value('body')),
                  mostBytes: c.has('mostBytes') ? c.integer('mostBytes') : null,
                ) ??
                refused(json.path, WantedValue.approvalCardShape),
          );
    }
    return r
        .object('post')
        .strictly(
          (p) =>
              OrdinaryPostShape.of(
                platform: platform,
                driver: driver,
                delivery: delivery,
                body: decodePostBody(p.value('body')),
                maxRequestsPerPost: p.integer('maxRequestsPerPost'),
              ) ??
              refused(json.path, WantedValue.ordinaryPostShape),
        );
  });

  /// The platform whose conversations this shape posts to. A platform may
  /// have several shapes, such as Slack's with link previews and without,
  /// and each agency's rules name the one it signed; a message is granted
  /// under a shape only to an endpoint of the same platform.
  final PlatformName platform;

  /// The driver that carries this shape's messages, as signed-off data: the
  /// flight director addresses each grant under this shape to it.
  final DriverName driver;

  final PostDelivery delivery;

  /// This shape's name.
  late final PostShapeId id = PostShapeId._(
    sha256(utf8.encode(jsonEncode(toJson()))),
  );

  /// Every name a conversation must pin for a message of this shape.
  late final Set<PinName> pinNames = Set.unmodifiable({
    ...pinsOfDelivery(delivery),
    ..._bodyPins,
  });

  Iterable<PinName> get _bodyPins;

  /// The field that says which kind of shape this is, and its body.
  Map<String, Object?> get _kindJson;

  /// Whether this posts new messages, each to a conversation that pins
  /// something. A shape that pinned nothing would send every conversation's
  /// messages to one place, and one that changes a message is an
  /// [AnsweredCardShape].
  bool get _postsSomewhere =>
      pinNames.isNotEmpty &&
      switch (delivery) {
        PostAsWebRequests(:final changesAMessage) => !changesAMessage,
        BodiesToPinnedConversation() => true,
      };

  /// Whether [pins] are exactly what a conversation needs for this shape:
  /// one value for each of [pinNames] and no other, each one JSON can
  /// carry; for web requests, a pinned base an https address prefix within
  /// the shape's, each pinned segment one its `oneOf` lists when it has one,
  /// and an address they fill in; for a pinned conversation, a conversation
  /// that isn't empty.
  bool admitsPins(Map<PinName, String> pins) =>
      pins.length == pinNames.length && _fillsPins(pins);

  /// [admitsPins], but for pins this shape doesn't name, for a message that
  /// changes [changed].
  bool _fillsPins(
    Map<PinName, String> pins, {
    ServerAssignedMessageId? changed,
  }) {
    if (!pinNames.every(pins.containsKey) ||
        !pins.values.every(isInterchangeText)) {
      return false;
    }
    switch (delivery) {
      case PostAsWebRequests(:final address):
        if (address.base case final PinnedBase base) {
          final prefix = addressPrefixFromText(pins[base.name]!); // checked
          if (prefix == null || !base.admits(prefix)) return false;
        }
        return address.filledIn((name) => pins[name], changed: changed) != null;
      case BodiesToPinnedConversation(:final conversation):
        return pins[conversation]!.isNotEmpty; // checked above
    }
  }

  /// Whether a message of this shape may go to [to]: an endpoint of the same
  /// platform, whose pins it admits.
  bool admits(PostEndpoint to) =>
      to.platform == platform && admitsPins(to.pinMap);

  /// This shape as JSON:
  ///
  ///     {"platform": <platform name>,
  ///      "driver": <driver name>,
  ///      "webRequests": {"method": "put" or "patch"?,
  ///                      "address": {"base": <base>,
  ///                                  "segments": [<segment>, ...]},
  ///                      "response": <creation reading rule>},
  ///        or "toConversation": {"pinned": <name>},
  ///      "post": {"body": <part>, "maxRequestsPerPost": <int>},
  ///        or "approvalCard": {"escapeTables": {<name>: {<character>:
  ///                                             <string>, ...}, ...},
  ///                            "body": <part>, "mostBytes": <int>?},
  ///        or "answeredCard": {the same three,
  ///                            "pinsNotUsed": [<name>, ...]?},
  ///        or "liveText": {"body": <part>},
  ///        or "notice": {"body": <part>}}
  ///
  /// `<base>` is `{"literal": <address prefix>}` or
  /// `{"pinned": <name>, "within": [<address prefix>, ...]}`, an address
  /// prefix written as text such as `"https://slack.com/api/"`. A
  /// `<segment>` is `{"literal": <text>}` or
  /// `{"pinned": <name>, "oneOf": [<text>, ...]?}`. An answered card's may
  /// have a `method`, which is otherwise a POST, and the segment
  /// `{"changedMessage": {}}`.
  ///
  /// A `<part>` is an object with one field, and a body is always the
  /// `object` one:
  ///
  ///     {"fixed": <any JSON>}
  ///     {"pinned": <name>}
  ///     {"trajectory": {}}
  ///     {"object": {<key>: <part>, ...}}
  ///     {"list": [<part>, ...]}
  ///     {"listOfAtMost": {"most": <int>, "items": [<part>, ...]}}
  ///
  /// or, in a post and live text, of which the last two may only be a value
  /// in an `object`:
  ///
  ///     {"place": {"name": <place name>, "takes": "json" or "text",
  ///                "mayBeLeftOut": false}}
  ///     {"place": {..., "mayBeLeftOut": true}}
  ///     {"onLastMessageOnly": <part>}
  ///
  /// or, in a notice:
  ///
  ///     {"sentence": {"escape": {<character>: <string>, ...},
  ///                   "maxLength": <int>}}
  ///     {"whetherTurnEnds": {"ends": <any JSON>, "goesOn": <any JSON>}}
  ///
  /// or, in an approval card:
  ///
  ///     {"why": <style>}
  ///     {"cardSecret": "approve"} or {"cardSecret": "refuse"}
  ///
  /// or, in an answered card, `why` and:
  ///
  ///     {"result": <style>}
  ///     {"changedMessage": {}}
  ///
  /// and in both, as an entry of a list, once for `whatItDoes` and once for `change`:
  ///
  ///     {"eachField": {"of": "whatItDoes" or "change", "show": [<part>, ...]}}
  ///
  /// whose own parts may be:
  ///
  ///     {"fieldLabel": {}}
  ///     {"fieldValue": <style>}
  ///
  /// or, for the value, an entry of a list whose part holds one `textBlock`,
  /// written `{"textBlock": <style>}`:
  ///
  ///     {"valueInBlocks": <part>}
  ///
  /// A text style is:
  ///
  ///     {"escape": <table name>, "maxLength": <int>, "wrapEvery": <int>?}
  JsonObject toJson() => JsonObject.of({
    'platform': platform.value,
    'driver': driver.name,
    ...encodeDelivery(delivery),
    ..._kindJson,
  });

  @override
  bool operator ==(Object other) => other is PostShape && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'PostShape(${id.hex})';
}

/// The shape of an agent's post: up to [maxRequestsPerPost] messages, each
/// [body] with the connector's contents in its places.
///
/// **Nothing checks what a place holds**, neither its wording nor its
/// layout. What holds a post to its conversation is that a connector hands
/// back contents by place and never a message. So whoever signs a shape
/// checks that every field which says where a message goes, who sees it, who
/// it is from or what kind of message it is, is fixed, pinned or not there
/// at all.
final class OrdinaryPostShape extends PostShape {
  OrdinaryPostShape._(
    super.platform,
    super.driver,
    super.delivery,
    this.body,
    this.maxRequestsPerPost,
  ) : super._();

  /// Null when [maxRequestsPerPost] is below 1, [body] has no place or the
  /// same place twice, or nothing is pinned.
  static OrdinaryPostShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required ObjectPart<InAPost> body,
    required int maxRequestsPerPost,
  }) {
    final places = _placesIn(body);
    if (maxRequestsPerPost < 1 ||
        places.isEmpty ||
        places.map((place) => place.name).toSet().length != places.length) {
      return null;
    }
    final shape = OrdinaryPostShape._(
      platform,
      driver,
      delivery,
      body,
      maxRequestsPerPost,
    );
    return shape._postsSomewhere ? shape : null;
  }

  final ObjectPart<InAPost> body;
  final int maxRequestsPerPost;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'post': {
      'body': encodeField(body),
      'maxRequestsPerPost': maxRequestsPerPost,
    },
  };

  /// The messages a post of [contents] to [to] is, in order, as our side
  /// writes them. Null when this shape doesn't admit [to], when there are no
  /// contents or more than [maxRequestsPerPost], or when one of them doesn't
  /// fit the places its message has.
  List<JsonObject>? messages({
    required PostEndpoint to,
    required TrajectoryId trajectory,
    required List<MessageContents> contents,
  }) {
    if (!admits(to) ||
        contents.isEmpty ||
        contents.length > maxRequestsPerPost) {
      return null;
    }
    final written = <JsonObject>[];
    for (final (index, one) in contents.indexed) {
      final message = writePost(
        body,
        pinned: to.pinned,
        trajectory: trajectory,
        contents: one,
        isLast: index == contents.length - 1,
      );
      if (message == null) return null;
      written.add(message);
    }
    return List.unmodifiable(written);
  }
}

/// The shape of a reply shown while the model is still writing it: [body]
/// with the whole reply so far in its one place, which takes text, an empty
/// one too. It goes only to a pinned conversation, where each message
/// replaces the one before; a web request would post another.
final class LiveTextShape extends PostShape {
  LiveTextShape._(
    super.platform,
    super.driver,
    BodiesToPinnedConversation super.delivery,
    this.body,
    this._place,
  ) : super._();

  /// Null unless [body] has exactly one place, which takes text, and every
  /// part of it is in every message.
  static LiveTextShape? of({
    required PlatformName platform,
    required DriverName driver,
    required BodiesToPinnedConversation delivery,
    required ObjectPart<InAPost> body,
  }) {
    if (_fieldsIn(body).any((field) => field is! MessagePart<InAPost>)) {
      return null;
    }
    return switch (_placesIn(body)) {
      [PlacePart(:final name, takes: PlaceTakes.text)] => LiveTextShape._(
        platform,
        driver,
        delivery,
        body,
        name,
      ),
      _ => null,
    };
  }

  final ObjectPart<InAPost> body;
  final PlaceName _place;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'liveText': {'body': encodeField(body)},
  };

  /// The message that shows [live], the whole reply so far, at [to]. An
  /// empty [live] takes back what was shown. Its line ends are written as
  /// `\n`.
  ///
  /// Null when this shape doesn't admit [to], or when [live] holds a
  /// noncharacter, which JSON can't carry and `PostText.parse` refuses: a
  /// caller that would rather show the rest calls checked_json's
  /// `replaceNonInterchangeCharacters` first, which never makes a text longer
  /// in UTF-8.
  ///
  /// It is shown while a reply is being written and is not a post: nothing
  /// allows it but the live permission the flight director writes.
  JsonObject? message({
    required PostEndpoint to,
    required TrajectoryId trajectory,
    required LiveText live,
  }) {
    final text = withLineFeeds(live.text);
    if (!admits(to) || !isInterchangeText(text)) return null;
    return writePost(
      body,
      pinned: to.pinned,
      trajectory: trajectory,
      contents: MessageContents({_place: JsonValue.parse(text)}),
      isLast: true,
    );
  }
}

/// The shape of a notice that tells a conversation what was refused: one
/// message, [body] with the flight director's sentence in it. Our side writes
/// all of it, and none of its parts is a place for a connector's contents, so
/// no agent's post can be drawn as a notice.
///
/// A person reads words, not shapes: an agent can write the same sentence in
/// a post of its own. Where people must be able to tell, whoever signs a
/// shape gives a notice a look no post on that platform can have.
final class NoticeShape extends PostShape {
  NoticeShape._(super.platform, super.driver, super.delivery, this.body)
    : super._();

  /// Null unless [body] says the sentence exactly once and whether the turn
  /// ends at most once, and something is pinned.
  static NoticeShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required ObjectPart<InANotice> body,
  }) {
    final parts = partsIn(body).toList();
    if (parts.whereType<SentencePart>().length != 1 ||
        parts.whereType<WhetherTurnEndsPart>().length > 1) {
      return null;
    }
    final shape = NoticeShape._(platform, driver, delivery, body);
    return shape._postsSomewhere ? shape : null;
  }

  final ObjectPart<InANotice> body;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'notice': {'body': encodeField(body)},
  };

  /// The message that says [notice] at [to]: its sentence, and, where the
  /// shape has a part for it, whether the turn ends.
  ///
  /// Null when this shape doesn't admit [to]; when the sentence, escaped, is
  /// longer than its part takes; or when the message is more than checked_json
  /// holds.
  JsonObject? message({
    required PostEndpoint to,
    required TrajectoryId trajectory,
    required RefusalNotice notice,
  }) => admits(to)
      ? writeNotice(
          body,
          pinned: to.pinned,
          trajectory: trajectory,
          sentence: notice.sentence.value,
          endsTurn: notice.turn.isOver,
        )
      : null;
}

/// The shape of a card a person approves an action with: one message, all of
/// which our side writes from this shape and the card's [ApprovalCardContent].
/// None of its parts is a place for a connector's contents, so no connector
/// has a say in what a person approves.
///
/// Nothing checks a finished card. What a phone does with one (a date, a
/// symbol, a line too long) is for each connector's tests to find, on real
/// devices, with cards [write] gives.
final class ApprovalCardShape extends PostShape {
  ApprovalCardShape._(
    super.platform,
    super.driver,
    super.delivery,
    Map<EscapeTableName, EscapeTable> escapeTables,
    this.body,
    this.mostBytes,
  ) : escapeTables = Map.unmodifiable(escapeTables),
      super._();

  /// Null when a person couldn't see what they approve or answer it: unless
  /// [body] shows each field of `whatItDoes` once and each field of `change`
  /// once, each with its label once and its value once, and holds each
  /// button's secret once. Null too when it shows the agent's reason more than
  /// once; when a value's block doesn't hold one part of it; when an escape
  /// table it names isn't given, or one holds text JSON can't carry or would
  /// hide a character; when
  /// [mostBytes] is below 1; or when nothing is pinned.
  static ApprovalCardShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required Map<EscapeTableName, EscapeTable> escapeTables,
    required ObjectPart<InACard> body,
    int? mostBytes,
  }) {
    final parts = partsIn(body).toList();
    if (!_showsWhatItIsAbout(parts, escapeTables, mostBytes)) return null;
    for (final button in CardButton.values) {
      final secrets = parts.whereType<CardSecretPart>().where(
        (part) => part.button == button,
      );
      if (secrets.length != 1) return null;
    }
    final shape = ApprovalCardShape._(
      platform,
      driver,
      delivery,
      escapeTables,
      body,
      mostBytes,
    );
    return shape._postsSomewhere ? shape : null;
  }

  /// The tables [body]'s texts are escaped by.
  final Map<EscapeTableName, EscapeTable> escapeTables;

  final ObjectPart<InACard> body;

  /// The most bytes of UTF-8 the whole card may be, as JSON; null when the
  /// platform has no limit a text's own doesn't keep it under.
  final int? mostBytes;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'approvalCard': _encodeCard(escapeTables, encodeField(body), mostBytes),
  };

  /// The card that says [content] at [to], its buttons carrying [secrets]: the
  /// very message a grant sends, so a connector tests its layout with this,
  /// and whether an action fits a card can be asked before anyone is.
  CardWriting write({
    required PostEndpoint to,
    required TrajectoryId trajectory,
    required ApprovalCardContent content,
    required ApprovalCardSecrets secrets,
  }) => admits(to)
      ? _written(
          writeCard(
            body,
            escapeTables: escapeTables,
            pinned: to.pinned,
            trajectory: trajectory,
            content: content,
            secrets: secrets,
          ),
          mostBytes,
        )
      : const CardNotForThisConversation();
}

/// The shape of a card once it is answered, which replaces it for everyone:
/// the card's own words and how it ended ([CardResultPart]). It can hold no
/// secret, by type, so it has no button that works.
///
/// It changes the message that was posted and never posts one: the request
/// names that message, in its address or its body.
final class AnsweredCardShape extends PostShape {
  AnsweredCardShape._(
    super.platform,
    super.driver,
    super.delivery,
    Map<EscapeTableName, EscapeTable> escapeTables,
    this.body,
    this.mostBytes,
    Set<PinName> pinsNotUsed,
  ) : escapeTables = Map.unmodifiable(escapeTables),
      pinsNotUsed = Set.unmodifiable(pinsNotUsed),
      super._();

  /// Null unless [delivery] is by web request; the message being changed is
  /// named in its address or in [body]; [body] says how the card ended once,
  /// and shows the fields, the reason and their texts as
  /// [ApprovalCardShape.of] asks; there is room to say how it ended for
  /// anyone whose name is at most [longestPersonNameOnACard] letters, digits,
  /// spaces and hyphens; something is pinned; and nothing in [pinsNotUsed]
  /// is.
  static AnsweredCardShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required Map<EscapeTableName, EscapeTable> escapeTables,
    required ObjectPart<InAnAnsweredCard> body,
    int? mostBytes,
    Set<PinName> pinsNotUsed = const {},
  }) {
    final parts = partsIn(body).toList();
    final namesTheMessage = switch (delivery) {
      PostAsWebRequests(:final address) =>
        address.segments.any((segment) => segment is ChangedMessageSegment) ||
            parts.any((part) => part is ChangedMessagePart),
      BodiesToPinnedConversation() => false,
    };
    if (!namesTheMessage ||
        parts.whereType<CardResultPart>().length != 1 ||
        !_showsWhatItIsAbout(parts, escapeTables, mostBytes)) {
      return null;
    }
    final style = parts.whereType<CardResultPart>().single.style;
    if (!_hasRoomForAnyResult(style, escapeTables[style.escape]!)) return null;
    final shape = AnsweredCardShape._(
      platform,
      driver,
      delivery,
      escapeTables,
      body,
      mostBytes,
      pinsNotUsed,
    );
    return shape.pinNames.isEmpty || shape.pinNames.any(pinsNotUsed.contains)
        ? null
        : shape;
  }

  /// The tables [body]'s texts are escaped by.
  final Map<EscapeTableName, EscapeTable> escapeTables;

  final ObjectPart<InAnAnsweredCard> body;

  /// As [ApprovalCardShape.mostBytes].
  final int? mostBytes;

  /// The pins of the card's conversation that this shape has no use for, such
  /// as the thread a Slack card is in, since a platform may take nothing but
  /// the message's id. Signed off by name, so a shape that forgets a pin that
  /// says which message is meant fits no conversation.
  final Set<PinName> pinsNotUsed;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'answeredCard': {
      ..._encodeCard(escapeTables, encodeField(body), mostBytes),
      if (pinsNotUsed.isNotEmpty)
        'pinsNotUsed': [for (final name in pinsNotUsed) name.value],
    },
  };

  /// Whether [pins] are exactly the ones this shape fills in and the ones it
  /// says it has no use for ([pinsNotUsed]).
  @override
  bool admitsPins(Map<PinName, String> pins) =>
      pins.length == pinNames.length + pinsNotUsed.length &&
      pinsNotUsed.every(pins.containsKey) &&
      _fillsPins(pins, changed: _anyMessage);

  static final _anyMessage = ServerAssignedMessageId.parse('1')!;

  /// The card that replaces [posted], saying [content] and [result]: the very
  /// message a grant sends, so a connector tests its layout with this.
  CardWriting write({
    required PostedMessage posted,
    required TrajectoryId trajectory,
    required ApprovalCardContent content,
    required CardResult result,
  }) => !admits(posted.to) || !_fillsPins(posted.to.pinMap, changed: posted.id)
      ? const CardNotForThisConversation()
      : _written(
          writeCard(
            body,
            escapeTables: escapeTables,
            pinned: posted.to.pinned,
            trajectory: trajectory,
            content: content,
            result: result,
            changed: posted.id,
          ),
          mostBytes,
        );
}

/// One or more pin names, each once: none is written as no field.
Set<PinName> _decodePinsNotUsed(JsonValue json) {
  final names = [
    for (final name in json.asList())
      parsedOrRefused(name, PinName.parse, WantedValue.pinName),
  ];
  final set = names.toSet();
  return names.isEmpty || set.length != names.length
      ? refused(json.path, WantedValue.pinsNotUsed)
      : set;
}

Map<EscapeTableName, EscapeTable> _decodeEscapeTables(
  RecordingJsonReader r,
) => {
  for (final (:where, :key, :value)
      in r.object('escapeTables').decodedFields(decodeEscapeTable))
    EscapeTableName.parse(key) ?? refused(where, WantedValue.escapeTableName):
        value,
};

Map<String, Object?> _encodeCard(
  Map<EscapeTableName, EscapeTable> escapeTables,
  Map<String, Object?> body,
  int? mostBytes,
) => {
  'escapeTables': {
    for (final MapEntry(:key, :value) in escapeTables.entries)
      key.value: encodeEscapeTable(value),
  },
  'body': body,
  'mostBytes': ?mostBytes,
};

/// What came of writing [card], once [mostBytes] is asked too.
CardWriting _written(
  ({JsonObject? card, WhatIsTooLong? tooLong}) written,
  int? mostBytes,
) {
  final (:card, :tooLong) = written;
  if (card == null) return CardTooLong(tooLong ?? const WholeCardIsTooLong());
  return mostBytes != null && utf8.encode(jsonEncode(card)).length > mostBytes
      ? const CardTooLong(WholeCardIsTooLong())
      : CardWritten(card);
}

/// Whether [style] has room for how a card ended, whoever answered it: a card
/// that went out could otherwise never say it was answered. [table] is the
/// one it names.
bool _hasRoomForAnyResult(CardTextStyle style, EscapeTable table) =>
    [
      const CardTimedOut(),
      for (final name in _longestNamesOnceWrittenBy(table)) ...[
        CardApproved(name),
        CardRefused(name),
      ],
    ].every(
      (result) =>
          wholeText(result.words.value, table, style.wrapEvery).length <=
          style.maxLength,
    );

/// The names of [longestPersonNameOnACard] characters that [table] writes
/// longest: the letter or digit it makes longest, in one run, and with a space
/// or a hyphen after each, which may be escaped and wrapped too.
Iterable<CardPersonName> _longestNamesOnceWrittenBy(EscapeTable table) {
  const lettersAndDigits =
      'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';
  final longest = lettersAndDigits
      .split('')
      .reduce(
        (a, b) => table.escape(b).length > table.escape(a).length ? b : a,
      );
  return [
    for (final between in ['', ' ', '-'])
      CardPersonName.of(
        // It ends in a letter or digit, as a name does.
        ('$longest$between' * longestPersonNameOnACard).substring(
              0,
              longestPersonNameOnACard - 1,
            ) +
            longest,
      )!, // letters, digits, spaces and hyphens
  ];
}

/// Whether a card of [parts] shows what it is about: each field of
/// `whatItDoes` and of `change` once, with its label and its value, and the
/// agent's reason at most once, in texts written by [escapeTables] that hide
/// nothing.
bool _showsWhatItIsAbout(
  List<ListEntry> parts,
  Map<EscapeTableName, EscapeTable> escapeTables,
  int? mostBytes,
) {
  final tables = escapeTables.values.every(
    (table) => table.replacements.every(
      (r) =>
          isInterchangeText(r.$1) &&
          isInterchangeText(r.$2) &&
          _shows(r.$1, r.$2),
    ),
  );
  final styles = [
    for (final part in parts)
      if (part
          case WhyPart(:final style) ||
              CardResultPart(:final style) ||
              FieldValuePart(:final style) ||
              TextBlockPart(:final style))
        style,
  ];
  return tables &&
      styles.every((style) => escapeTables.containsKey(style.escape)) &&
      (mostBytes == null || mostBytes >= 1) &&
      parts.whereType<WhyPart>().length <= 1 &&
      CardFields.values.every(
        (fields) =>
            parts
                .whereType<EachField>()
                .where((each) => each.fields == fields)
                .length ==
            1,
      ) &&
      parts.whereType<EachField>().every(_showsALabelAndAValue);
}

/// Whether a card still shows [character] once it is written as
/// [replacement]: something visible for a visible one, and something at all
/// for a space or a line end. A U+200E, which keeps words in order, is
/// never written as anything else.
bool _shows(String character, String replacement) =>
    switch (character.runes.single) {
      0x200E => false,
      0x20 || 0x0A => replacement.isNotEmpty,
      _ =>
        replacement.runes
            .map(String.fromCharCode)
            .any(
              (one) =>
                  one.trim().isNotEmpty && showHiddenCharacters(one) == one,
            ),
    };

bool _showsALabelAndAValue(EachField each) {
  final parts = partsIn(each).toList();
  final inBlocks = parts.whereType<ValueInBlocks>();
  return parts.whereType<FieldLabelPart>().length == 1 &&
      parts.whereType<FieldValuePart>().length + inBlocks.length == 1 &&
      inBlocks.every(
        (value) => partsIn(value).whereType<TextBlockPart>().length == 1,
      );
}

/// What came of writing a card: [CardWritten], or a [CardNotWritten].
sealed class CardWriting {
  const CardWriting();
}

/// The whole card. One that isn't answered yet has its buttons' secrets in it,
/// so neither it nor its [message] must ever reach the model or a log.
final class CardWritten extends CardWriting {
  const CardWritten(this.message);

  final JsonObject message;

  @override
  String toString() => 'CardWritten(not shown)';
}

/// Why no card was written: [CardTooLong] or [CardNotForThisConversation].
sealed class CardNotWritten extends CardWriting {
  const CardNotWritten();
}

/// The shape has no room for the content, because of [what]. Nothing is ever
/// cut short to fit.
final class CardTooLong extends CardNotWritten {
  const CardTooLong(this.what);

  final WhatIsTooLong what;
}

/// The shape doesn't admit the conversation.
final class CardNotForThisConversation extends CardNotWritten {
  const CardNotForThisConversation();
}

List<PlacePart> _placesIn(ObjectPart<InAPost> body) =>
    partsIn(body).whereType<PlacePart>().toList();

Iterable<PinName> _pinsInParts(ObjectPart body) =>
    partsIn(body).whereType<PinnedPart>().map((part) => part.name);

/// Every value of every object in [body].
Iterable<MessageField<InAPost>> _fieldsIn(ObjectPart<InAPost> body) =>
    partsIn(body)
        .whereType<ObjectPart<InAPost>>()
        .expand((object) => object.fields.values);
