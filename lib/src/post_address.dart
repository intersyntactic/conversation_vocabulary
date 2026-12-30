/// Where a shape's posts go and which driver action takes them there: web
/// requests to an address, or bodies to a pinned conversation, and their
/// JSON.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, HttpsOrigin, Origin, PathPrefix, WebPath;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show ChangingMethod, CreationReadingRule;

import 'posted_message.dart' show someSegmentDecodesToStructure;
import 'refused.dart';
import 'server_assigned_message_id.dart';
import 'shape_names.dart';

/// How a shape's bodies leave, by the shape's driver: as web requests to an
/// address ([PostAsWebRequests]), or as bodies to the conversation a pin
/// names ([BodiesToPinnedConversation]).
sealed class PostDelivery {
  const PostDelivery();
}

/// How a request that changes a message already posted does it. Never a
/// DELETE: an answered card is changed, not taken away.
enum MethodOfRequest {
  post('post', ChangingMethod.post),
  put('put', ChangingMethod.put),
  patch('patch', ChangingMethod.patch);

  const MethodOfRequest(this.wire, this.method);

  /// The method as a shape's JSON writes it.
  final String wire;

  final ChangingMethod method;

  /// The method whose [wire] is [s]; null unless one is.
  static MethodOfRequest? parse(String s) {
    for (final method in values) {
      if (method.wire == s) return method;
    }
    return null;
  }
}

/// Each body sent as one HTTPS request to [address], following no redirect,
/// and each response read by [response]. The request is a POST, except that a
/// shape for changing a message may name another [method].
final class PostAsWebRequests extends PostDelivery {
  PostAsWebRequests._(this.address, this.response, this.method);

  /// Requests to [base] then [segments], read by [response]; null when a
  /// literal segment holds text JSON can't carry.
  static PostAsWebRequests? of({
    required AddressBase base,
    required List<PathSegment> segments,
    required CreationReadingRule response,
    MethodOfRequest method = MethodOfRequest.post,
  }) =>
      segments.every(
        (segment) => switch (segment) {
          LiteralSegment(:final text) => isInterchangeText(text),
          PinnedSegment() || ChangedMessageSegment() => true,
        },
      )
      ? PostAsWebRequests._(PostAddress._(base, segments), response, method)
      : null;

  final PostAddress address;
  final CreationReadingRule response;
  final MethodOfRequest method;

  /// Whether this can only change a message: by its method, or by an address
  /// that names one. Only a shape for an answered card may.
  bool get changesAMessage =>
      method != MethodOfRequest.post ||
      address.segments.any((segment) => segment is ChangedMessageSegment);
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
  /// when a pin is missing, a pinned segment doesn't admit its value, or the
  /// result isn't a path the address vocabulary takes, such as one holding a
  /// `..` segment.
  ///
  /// [changed] is the message a [ChangedMessageSegment] names; null too when
  /// there is such a segment and no [changed], or one whose id isn't 1 to 256
  /// of `A`-`Z`, `a`-`z`, `0`-`9`, `_` or `-`, or when any part of an address
  /// that names a message decodes to a `/`, `\`, `?`, `#` or dot segment: a
  /// server that decodes before routing could change something else.
  ({Origin origin, WebPath path})? filledIn(
    String? Function(PinName) pins, {
    ServerAssignedMessageId? changed,
  }) {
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
        PinnedSegment(:final name, :final admits) => switch (pins(name)) {
          final pinned? when admits(pinned) => pinned,
          _ => null,
        },
        ChangedMessageSegment() => switch (changed?.value) {
          final id? when _oneSegment.hasMatch(id) => id,
          _ => null,
        },
      };
      if (text == null || text.isEmpty) return null;
      encoded.add(Uri.encodeComponent(text));
    }
    final path = WebPath.parse(
      '${prefix.pathPrefix.value}${encoded.join('/')}',
    );
    if (path == null) return null;
    final namesAMessage = segments.any((s) => s is ChangedMessageSegment);
    return namesAMessage && someSegmentDecodesToStructure(path.value)
        ? null
        : (origin: prefix.origin, path: path);
  }
}

final _oneSegment = RegExp(r'^[A-Za-z0-9_-]{1,256}$');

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
/// conversation id: any value, or one of a signed-off set ([limitedTo]).
final class PinnedSegment extends PathSegment {
  /// The value pinned at [name], whatever it is.
  const PinnedSegment(this.name) : oneOf = null;

  PinnedSegment._limited(this.name, Iterable<String> oneOf)
    : oneOf = List.unmodifiable(oneOf);

  /// The value pinned at [name], which must be one of [oneOf], such as the
  /// numbers an agency posts from when its token could post from others.
  /// Null when [oneOf] is empty, repeats a value, or holds an empty string
  /// or text JSON can't carry, neither of which a pin can fill a segment
  /// with.
  static PinnedSegment? limitedTo(PinName name, List<String> oneOf) =>
      oneOf.isEmpty ||
          oneOf.toSet().length != oneOf.length ||
          oneOf.any((value) => value.isEmpty || !isInterchangeText(value))
      ? null
      : PinnedSegment._limited(name, oneOf);

  final PinName name;

  /// The only values this segment takes; null when it takes any. Never
  /// empty.
  final List<String>? oneOf;

  /// Whether this segment takes [value], compared exactly.
  bool admits(String value) => oneOf?.contains(value) ?? true;
}

/// The id of the message being changed, as one segment, such as Teams'
/// `activities/<id>`. The grant fills it in from what was posted.
final class ChangedMessageSegment extends PathSegment {
  const ChangedMessageSegment();
}

/// Every name [delivery] needs a conversation to pin.
Iterable<PinName> pinsOfDelivery(PostDelivery delivery) => switch (delivery) {
  PostAsWebRequests(:final address) => [
    if (address.base case PinnedBase(:final name)) name,
    for (final segment in address.segments)
      if (segment case PinnedSegment(:final name)) name,
  ],
  BodiesToPinnedConversation(:final conversation) => [conversation],
};

/// [delivery] as the one field a shape's JSON holds it in.
Map<String, Object?> encodeDelivery(PostDelivery delivery) =>
    switch (delivery) {
      PostAsWebRequests(:final address, :final response, :final method) => {
        'webRequests': {
          if (method != MethodOfRequest.post) 'method': method.wire,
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
                  PinnedSegment(:final name, :final oneOf) => {
                    'pinned': name.value,
                    'oneOf': ?oneOf,
                  },
                  ChangedMessageSegment() => {
                    'changedMessage': <String, Object?>{},
                  },
                },
            ],
          },
          'response': response.toJson(),
        },
      },
      BodiesToPinnedConversation(:final conversation) => {
        'toConversation': {'pinned': conversation.value},
      },
    };

/// [json] read back as [encodeDelivery] wrote a [PostAsWebRequests].
PostAsWebRequests decodeWebRequests(JsonValue json) =>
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
            // Written only when it isn't a POST, so each has one form.
            method: r.has('method')
                ? parsedOrRefused(
                    r.value('method'),
                    _methodWritten,
                    WantedValue.methodOfRequest,
                  )
                : MethodOfRequest.post,
          ) ??
          refused(json.path, WantedValue.webRequests);
    });

MethodOfRequest? _methodWritten(String s) => switch (MethodOfRequest.parse(s)) {
  MethodOfRequest.post || null => null,
  final method && (MethodOfRequest.put || MethodOfRequest.patch) => method,
};

/// [json] read back as [encodeDelivery] wrote a [BodiesToPinnedConversation].
BodiesToPinnedConversation decodeToConversation(JsonValue json) =>
    json.asObject().strictly(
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
  if (r.has('changedMessage')) {
    final changed = r.object('changedMessage');
    if (changed.isNotEmpty) refused(changed.path, WantedValue.pathSegment);
    return const ChangedMessageSegment();
  }
  if (r.has('literal')) {
    final at = r.value('literal');
    return LiteralSegment.of(at.asString()) ??
        refused(at.path, WantedValue.pathSegment);
  }
  final name = parsedOrRefused(
    r.value('pinned'),
    PinName.parse,
    WantedValue.pinName,
  );
  if (!r.has('oneOf')) return PinnedSegment(name);
  final oneOf = r.value('oneOf');
  return PinnedSegment.limitedTo(name, [
        for (final value in oneOf.asList()) value.asString(),
      ]) ??
      refused(oneOf.path, WantedValue.pinnedSegmentValues);
});
