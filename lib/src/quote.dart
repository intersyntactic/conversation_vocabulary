/// A message a person's message quotes, and who wrote it.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show ActorId;

import 'received_text.dart';
import 'refused.dart';
import 'source_message_id.dart';

/// Who wrote the message a [Quote] quotes.
///
/// Not always resolvable: a quote can name someone who never wrote to the
/// trajectory the quoting module hears through, such as someone in a group
/// chat who never addressed the agent. A reader switches on both cases: a
/// display name is something a source showed alongside the quote, never an
/// identity, so nothing reads [UnknownAuthor] as one.
sealed class QuotedAuthor {
  const QuotedAuthor();

  /// [json] as a [QuotedAuthor], read strictly: an unknown shape, a field
  /// missing, extra or of the wrong type, or a malformed id, is a
  /// [JsonFieldException] naming the path to the fault.
  factory QuotedAuthor.fromJson(JsonObject json) => json.strictly((r) {
    final shape = r.value('shape');
    return switch (shape.asString()) {
      KnownAuthor.shapeName => KnownAuthor(
        parsedOrRefused(r.value('actor'), ActorId.parse, WantedValue.actorId),
      ),
      UnknownAuthor.shapeName => UnknownAuthor(
        r.has('displayName')
            ? parsedOrRefused(
                r.value('displayName'),
                ReceivedText.parse,
                WantedValue.receivedText,
              )
            : null,
      ),
      _ => refused(shape.path, WantedValue.shapeThisDecodes),
    };
  });

  /// This [QuotedAuthor] as JSON, for `jsonEncode` inside a [Quote].
  JsonObject toJson();
}

/// The quoted message's author, resolved to an actor id.
final class KnownAuthor extends QuotedAuthor {
  const KnownAuthor(this.actor);

  /// Who wrote the quoted message.
  final ActorId actor;

  /// The `shape` this decodes and encodes as.
  static const String shapeName = 'KnownAuthor';

  @override
  JsonObject toJson() =>
      JsonObject.of({'shape': shapeName, 'actor': actor.value});
}

/// The quoted message's author wasn't in the record, or a module's attempt
/// to resolve one failed or was refused.
final class UnknownAuthor extends QuotedAuthor {
  const UnknownAuthor(this.displayName);

  /// Whatever the source showed alongside the quote, if it showed anything.
  final ReceivedText? displayName;

  /// The `shape` this decodes and encodes as.
  static const String shapeName = 'UnknownAuthor';

  @override
  JsonObject toJson() =>
      JsonObject.of({'shape': shapeName, 'displayName': ?displayName?.text});
}

/// A message a `UserSaid` quotes, as its source carries it.
final class Quote {
  const Quote({required this.source, required this.author, this.preview});

  /// The quoted message's id, in its source's own terms. Always within the
  /// same conversation as the message that quotes it, since a quote never
  /// reaches across sources.
  final SourceMessageId source;

  /// Who wrote the quoted message.
  final QuotedAuthor author;

  /// A shortened copy of the quoted text, if the source showed one
  /// alongside the quote. Matters most when [source] never reached the
  /// trajectory: then this is the only trace of what was quoted.
  final ReceivedText? preview;

  /// [json] as a [Quote], read strictly: a field missing, extra or of the
  /// wrong type, or a malformed id, is a [JsonFieldException] naming the
  /// path to the fault.
  factory Quote.fromJson(JsonObject json) => json.strictly(
    (r) => Quote(
      source: parsedOrRefused(
        r.value('source'),
        SourceMessageId.parse,
        WantedValue.sourceMessageId,
      ),
      author: r.decoded('author', QuotedAuthor.fromJson),
      preview: r.has('preview')
          ? parsedOrRefused(
              r.value('preview'),
              ReceivedText.parse,
              WantedValue.receivedText,
            )
          : null,
    ),
  );

  /// This [Quote] as JSON, for `jsonEncode` inside a `UserSaid` or an
  /// `Edited`.
  JsonObject toJson() => JsonObject.of({
    'source': source.value,
    'author': author.toJson(),
    'preview': ?preview?.text,
  });
}
