/// A post shape: how one platform's posts look on the wire, as data a
/// connector declares and Nick signs off, so no core program links a
/// connector's code.
///
/// A shape says which driver carries a post and how (as web requests to an
/// address, or as bodies to a pinned conversation), and what its JSON body
/// may be: fixed literals, values the conversation pins, the trajectory's
/// id, a streamed piece's position, and text slots, each naming the
/// approved text it is cut from. The flight director grants a drawn
/// post only when each body fits the shape and each text slot is exactly an
/// escaped run of the approved text its source names (see `GrantToPost.of`). So every byte
/// that leaves is a part of a signed-off shape, approved text, a pinned
/// value the relay vouched for, or a value the flight director fills in
/// from its own records: the trajectory's id and a piece's position.
///
/// A known limit, accepted: which templates a drawing uses, and in what
/// order, is a covert channel. Only a tampered drawing program could use
/// it; it carries a few bits a post and no new bytes, and closing it would
/// need the connector's parser in the core.
library;

import 'dart:convert' show jsonEncode, utf8;

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart' show Sha256Name, sha256;
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart'
    show DriverName;
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, HttpsOrigin, Origin, PathPrefix, WebPath;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show CreationReadingRule;

import 'approval_card_secret.dart';
import 'platform_name.dart';
import 'escape_table.dart';
import 'refused.dart';
import 'shape_names.dart';

/// How a shape's bodies leave, by the shape's driver: as web requests to an
/// address ([PostAsWebRequests]), or as bodies to the conversation a pin
/// names ([BodiesToPinnedConversation]).
sealed class PostDelivery {
  const PostDelivery();
}

/// Each body sent as one HTTPS POST to [address], following no redirect,
/// and each response read by [response].
final class PostAsWebRequests extends PostDelivery {
  PostAsWebRequests._(this.address, this.response);

  /// Posts to [base] then [segments], read by [response]; null when a
  /// literal segment holds text JSON can't carry.
  static PostAsWebRequests? of({
    required AddressBase base,
    required List<PathSegment> segments,
    required CreationReadingRule response,
  }) =>
      segments.every(
        (segment) => switch (segment) {
          LiteralSegment(:final text) => isInterchangeText(text),
          PinnedSegment() => true,
        },
      )
      ? PostAsWebRequests._(PostAddress._(base, segments), response)
      : null;

  final PostAddress address;
  final CreationReadingRule response;
}

/// Each body handed to the shape's driver for the conversation the pin
/// [conversation] names, such as xflow's margin thread; no web request.
final class BodiesToPinnedConversation extends PostDelivery {
  const BodiesToPinnedConversation(this.conversation);

  final PinName conversation;
}

/// Where a shape's posts are sent: a [base] address and [segments] after it.
final class PostAddress {
  PostAddress._(this.base, Iterable<PathSegment> segments)
    : segments = List.unmodifiable(segments);

  final AddressBase base;
  final List<PathSegment> segments;

  /// The address [pins] fill in: the base, then each segment percent-encoded
  /// as one segment, so a pinned value can't add a `/`, `?` or `#`. Null
  /// when a pin is missing or the result isn't a path the address
  /// vocabulary takes, such as one holding a `..` segment.
  ({Origin origin, WebPath path})? filledIn(String? Function(PinName) pins) {
    final prefix = switch (base) {
      LiteralBase(:final prefix) => prefix,
      PinnedBase(:final name) => switch (pins(name)) {
        final text? => addressPrefixFromText(text),
        null => null,
      },
    };
    if (prefix == null) return null;
    final encoded = <String>[];
    for (final segment in segments) {
      final text = switch (segment) {
        LiteralSegment(:final text) => text,
        PinnedSegment(:final name) => pins(name),
      };
      if (text == null || text.isEmpty) return null;
      encoded.add(Uri.encodeComponent(text));
    }
    final path = WebPath.parse(
      '${prefix.pathPrefix.value}${encoded.join('/')}',
    );
    return path == null ? null : (origin: prefix.origin, path: path);
  }
}

/// The start of a shape's address: fixed, or pinned within signed-off
/// prefixes.
sealed class AddressBase {
  const AddressBase();
}

/// An address that starts at one fixed https [prefix], such as
/// `https://slack.com/api/`.
final class LiteralBase extends AddressBase {
  const LiteralBase._(this.prefix);

  /// [prefix] as a base; null unless its origin is https.
  static LiteralBase? of(AddressPrefix prefix) =>
      HttpsOrigin.of(prefix.origin) == null ? null : LiteralBase._(prefix);

  final AddressPrefix prefix;
}

/// An address that starts at the conversation's pinned [name], such as
/// Teams' `serviceUrl`, which must lie within one of [within].
final class PinnedBase extends AddressBase {
  PinnedBase._(this.name, Iterable<AddressPrefix> within)
    : within = List.unmodifiable(within);

  /// A base pinned at [name] within [within]; null when [within] is empty or
  /// one of them isn't https.
  static PinnedBase? of(PinName name, List<AddressPrefix> within) =>
      within.isEmpty || within.any((p) => HttpsOrigin.of(p.origin) == null)
      ? null
      : PinnedBase._(name, within);

  final PinName name;
  final List<AddressPrefix> within;

  /// Whether [prefix] lies within one of [within], compared as parsed
  /// addresses, never as text: `https://a.example.evil/` is not within
  /// `https://a.example/`.
  bool admits(AddressPrefix prefix) => within.any(
    (w) => w.covers(
      prefix.origin,
      WebPath.parse(prefix.pathPrefix.value)!, // a path prefix is a path
    ),
  );
}

/// One segment of a shape's path after its base.
sealed class PathSegment {
  const PathSegment();
}

/// A fixed segment, such as `chat.postMessage`, sent percent-encoded.
final class LiteralSegment extends PathSegment {
  const LiteralSegment._(this.text);

  /// [text] as a segment; null when it is empty.
  static LiteralSegment? of(String text) =>
      text.isEmpty ? null : LiteralSegment._(text);

  final String text;
}

/// The conversation's pinned [name] as one segment, such as Teams'
/// conversation id.
final class PinnedSegment extends PathSegment {
  const PinnedSegment(this.name);

  final PinName name;
}

/// What a part of a post's JSON body may be.
sealed class BodyNode {
  const BodyNode();
}

/// Exactly [value], such as WhatsApp's `"messaging_product": "whatsapp"`
/// or `"preview_url": false`.
final class LiteralNode extends BodyNode {
  const LiteralNode(this.value);

  final JsonValue value;
}

/// An object with exactly [fields]' keys, each fitting its node.
final class ObjectNode extends BodyNode {
  ObjectNode(Map<String, BodyNode> fields) : fields = Map.unmodifiable(fields);

  final Map<String, BodyNode> fields;
}

/// A list of [min] to [max] items, each fitting any one of [items], such as
/// a Teams post's paragraphs and headings. A drawing may repeat them, put
/// them in any order or leave one out, so this is for a layout that depends
/// on the text; a [ListInOrderNode] signs off a fixed one.
final class ListNode extends BodyNode {
  ListNode._(Iterable<TemplateName> items, this.min, this.max)
    : items = List.unmodifiable(items);

  /// Null when [items] is empty, [min] is negative or [max] is below [min].
  static ListNode? of(
    List<TemplateName> items, {
    required int min,
    required int max,
  }) => items.isEmpty || min < 0 || max < min
      ? null
      : ListNode._(items, min, max);

  /// The templates an item may fit.
  final List<TemplateName> items;
  final int min;
  final int max;
}

/// A list of exactly what [places] say, in order, such as a Teams approval
/// card's heading, account, heading, change. Unlike a [ListNode], nothing
/// can be left out or repeated, so what it shows, and in what order, is
/// signed off.
final class ListInOrderNode extends BodyNode {
  ListInOrderNode._(Iterable<PlaceInOrder> places)
    : places = List.unmodifiable(places);

  /// Null when [places] is empty.
  static ListInOrderNode? of(List<PlaceInOrder> places) =>
      places.isEmpty ? null : ListInOrderNode._(places);

  /// What the list holds, first to last.
  final List<PlaceInOrder> places;
}

/// What stands at one place of a [ListInOrderNode].
sealed class PlaceInOrder {
  const PlaceInOrder();

  /// The template each item here fits.
  TemplateName get template;
}

/// One item, fitting [template].
final class OneItem extends PlaceInOrder {
  const OneItem(this.template);

  @override
  final TemplateName template;
}

/// The whole of the card text [source] names, over as many items as it
/// takes, up to [max], for a platform whose blocks are shorter than the
/// text. Each item fits [template] and holds one part in its
/// [TextPartNode]; `textInParts` makes the parts.
final class TextInParts extends PlaceInOrder {
  const TextInParts._(this.source, this.template, this.max);

  /// Null when [max] is below 1, or [source] isn't a card's `whatItDoes` or
  /// `change`: a card's `why` keeps its natural order, which a cut line
  /// would lose, and a post is cut by its drawing program.
  static TextInParts? of(
    TextSource source,
    TemplateName template, {
    required int max,
  }) => switch (source) {
    TextSource.whatItDoes ||
    TextSource.change => max < 1 ? null : TextInParts._(source, template, max),
    TextSource.post || TextSource.why => null,
  };

  final TextSource source;

  @override
  final TemplateName template;

  /// The most items the text may take; a longer text doesn't fit.
  final int max;
}

/// The part of a card's text one item of a [TextInParts] holds, escaped by
/// [escape], at most [maxLength] UTF-16 code units.
final class TextPartNode extends BodyNode {
  const TextPartNode._(this.escape, this.maxLength);

  /// Null when [maxLength] is below 1.
  static TextPartNode? of(EscapeTableName escape, {required int maxLength}) =>
      maxLength < 1 ? null : TextPartNode._(escape, maxLength);

  final EscapeTableName escape;
  final int maxLength;
}

/// The string the conversation pins at [name].
final class PinnedNode extends BodyNode {
  const PinnedNode(this.name);

  final PinName name;
}

/// Which approved text a [TextNode] is cut from. A shape's slots are all
/// [post], or all from a card's three texts, never both.
enum TextSource {
  /// A post's text and footer, as `textSlotSources` gives them.
  post('post'),

  /// An approval card's reason: the agent's own words.
  why('why'),

  /// An approval card's account of the action, made by the flight director.
  whatItDoes('whatItDoes'),

  /// An approval card's action, exactly as it will be granted.
  change('change');

  const TextSource(this.wire);

  /// The source as a shape's JSON writes it.
  final String wire;

  /// The source whose [wire] is [s]; null unless one is.
  static TextSource? parse(String s) {
    for (final source in values) {
      if (source.wire == s) return source;
    }
    return null;
  }
}

/// A string that is a run of the approved text [source] names, escaped by
/// [escape], at most [maxLength] UTF-16 code units, and not empty when
/// [nonEmpty].
final class TextNode extends BodyNode {
  const TextNode._(this.escape, this.maxLength, this.nonEmpty, this.source);

  /// Null when [maxLength] is below 1.
  static TextNode? of(
    EscapeTableName escape, {
    required int maxLength,
    required bool nonEmpty,
    required TextSource source,
  }) => maxLength < 1 ? null : TextNode._(escape, maxLength, nonEmpty, source);

  final EscapeTableName escape;
  final int maxLength;
  final bool nonEmpty;
  final TextSource source;
}

/// The posting trajectory's id in hex, such as the data of Teams' button
/// that closes it.
final class TrajectoryNode extends BodyNode {
  const TrajectoryNode();
}

/// The piece's [StreamPosition] as `{"call": <hex>, "seq": <int>}`, which
/// the flight director fills in from its checked grant, never a drawing.
final class StreamPositionNode extends BodyNode {
  const StreamPositionNode();
}

/// The secret an approval card's [button] carries. A drawing never sees it:
/// it puts [mark] here, and nothing else fits, and the grant sends the
/// secret in its place, a string.
///
/// A body holds each button's secret exactly once. This package can't tell
/// what a button is, so whoever signs a shape checks that each secret sits
/// in its own button's data and nowhere else: in data both buttons send, or
/// anywhere a person sees, a refusal would carry the secret that approves.
final class CardSecretNode extends BodyNode {
  const CardSecretNode(this.button);

  final CardButton button;

  /// What a drawing puts here: `{"cardSecret": "approve"}` or
  /// `{"cardSecret": "refuse"}`. An object, so no text, pin or id, each a
  /// string, can ever stand for one.
  JsonObject get mark => JsonObject.of({'cardSecret': button.wire});
}

/// Whatever template [name] allows.
final class TemplateNode extends BodyNode {
  const TemplateNode(this.name);

  final TemplateName name;
}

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

/// The bytes a shape signs off to join a post's text and footer in one
/// text slot, such as `"\n\n"`: text JSON can carry, never empty, with no
/// carriage return, since the check reads line ends as `\n`.
final class FooterJoin {
  const FooterJoin._(this.text);

  /// [s] as a footer join; null when it is empty, holds a `\r`, or holds
  /// text JSON can't carry.
  static FooterJoin? parse(String s) =>
      s.isEmpty || s.contains('\r') || !isInterchangeText(s)
      ? null
      : FooterJoin._(s);

  final String text;

  @override
  bool operator ==(Object other) => other is FooterJoin && other.text == text;

  @override
  int get hashCode => text.hashCode;
}

/// How one [platform]'s posts look: which [driver] carries them and how
/// ([delivery]), what each body may be ([templates], starting at [body]),
/// how its text slots escape ([escapeTables]), how many bodies one post
/// may take ([maxRequestsPerPost]), and whether a post's text and footer
/// may share a slot ([footerJoin]).
///
/// It names no headers: the request's content type is set where it is
/// granted, and its account by the web driver.
final class PostShape {
  PostShape._(
    this.platform,
    this.driver,
    this.delivery,
    Map<EscapeTableName, EscapeTable> escapeTables,
    Map<TemplateName, BodyNode> templates,
    this.body,
    this.maxRequestsPerPost,
    this.footerJoin,
  ) : escapeTables = Map.unmodifiable(escapeTables),
      templates = Map.unmodifiable(templates);

  /// A shape, or null when it is incomplete: a template or escape table
  /// named but not given, [body] not among [templates], a template that is
  /// only another template's name round a loop, [maxRequestsPerPost] below
  /// 1, a string JSON can't carry, text slots cut from both a post's text
  /// and a card's, a card some body of which could leave out a non-empty
  /// `whatItDoes` or `change` slot, since a person must see what they
  /// approve, a card some body of which could leave out either button's
  /// secret, or every body of which holds one twice, or that could spell a
  /// secret's mark in anything but a [CardSecretNode], a secret in anything
  /// but a card, a card whose [maxRequestsPerPost] isn't 1, since a tick
  /// names one message, a [TextInParts] whose items don't each hold exactly
  /// one [TextPartNode], or could hold a choice of items, another text or a
  /// secret, a [TextPartNode] anywhere else, or nothing pinned, since a shape that pins nothing
  /// would send every conversation's posts to one place.
  static PostShape? of({
    required PlatformName platform,
    required DriverName driver,
    required PostDelivery delivery,
    required Map<EscapeTableName, EscapeTable> escapeTables,
    required Map<TemplateName, BodyNode> templates,
    required TemplateName body,
    required int maxRequestsPerPost,
    FooterJoin? footerJoin,
  }) {
    if (maxRequestsPerPost < 1 || !templates.containsKey(body)) return null;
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
      StreamPositionNode() ||
      CardSecretNode() => true,
      ObjectNode(:final fields) =>
        fields.keys.every(isInterchangeText) && fields.values.every(resolves),
      ListNode(:final items) => items.every(templates.containsKey),
      ListInOrderNode(:final places) => places.every(
        (place) => templates.containsKey(place.template),
      ),
      TextNode(:final escape) ||
      TextPartNode(:final escape) => escapeTables.containsKey(escape),
      TemplateNode(:final name) => templates.containsKey(name),
    };
    if (!templates.values.every(resolves)) return null;
    if (!_partsFitTheirPlaces(body, templates)) return null;
    final sources = {
      for (final node in templates.values) ..._textSourcesIn(node),
    };
    if (sources.contains(TextSource.post) && sources.length > 1) return null;
    if (sources.isNotEmpty && !sources.contains(TextSource.post)) {
      // A tick names one message, so a card is one message.
      if (maxRequestsPerPost != 1) return null;
      if (templates.values.any(_spellsCardSecretMark)) return null;
      final held = _leastInEveryBody(TemplateNode(body), templates);
      if (held[TextSource.whatItDoes] == 0 || held[TextSource.change] == 0) {
        return null;
      }
      // A body without a button's secret has a button nobody can press, and
      // GrantToPost.of sends each exactly once, so a shape that must hold
      // one twice could never be used.
      if (CardButton.values.any((button) => held[button] != 1)) return null;
    } else if (templates.values.any(_usesCardSecret)) {
      return null;
    }
    for (final start in templates.keys) {
      final seen = {start};
      var node = templates[start];
      while (node is TemplateNode) {
        if (!seen.add(node.name)) return null;
        node = templates[node.name];
      }
    }
    final shape = PostShape._(
      platform,
      driver,
      delivery,
      escapeTables,
      templates,
      body,
      maxRequestsPerPost,
      footerJoin,
    );
    return shape.pinNames.isEmpty ? null : shape;
  }

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write, or for a shape
  /// [of] refuses.
  factory PostShape.fromJson(JsonValue json) => json.asObject().strictly((r) {
    return PostShape.of(
          platform: parsedOrRefused(
            r.value('platform'),
            PlatformName.parse,
            WantedValue.platformName,
          ),
          driver: parsedOrRefused(
            r.value('driver'),
            DriverName.parse,
            WantedValue.driverName,
          ),
          delivery: r.has('webRequests')
              ? _decodeWebRequests(r.value('webRequests'))
              : _decodeToConversation(r.value('toConversation')),
          escapeTables: {
            for (final (:where, :key, :value)
                in r.object('escapeTables').decodedFields(_decodeEscapeTable))
              EscapeTableName.parse(key) ??
                      refused(where, WantedValue.escapeTableName):
                  value,
          },
          templates: {
            for (final (:where, :key, :value)
                in r.object('templates').decodedFields(_decodeNode))
              TemplateName.parse(key) ??
                      refused(where, WantedValue.templateName):
                  value,
          },
          body: parsedOrRefused(
            r.value('body'),
            TemplateName.parse,
            WantedValue.templateName,
          ),
          maxRequestsPerPost: r.integer('maxRequestsPerPost'),
          footerJoin: r.has('footerJoin')
              ? parsedOrRefused(
                  r.value('footerJoin'),
                  FooterJoin.parse,
                  WantedValue.footerJoin,
                )
              : null,
        ) ??
        refused(json.path, WantedValue.postShape);
  });

  /// The platform whose conversations this shape posts to. A platform may
  /// have several shapes, such as Slack's with link previews and without,
  /// and each agency's rules name the one it signed; a post is granted
  /// under a shape only to an endpoint of the same platform.
  final PlatformName platform;

  /// The driver that carries this shape's posts, as signed-off data: the
  /// flight director addresses each grant under this shape to it.
  final DriverName driver;

  final PostDelivery delivery;
  final Map<EscapeTableName, EscapeTable> escapeTables;
  final Map<TemplateName, BodyNode> templates;

  /// The template every request's body must fit.
  final TemplateName body;

  final int maxRequestsPerPost;

  /// When set, a post's text, these bytes and its footer are one source a
  /// text slot is cut from, so a platform with one text slot per message
  /// can send a footed post as one message. When null, a slot is cut from
  /// the text or from the footer, never both.
  final FooterJoin? footerJoin;

  /// This shape's name.
  late final PostShapeId id = PostShapeId._(
    sha256(utf8.encode(jsonEncode(toJson()))),
  );

  /// Every text slot a body of this shape can hold, each once, with its
  /// escape table, its `maxLength` in UTF-16 code units, whether it must
  /// be non-empty, the approved text it is cut from, and, for a text shown
  /// in parts, the most parts it may take, in the order a
  /// walk from [body] first reaches them, through objects, lists and
  /// templates. A drawing program cuts its text to fit these, knowing
  /// nothing of the node kinds.
  late final List<TextSlot> textSlots = List.unmodifiable(_textSlotsFrom(this));

  /// The slot each item of [place], one of this shape's, holds a part in.
  TextPartNode partSlot(TextInParts place) => _partSlotsFrom(
    place.template,
    templates,
  ).single; // of lets no other number through

  /// Whether some body of this shape has only text slots that [text] says yes
  /// to and texts in parts that [parts] says yes to: every slot of an object
  /// or a list in order, and of any other list one template's, or none when
  /// it may be empty.
  bool someBodyFits({
    required bool Function(TextNode slot) text,
    required bool Function(TextInParts place) parts,
  }) {
    // Templates known to have such a body. One that only loops never joins.
    final fitting = <TemplateName>{};
    bool fits(BodyNode node) => switch (node) {
      TextNode() => text(node),
      ObjectNode(:final fields) => fields.values.every(fits),
      ListNode(:final items, :final min) =>
        min == 0 || items.any(fitting.contains),
      ListInOrderNode(:final places) => places.every(
        (place) => switch (place) {
          OneItem(:final template) => fitting.contains(template),
          TextInParts() => parts(place),
        },
      ),
      TemplateNode(:final name) => fitting.contains(name),
      LiteralNode() ||
      PinnedNode() ||
      TextPartNode() ||
      TrajectoryNode() ||
      StreamPositionNode() ||
      CardSecretNode() => true,
    };
    // Used ones first, so without a loop one pass finds them all.
    final waiting = _usedFirst({
      for (final MapEntry(:key, :value) in templates.entries)
        key: _templatesUsedBy(value).toSet(),
    });
    int before;
    do {
      before = waiting.length;
      waiting.removeWhere((name) {
        final joins = fits(templates[name]!); // one of this shape's
        if (joins) fitting.add(name);
        return joins;
      });
    } while (waiting.length < before);
    return fitting.contains(body);
  }

  /// Every name a conversation must pin for a post of this shape.
  late final Set<PinName> pinNames = Set.unmodifiable({
    ...switch (delivery) {
      PostAsWebRequests(:final address) => [
        if (address.base case PinnedBase(:final name)) name,
        for (final segment in address.segments)
          if (segment case PinnedSegment(:final name)) name,
      ],
      BodiesToPinnedConversation(:final conversation) => [conversation],
    },
    for (final node in templates.values) ..._pinsIn(node),
  });

  /// Whether [pins] are exactly what a conversation needs for this shape:
  /// one value for each of [pinNames] and no other, each one JSON can
  /// carry; for web requests, a pinned base an https address prefix within
  /// the shape's, and an address they fill in; for a pinned conversation, a
  /// conversation that isn't empty.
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

  /// This shape as JSON:
  ///
  ///     {"platform": <platform name>,
  ///      "driver": <driver name>,
  ///      "webRequests": {"address": {"base": <base>,
  ///                                  "segments": [<segment>, ...]},
  ///                      "response": <creation reading rule>},
  ///        or "toConversation": {"pinned": <name>},
  ///      "escapeTables": {<name>: {<character>: <string>, ...}, ...},
  ///      "templates": {<name>: <node>, ...},
  ///      "body": <template name>,
  ///      "maxRequestsPerPost": <int>,
  ///      "footerJoin": <text>?}
  ///
  /// `<base>` is `{"literal": <address prefix>}` or
  /// `{"pinned": <name>, "within": [<address prefix>, ...]}`, an address
  /// prefix written as text such as `"https://slack.com/api/"`. A
  /// `<segment>` is `{"literal": <text>}` or `{"pinned": <name>}`. A
  /// `<node>` is an object with one field:
  ///
  ///     {"literal": <any JSON>}
  ///     {"object": {<key>: <node>, ...}}
  ///     {"list": {"of": [<template name>, ...], "min": <int>, "max": <int>}}
  ///     {"listInOrder": [<place>, ...]}, a `<place>` being
  ///       <template name>, or
  ///       {"partsOf": <text source>, "of": <template name>, "max": <int>}
  ///     {"textPart": {"escape": <table name>, "maxLength": <int>}}
  ///     {"pinned": <name>}
  ///     {"text": {"escape": <table name>, "maxLength": <int>,
  ///               "nonEmpty": <bool>, "source": <text source>}}
  ///     {"trajectory": {}}
  ///     {"streamPosition": {}}
  ///     {"cardSecret": "approve"} or {"cardSecret": "refuse"}
  ///     {"template": <template name>}
  JsonObject toJson() => JsonObject.of({
    'platform': platform.value,
    'driver': driver.name,
    ...switch (delivery) {
      PostAsWebRequests(:final address, :final response) => {
        'webRequests': {
          'address': {
            'base': switch (address.base) {
              LiteralBase(:final prefix) => {
                'literal': addressPrefixText(prefix),
              },
              PinnedBase(:final name, :final within) => {
                'pinned': name.value,
                'within': [for (final p in within) addressPrefixText(p)],
              },
            },
            'segments': [
              for (final segment in address.segments)
                switch (segment) {
                  LiteralSegment(:final text) => {'literal': text},
                  PinnedSegment(:final name) => {'pinned': name.value},
                },
            ],
          },
          'response': response.toJson(),
        },
      },
      BodiesToPinnedConversation(:final conversation) => {
        'toConversation': {'pinned': conversation.value},
      },
    },
    'escapeTables': {
      for (final MapEntry(:key, :value) in escapeTables.entries)
        key.value: {for (final (from, to) in value.replacements) from: to},
    },
    'templates': {
      for (final MapEntry(:key, :value) in templates.entries)
        key.value: _encodeNode(value),
    },
    'body': body.value,
    'maxRequestsPerPost': maxRequestsPerPost,
    'footerJoin': ?footerJoin?.text,
  });

  @override
  bool operator ==(Object other) => other is PostShape && other.id == id;

  @override
  int get hashCode => id.hashCode;

  @override
  String toString() => 'PostShape(${id.hex})';
}

/// A text slot as [PostShape.textSlots] lists it. `maxParts` is null for a
/// slot that stands alone; otherwise the text is cut by `textInParts` into
/// at most that many, each in a slot like this one.
typedef TextSlot = ({
  EscapeTable escape,
  int maxLength,
  bool nonEmpty,
  TextSource source,
  int? maxParts,
});

/// [shape]'s text slots, each node once, walking from its body template.
List<TextSlot> _textSlotsFrom(PostShape shape) {
  final slots = <TextSlot>[];
  final seenSlots = Set<TextNode>.identity();
  final seenParts = Set<TextInParts>.identity();
  final seenTemplates = <TemplateName>{};
  void walk(BodyNode node) {
    switch (node) {
      case TextNode(
        :final escape,
        :final maxLength,
        :final nonEmpty,
        :final source,
      ):
        if (seenSlots.add(node)) {
          slots.add((
            escape: shape.escapeTables[escape]!, // PostShape.of resolves it
            maxLength: maxLength,
            nonEmpty: nonEmpty,
            source: source,
            maxParts: null,
          ));
        }
      case ObjectNode(:final fields):
        fields.values.forEach(walk);
      case ListNode(:final items):
        for (final name in items) {
          walk(TemplateNode(name));
        }
      case ListInOrderNode(:final places):
        for (final place in places) {
          switch (place) {
            case OneItem(:final template):
              walk(TemplateNode(template));
            case TextInParts(:final source, :final max):
              if (!seenParts.add(place)) break;
              final slot = shape.partSlot(place);
              slots.add((
                escape: shape.escapeTables[slot.escape]!, // resolved by of
                maxLength: slot.maxLength,
                nonEmpty: true,
                source: source,
                maxParts: max,
              ));
          }
        }
      case TemplateNode(:final name):
        if (seenTemplates.add(name)) walk(shape.templates[name]!);
      case LiteralNode() ||
          PinnedNode() ||
          TrajectoryNode() ||
          StreamPositionNode() ||
          CardSecretNode() ||
          TextPartNode():
        break;
    }
  }

  walk(TemplateNode(shape.body));
  return slots;
}

/// Every pinned name [node] uses, not following templates.
Iterable<PinName> _pinsIn(BodyNode node) sync* {
  switch (node) {
    case PinnedNode(:final name):
      yield name;
    case ObjectNode(:final fields):
      for (final field in fields.values) {
        yield* _pinsIn(field);
      }
    case LiteralNode() ||
        ListNode() ||
        ListInOrderNode() ||
        TextNode() ||
        TextPartNode() ||
        TrajectoryNode() ||
        StreamPositionNode() ||
        CardSecretNode() ||
        TemplateNode():
      break;
  }
}

/// A thing [_leastInEveryBody] counts beside texts and secrets.
enum _Counted { textPart }

int _fewer(int a, int b) => a < b ? a : b;

/// How many times, at the least, a finite value fitting [node] holds each
/// thing: a non-empty text slot of each [TextSource], a whole text in parts
/// being one, the secret of each [CardButton], and a [TextPartNode]. Counted up to two, which stands for two or more: through
/// objects, lists in order and templates, and through any other list as its
/// least number of items, each of the template that holds fewest. It says a
/// text is in the body, not that a client displays it: a signer checks that
/// no required text sits in a field people don't see.
///
/// Templates may refer to each other round a loop, so their counts are
/// worked out together: every one starts at two of everything, and each
/// shrinks to what its node holds given the others, until none changes. A
/// finite value bottoms out in a template with no loop, so it holds at least
/// what this keeps; and the answer is the same whatever the order of
/// templates or fields. Templates are worked out after the ones they use,
/// so with no loop each is worked out once; one is worked out again only
/// when one it uses shrinks, which each count does at most twice.
Map<Enum, int> _leastInEveryBody(
  BodyNode node,
  Map<TemplateName, BodyNode> templates,
) {
  const things = <Enum>[
    ...TextSource.values,
    ...CardButton.values,
    _Counted.textPart,
  ];
  Map<Enum, int> counts(int Function(Enum thing) count) => {
    for (final thing in things) thing: _fewer(2, count(thing)),
  };
  final least = {for (final name in templates.keys) name: counts((_) => 2)};
  Map<Enum, int> holds(BodyNode node) {
    switch (node) {
      case TextNode(:final nonEmpty, :final source):
        return counts((thing) => nonEmpty && thing == source ? 1 : 0);
      case CardSecretNode(:final button):
        return counts((thing) => thing == button ? 1 : 0);
      case ObjectNode(:final fields):
        final held = [for (final field in fields.values) holds(field)];
        return counts((thing) => held.fold(0, (sum, h) => sum + h[thing]!));
      case TextPartNode():
        return counts((thing) => thing == _Counted.textPart ? 1 : 0);
      case ListInOrderNode(:final places):
        return counts(
          (thing) => places.fold(
            0,
            (sum, place) =>
                sum +
                switch (place) {
                  OneItem(:final template) => least[template]![thing]!,
                  // Its items hold nothing else counted here:
                  // _partsFitTheirPlaces.
                  TextInParts(:final source) => thing == source ? 1 : 0,
                },
          ),
        );
      case ListNode(:final items, min: final fewest):
        return counts(
          (thing) =>
              _fewer(2, fewest) *
              [for (final name in items) least[name]![thing]!].reduce(_fewer),
        );
      case TemplateNode(:final name):
        return least[name]!; // of resolves every name
      case LiteralNode() ||
          PinnedNode() ||
          TrajectoryNode() ||
          StreamPositionNode():
        return counts((_) => 0);
    }
  }

  final uses = {
    for (final MapEntry(:key, :value) in templates.entries)
      key: _templatesUsedBy(value).where(templates.containsKey).toSet(),
  };
  final usedBy = {for (final name in templates.keys) name: <TemplateName>{}};
  for (final MapEntry(key: user, value: used) in uses.entries) {
    for (final name in used) {
      usedBy[name]!.add(user);
    }
  }
  final pending = _usedFirst(uses);
  final queued = pending.toSet();
  for (var next = 0; next < pending.length; next++) {
    final name = pending[next];
    queued.remove(name);
    final now = holds(templates[name]!);
    final before = least[name]!;
    if (things.every((thing) => now[thing] == before[thing])) continue;
    least[name] = now;
    for (final user in usedBy[name]!) {
      if (queued.add(user)) pending.add(user);
    }
  }
  return holds(node);
}

/// Whether each [TextInParts] in [templates] has items that hold exactly one
/// [TextPartNode] and nothing that could vary, show another text or carry a
/// secret, and no body starting at [body] holds a [TextPartNode] outside
/// one.
bool _partsFitTheirPlaces(
  TemplateName body,
  Map<TemplateName, BodyNode> templates,
) {
  final starts = {
    for (final node in templates.values)
      for (final place in _placesIn(node))
        if (place is TextInParts) place.template,
  };
  for (final start in starts) {
    final reached = _reachedFrom(start, templates, intoParts: true);
    if (reached.any((name) => !_sameInEveryPart(templates[name]!))) {
      return false;
    }
    // With no choice of items, the least is exactly how many there are.
    final held = _leastInEveryBody(TemplateNode(start), {
      for (final name in reached) name: templates[name]!,
    });
    if (held[_Counted.textPart] != 1) return false;
  }
  return _reachedFrom(
    body,
    templates,
    intoParts: false,
  ).every((name) => _partSlotsIn(templates[name]!).isEmpty);
}

/// Whether [node] is one an item of a [TextInParts] may hold, not following
/// templates.
bool _sameInEveryPart(BodyNode node) => switch (node) {
  ObjectNode(:final fields) => fields.values.every(_sameInEveryPart),
  ListInOrderNode(:final places) => places.every((place) => place is OneItem),
  LiteralNode() || PinnedNode() || TextPartNode() || TemplateNode() => true,
  ListNode() ||
  TextNode() ||
  TrajectoryNode() ||
  StreamPositionNode() ||
  CardSecretNode() => false,
};

/// Every template a value fitting [start] may use, itself included; those of
/// a [TextInParts] only when [intoParts].
Set<TemplateName> _reachedFrom(
  TemplateName start,
  Map<TemplateName, BodyNode> templates, {
  required bool intoParts,
}) {
  final reached = {start};
  final pending = [start];
  while (pending.isNotEmpty) {
    final node = templates[pending.removeLast()]!; // of resolves every name
    for (final name in _templatesUsedBy(node, intoParts: intoParts)) {
      if (reached.add(name)) pending.add(name);
    }
  }
  return reached;
}

/// The part slots a value fitting [start] may hold.
Iterable<TextPartNode> _partSlotsFrom(
  TemplateName start,
  Map<TemplateName, BodyNode> templates,
) => [
  for (final name in _reachedFrom(start, templates, intoParts: true))
    ..._partSlotsIn(templates[name]!), // reached only by resolved names
];

/// The part slots in [node], not following templates.
Iterable<TextPartNode> _partSlotsIn(BodyNode node) => switch (node) {
  TextPartNode() => [node],
  ObjectNode(:final fields) => fields.values.expand(_partSlotsIn),
  LiteralNode() ||
  ListNode() ||
  ListInOrderNode() ||
  PinnedNode() ||
  TextNode() ||
  TrajectoryNode() ||
  StreamPositionNode() ||
  CardSecretNode() ||
  TemplateNode() => const [],
};

/// The places of every list in order in [node], not following templates.
Iterable<PlaceInOrder> _placesIn(BodyNode node) => switch (node) {
  ListInOrderNode(:final places) => places,
  ObjectNode(:final fields) => fields.values.expand(_placesIn),
  LiteralNode() ||
  ListNode() ||
  PinnedNode() ||
  TextNode() ||
  TextPartNode() ||
  TrajectoryNode() ||
  StreamPositionNode() ||
  CardSecretNode() ||
  TemplateNode() => const [],
};

/// Whether [node] could put an object with a mark's key in a body without
/// being a [CardSecretNode], not following templates: the grant fills in a
/// secret wherever it finds a mark, so only that node may leave one.
bool _spellsCardSecretMark(BodyNode node) {
  bool inLiteral(JsonValue json) => switch (json) {
    final JsonObject object =>
      object.has('cardSecret') ||
          object.decodedFields(inLiteral).any((field) => field.value),
    final JsonList list => list.any(inLiteral),
    JsonString() || JsonNumber() || JsonBoolean() || JsonNull() => false,
  };
  return switch (node) {
    LiteralNode(:final value) => inLiteral(value),
    ObjectNode(:final fields) =>
      fields.containsKey('cardSecret') ||
          fields.values.any(_spellsCardSecretMark),
    CardSecretNode() ||
    ListNode() ||
    ListInOrderNode() ||
    PinnedNode() ||
    TextNode() ||
    TextPartNode() ||
    TrajectoryNode() ||
    StreamPositionNode() ||
    TemplateNode() => false,
  };
}

/// Whether [node] holds a card secret, not following templates.
bool _usesCardSecret(BodyNode node) => switch (node) {
  CardSecretNode() => true,
  ObjectNode(:final fields) => fields.values.any(_usesCardSecret),
  LiteralNode() ||
  ListNode() ||
  ListInOrderNode() ||
  PinnedNode() ||
  TextNode() ||
  TextPartNode() ||
  TrajectoryNode() ||
  StreamPositionNode() ||
  TemplateNode() => false,
};

/// The names of the templates [node] uses directly, through its objects;
/// those of a [TextInParts] only when [intoParts].
Iterable<TemplateName> _templatesUsedBy(
  BodyNode node, {
  bool intoParts = true,
}) sync* {
  switch (node) {
    case TemplateNode(:final name):
      yield name;
    case ListNode(:final items):
      yield* items;
    case ListInOrderNode(:final places):
      for (final place in places) {
        if (intoParts || place is OneItem) yield place.template;
      }
    case ObjectNode(:final fields):
      for (final field in fields.values) {
        yield* _templatesUsedBy(field, intoParts: intoParts);
      }
    case LiteralNode() ||
        PinnedNode() ||
        TextNode() ||
        TextPartNode() ||
        TrajectoryNode() ||
        StreamPositionNode() ||
        CardSecretNode():
      break;
  }
}

/// Every name in [uses], each after the names it uses unless they loop
/// back to it, without recursion, so a long chain can't run out of stack.
List<TemplateName> _usedFirst(Map<TemplateName, Set<TemplateName>> uses) {
  final order = <TemplateName>[];
  final seen = <TemplateName>{};
  for (final start in uses.keys) {
    if (!seen.add(start)) continue;
    final stack = [(start, uses[start]!.iterator)];
    while (stack.isNotEmpty) {
      final (name, next) = stack.last;
      if (next.moveNext()) {
        final used = next.current;
        if (seen.add(used)) stack.add((used, uses[used]!.iterator));
      } else {
        stack.removeLast();
        order.add(name);
      }
    }
  }
  return order;
}

/// Every text source [node] uses, not following templates.
Iterable<TextSource> _textSourcesIn(BodyNode node) sync* {
  switch (node) {
    case TextNode(:final source):
      yield source;
    case ObjectNode(:final fields):
      for (final field in fields.values) {
        yield* _textSourcesIn(field);
      }
    case ListInOrderNode(:final places):
      for (final place in places) {
        if (place case TextInParts(:final source)) yield source;
      }
    case LiteralNode() ||
        ListNode() ||
        PinnedNode() ||
        TextPartNode() ||
        TrajectoryNode() ||
        StreamPositionNode() ||
        CardSecretNode() ||
        TemplateNode():
      break;
  }
}

PostDelivery _decodeWebRequests(JsonValue json) =>
    json.asObject().strictly((r) {
      final (base, segments) = r
          .object('address')
          .strictly(
            (a) => (
              _decodeBase(a.value('base')),
              [for (final s in a.value('segments').asList()) _decodeSegment(s)],
            ),
          );
      return PostAsWebRequests.of(
            base: base,
            segments: segments,
            response: CreationReadingRule.fromJson(r.value('response')),
          ) ??
          refused(json.path, WantedValue.postShape);
    });

PostDelivery _decodeToConversation(JsonValue json) => json.asObject().strictly(
  (r) => BodiesToPinnedConversation(
    parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
  ),
);

/// [text] as an address prefix: an origin, then a path prefix that starts
/// and ends with `/`, such as `https://smba.trafficmanager.net/au/`. Null
/// for anything else.
AddressPrefix? addressPrefixFromText(String text) {
  final afterScheme = text.indexOf('://');
  if (afterScheme < 0) return null;
  final pathAt = text.indexOf('/', afterScheme + 3);
  if (pathAt < 0) return null;
  final origin = Origin.parse(text.substring(0, pathAt));
  final path = PathPrefix.parse(text.substring(pathAt));
  return origin == null || path == null ? null : AddressPrefix.of(origin, path);
}

/// [prefix] as [addressPrefixFromText] reads it.
String addressPrefixText(AddressPrefix prefix) =>
    '${prefix.origin.value.origin}${prefix.pathPrefix.value}';

AddressBase _decodeBase(JsonValue json) => json.asObject().strictly((r) {
  if (r.has('literal')) {
    final at = r.value('literal');
    final prefix = parsedOrRefused(
      at,
      addressPrefixFromText,
      WantedValue.addressPrefix,
    );
    return LiteralBase.of(prefix) ??
        refused(at.path, WantedValue.httpsAddressPrefix);
  }
  final within = r.value('within');
  return PinnedBase.of(
        parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
        [
          for (final p in within.asList())
            parsedOrRefused(
              p,
              addressPrefixFromText,
              WantedValue.addressPrefix,
            ),
        ],
      ) ??
      refused(within.path, WantedValue.httpsAddressPrefixes);
});

PathSegment _decodeSegment(JsonValue json) => json.asObject().strictly((r) {
  if (r.has('literal')) {
    final at = r.value('literal');
    return LiteralSegment.of(at.asString()) ??
        refused(at.path, WantedValue.pathSegment);
  }
  return PinnedSegment(
    parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
  );
});

EscapeTable _decodeEscapeTable(JsonValue json) {
  final table = json.asObject();
  return EscapeTable.of({
        for (final (:key, :value, where: _) in table.decodedFields(
          (v) => v.asString(),
        ))
          key: value,
      }) ??
      refused(json.path, WantedValue.escapeTable);
}

BodyNode _decodeNode(JsonValue json) {
  final node = json.asObject();
  if (node.length != 1) refused(json.path, WantedValue.bodyNode);
  return node.strictly((r) {
    if (r.has('literal')) return LiteralNode(r.value('literal'));
    if (r.has('object')) {
      return ObjectNode({
        for (final (:key, :value, where: _)
            in r.object('object').decodedFields(_decodeNode))
          key: value,
      });
    }
    if (r.has('list')) {
      final list = r.value('list');
      return list.asObject().strictly(
        (l) =>
            ListNode.of(
              [
                for (final name in l.value('of').asList())
                  parsedOrRefused(
                    name,
                    TemplateName.parse,
                    WantedValue.templateName,
                  ),
              ],
              min: l.integer('min'),
              max: l.integer('max'),
            ) ??
            refused(list.path, WantedValue.listNode),
      );
    }
    if (r.has('listInOrder')) {
      final items = r.value('listInOrder');
      return ListInOrderNode.of([
            for (final place in items.asList()) _decodePlace(place),
          ]) ??
          refused(items.path, WantedValue.listInOrderNode);
    }
    if (r.has('pinned')) {
      return PinnedNode(
        parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
      );
    }
    if (r.has('text')) {
      final text = r.value('text');
      return text.asObject().strictly(
        (t) =>
            TextNode.of(
              parsedOrRefused(
                t.value('escape'),
                EscapeTableName.parse,
                WantedValue.escapeTableName,
              ),
              maxLength: t.integer('maxLength'),
              nonEmpty: t.boolean('nonEmpty'),
              source: parsedOrRefused(
                t.value('source'),
                TextSource.parse,
                WantedValue.textSource,
              ),
            ) ??
            refused(text.path, WantedValue.textNode),
      );
    }
    if (r.has('textPart')) {
      final part = r.value('textPart');
      return part.asObject().strictly(
        (p) =>
            TextPartNode.of(
              parsedOrRefused(
                p.value('escape'),
                EscapeTableName.parse,
                WantedValue.escapeTableName,
              ),
              maxLength: p.integer('maxLength'),
            ) ??
            refused(part.path, WantedValue.textNode),
      );
    }
    if (r.has('trajectory')) {
      final trajectory = r.object('trajectory');
      if (trajectory.isNotEmpty) refused(trajectory.path, WantedValue.bodyNode);
      return const TrajectoryNode();
    }
    if (r.has('streamPosition')) {
      final position = r.object('streamPosition');
      if (position.isNotEmpty) refused(position.path, WantedValue.bodyNode);
      return const StreamPositionNode();
    }
    if (r.has('cardSecret')) {
      return CardSecretNode(
        parsedOrRefused(
          r.value('cardSecret'),
          CardButton.parse,
          WantedValue.cardButton,
        ),
      );
    }
    if (r.has('template')) {
      return TemplateNode(
        parsedOrRefused(
          r.value('template'),
          TemplateName.parse,
          WantedValue.templateName,
        ),
      );
    }
    refused(json.path, WantedValue.bodyNode);
  });
}

PlaceInOrder _decodePlace(JsonValue json) => switch (json) {
  final JsonObject place => place.strictly(
    (r) =>
        TextInParts.of(
          parsedOrRefused(
            r.value('partsOf'),
            TextSource.parse,
            WantedValue.textSource,
          ),
          parsedOrRefused(
            r.value('of'),
            TemplateName.parse,
            WantedValue.templateName,
          ),
          max: r.integer('max'),
        ) ??
        refused(json.path, WantedValue.textInParts),
  ),
  JsonString() ||
  JsonNumber() ||
  JsonBoolean() ||
  JsonNull() ||
  JsonList() => OneItem(
    parsedOrRefused(json, TemplateName.parse, WantedValue.templateName),
  ),
};

Object _encodePlace(PlaceInOrder place) => switch (place) {
  OneItem(:final template) => template.value,
  TextInParts(:final source, :final template, :final max) => {
    'partsOf': source.wire,
    'of': template.value,
    'max': max,
  },
};

Map<String, Object?> _encodeNode(BodyNode node) => switch (node) {
  LiteralNode(:final value) => {'literal': value.toJson()},
  ObjectNode(:final fields) => {
    'object': {
      for (final MapEntry(:key, :value) in fields.entries)
        key: _encodeNode(value),
    },
  },
  ListNode(:final items, :final min, :final max) => {
    'list': {
      'of': [for (final name in items) name.value],
      'min': min,
      'max': max,
    },
  },
  ListInOrderNode(:final places) => {
    'listInOrder': [for (final place in places) _encodePlace(place)],
  },
  TextPartNode(:final escape, :final maxLength) => {
    'textPart': {'escape': escape.value, 'maxLength': maxLength},
  },
  PinnedNode(:final name) => {'pinned': name.value},
  TextNode(:final escape, :final maxLength, :final nonEmpty, :final source) => {
    'text': {
      'escape': escape.value,
      'maxLength': maxLength,
      'nonEmpty': nonEmpty,
      'source': source.wire,
    },
  },
  TrajectoryNode() => {'trajectory': <String, Object?>{}},
  StreamPositionNode() => {'streamPosition': <String, Object?>{}},
  CardSecretNode(:final button) => {'cardSecret': button.wire},
  TemplateNode(:final name) => {'template': name.value},
};
