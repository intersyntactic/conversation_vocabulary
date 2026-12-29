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
/// - [ApprovalCardShape], a card a person approves an action with: no places.
///   The connector draws the whole card, and it is granted only when every
///   part is exactly what the shape and the card's texts say.
/// - [LiveTextShape], a reply while it is written: one place, for the text.
/// - [NoticeShape], our side's word that something was refused: no places, and
///   no connector draws it.
library;

import 'dart:convert' show jsonEncode, utf8;

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart' show Sha256Name, sha256;
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName, LiveText;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show TrajectoryId;

import 'approval_card_secret.dart';
import 'card_body_node.dart';
import 'escape_table.dart';
import 'message_parts.dart';
import 'platform_name.dart';
import 'post_address.dart';
import 'post_endpoint.dart';
import 'post_text.dart';
import 'refused.dart';
import 'shape_names.dart';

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
                  escapeTables: {
                    for (final (:where, :key, :value)
                        in c
                            .object('escapeTables')
                            .decodedFields(decodeEscapeTable))
                      EscapeTableName.parse(key) ??
                              refused(where, WantedValue.escapeTableName):
                          value,
                  },
                  templates: {
                    for (final (:where, :key, :value)
                        in c.object('templates').decodedFields(decodeCardNode))
                      TemplateName.parse(key) ??
                              refused(where, WantedValue.templateName):
                          value,
                  },
                  body: parsedOrRefused(
                    c.value('body'),
                    TemplateName.parse,
                    WantedValue.templateName,
                  ),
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

  /// Whether [pins] are exactly what a conversation needs for this shape:
  /// one value for each of [pinNames] and no other, each one JSON can
  /// carry; for web requests, a pinned base an https address prefix within
  /// the shape's, each pinned segment one its `oneOf` lists when it has one,
  /// and an address they fill in; for a pinned conversation, a conversation
  /// that isn't empty.
  bool admitsPins(Map<PinName, String> pins) {
    if (pins.length != pinNames.length ||
        !pinNames.every(pins.containsKey) ||
        !pins.values.every(isInterchangeText)) {
      return false;
    }
    switch (delivery) {
      case PostAsWebRequests(:final address):
        if (address.base case final PinnedBase base) {
          final prefix = addressPrefixFromText(pins[base.name]!); // checked
          if (prefix == null || !base.admits(prefix)) return false;
        }
        return address.filledIn((name) => pins[name]) != null;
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
  ///      "webRequests": {"address": {"base": <base>,
  ///                                  "segments": [<segment>, ...]},
  ///                      "response": <creation reading rule>},
  ///        or "toConversation": {"pinned": <name>},
  ///      "post": {"body": <part>, "maxRequestsPerPost": <int>},
  ///        or "approvalCard": {"escapeTables": {<name>: {<character>:
  ///                                             <string>, ...}, ...},
  ///                            "templates": {<name>: <node>, ...},
  ///                            "body": <template name>},
  ///        or "liveText": {"body": <part>},
  ///        or "notice": {"body": <part>}}
  ///
  /// `<base>` is `{"literal": <address prefix>}` or
  /// `{"pinned": <name>, "within": [<address prefix>, ...]}`, an address
  /// prefix written as text such as `"https://slack.com/api/"`. A
  /// `<segment>` is `{"literal": <text>}` or
  /// `{"pinned": <name>, "oneOf": [<text>, ...]?}`.
  ///
  /// A `<part>` is an object with one field, and a body is always the
  /// `object` one:
  ///
  ///     {"fixed": <any JSON>}
  ///     {"pinned": <name>}
  ///     {"trajectory": {}}
  ///     {"object": {<key>: <part>, ...}}
  ///     {"list": [<part>, ...]}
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
  /// A card's `<node>` is an object with one field:
  ///
  ///     {"literal": <any JSON>}
  ///     {"object": {<key>: <node>, ...}}
  ///     {"listInOrder": [<template name>, ...]}
  ///     {"pinned": <name>}
  ///     {"text": {"escape": <table name>, "maxLength": <int>,
  ///               "nonEmpty": <bool>, "source": <text source>}}
  ///     {"trajectory": {}}
  ///     {"cardSecret": "approve"} or {"cardSecret": "refuse"}
  ///     {"template": <template name>}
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
    return shape.pinNames.isEmpty ? null : shape;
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
    final parts = partsIn(body);
    if (parts.whereType<SentencePart>().length != 1 ||
        parts.whereType<WhetherTurnEndsPart>().length > 1) {
      return null;
    }
    final shape = NoticeShape._(platform, driver, delivery, body);
    return shape.pinNames.isEmpty ? null : shape;
  }

  final ObjectPart<InANotice> body;

  @override
  Iterable<PinName> get _bodyPins => _pinsInParts(body);

  @override
  Map<String, Object?> get _kindJson => {
    'notice': {'body': encodeField(body)},
  };

  /// The message that says [sentence] at [to], and, where the shape has a
  /// part for it, whether the refusal [endsTurn]. Null when this shape
  /// doesn't admit [to]; when [sentence], escaped, is longer than its part
  /// takes; or when the message is more than checked_json holds.
  JsonObject? message({
    required PostEndpoint to,
    required TrajectoryId trajectory,
    required PostText sentence,
    required bool endsTurn,
  }) => admits(to)
      ? writeNotice(
          body,
          pinned: to.pinned,
          trajectory: trajectory,
          sentence: sentence.value,
          endsTurn: endsTurn,
        )
      : null;
}

/// The shape of a card a person approves an action with: one message, whose
/// every part is a [BodyNode]. None of those is a place for a connector's
/// contents, so no card shape can have one.
final class ApprovalCardShape extends PostShape {
  ApprovalCardShape._(
    super.platform,
    super.driver,
    super.delivery,
    Map<EscapeTableName, EscapeTable> escapeTables,
    Map<TemplateName, BodyNode> templates,
    this.body,
  ) : escapeTables = Map.unmodifiable(escapeTables),
      templates = Map.unmodifiable(templates),
      super._();

  /// Null when the shape couldn't be granted as a person must see it: a
  /// template or escape table it names isn't given, [body] isn't a template,
  /// a template is only another template's name round a loop, a string JSON
  /// can't carry, a card some body of which could leave out a non-empty
  /// `whatItDoes` or `change` slot, since a person must see what they
  /// approve, a card some body of which could leave out either button's
  /// secret, or every body of which holds one twice, or that could spell a
  /// secret's mark in anything but a [CardSecretNode], or nothing pinned.
  static ApprovalCardShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required Map<EscapeTableName, EscapeTable> escapeTables,
    required Map<TemplateName, BodyNode> templates,
    required TemplateName body,
  }) {
    if (!templates.containsKey(body)) return null;
    final escapesCarried = escapeTables.values.every(
      (table) => table.replacements.every(
        (r) => isInterchangeText(r.$1) && isInterchangeText(r.$2),
      ),
    );
    if (!escapesCarried) return null;
    bool resolves(BodyNode node) => switch (node) {
      LiteralNode() ||
      PinnedNode() ||
      TrajectoryNode() ||
      CardSecretNode() => true,
      ObjectNode(:final fields) =>
        fields.keys.every(isInterchangeText) && fields.values.every(resolves),
      ListInOrderNode(:final items) => items.every(templates.containsKey),
      TextNode(:final escape) => escapeTables.containsKey(escape),
      TemplateNode(:final name) => templates.containsKey(name),
    };
    if (!templates.values.every(resolves)) return null;
    if (templates.values.any(spellsCardSecretMark)) return null;
    final held = leastInEveryBody(TemplateNode(body), templates);
    if (held[TextSource.whatItDoes] == 0 || held[TextSource.change] == 0) {
      return null;
    }
    // A body without a button's secret has a button nobody can press, and
    // ApprovalCardGrant.of sends each exactly once, so a shape that must hold
    // one twice could never be used.
    if (CardButton.values.any((button) => held[button] != 1)) return null;
    for (final start in templates.keys) {
      final seen = {start};
      var node = templates[start];
      while (node is TemplateNode) {
        if (!seen.add(node.name)) return null;
        node = templates[node.name];
      }
    }
    final shape = ApprovalCardShape._(
      platform,
      driver,
      delivery,
      escapeTables,
      templates,
      body,
    );
    return shape.pinNames.isEmpty ? null : shape;
  }

  final Map<EscapeTableName, EscapeTable> escapeTables;
  final Map<TemplateName, BodyNode> templates;

  /// The template the card's body must fit.
  final TemplateName body;

  /// Every text slot the card can hold, each once, with its escape table, its
  /// `maxLength` in UTF-16 code units, whether it must be non-empty, and the
  /// card text it holds, in the order a walk from [body] first reaches them.
  late final List<TextSlot> textSlots = List.unmodifiable(
    textSlotsFrom(body, templates, escapeTables),
  );

  @override
  Iterable<PinName> get _bodyPins => templates.values.expand(pinsInCard);

  @override
  Map<String, Object?> get _kindJson => {
    'approvalCard': {
      'escapeTables': {
        for (final MapEntry(:key, :value) in escapeTables.entries)
          key.value: {for (final (from, to) in value.replacements) from: to},
      },
      'templates': {
        for (final MapEntry(:key, :value) in templates.entries)
          key.value: encodeCardNode(value),
      },
      'body': body.value,
    },
  };
}

List<PlacePart> _placesIn(ObjectPart<InAPost> body) =>
    partsIn(body).whereType<PlacePart>().toList();

Iterable<PinName> _pinsInParts<K extends MessageKind>(ObjectPart<K> body) =>
    partsIn(body).whereType<PinnedPart<K>>().map((part) => part.name);

/// Every value of every object in [body].
Iterable<MessageField<InAPost>> _fieldsIn(ObjectPart<InAPost> body) =>
    partsIn(body)
        .whereType<ObjectPart<InAPost>>()
        .expand((object) => object.fields.values);
