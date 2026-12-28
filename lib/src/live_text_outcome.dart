/// What became of a live permission: which texts people were shown that the
/// reply then took back, and how it ended.
library;

import 'dart:convert' show jsonEncode, utf8;

import 'package:checked_json/checked_json.dart'
    show
        JsonFieldException,
        JsonObject,
        JsonValue,
        replaceNonInterchangeCharacters;
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart' show Outcome;

import 'refused.dart';

/// The most bytes the JSON list of [ReplacedLiveTexts.texts] may take.
const replacedLiveTextsByteLimit = 128 * 1024;

/// The texts a driver showed under one live permission and then replaced by
/// one they aren't the start of, in the order they were shown. A text that
/// only grew is not here: the next text still shows all of it.
final class ReplacedLiveTexts {
  ReplacedLiveTexts._(Iterable<LiveText> texts)
    : texts = List.unmodifiable(texts);

  /// No text shown was replaced by one it isn't the start of.
  static final none = ReplacedLiveTexts._(const []);

  /// [texts], in the order they were shown, each noncharacter replaced by
  /// U+FFFD: JSON can't carry one, so a text holding one can only have been
  /// shown that way. Null when one is empty, since the empty text is the
  /// start of every text, or when their JSON list is longer than
  /// [replacedLiveTextsByteLimit] in UTF-8.
  /// JSON's escapes count, so one [LiveText] of control characters can be
  /// too long by itself.
  static ReplacedLiveTexts? of(Iterable<LiveText> texts) {
    final replaced = ReplacedLiveTexts._(texts.map(_asShown));
    final strings = replaced._strings;
    if (strings.any((s) => s.isEmpty)) return null;
    return utf8.encode(jsonEncode(strings)).length > replacedLiveTextsByteLimit
        ? null
        : replaced;
  }

  static LiveText _asShown(LiveText text) =>
      // A replacement is never longer in UTF-8 and never half a pair.
      LiveText.of(replaceNonInterchangeCharacters(text.text))!;

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming the
  /// path to the fault for anything it doesn't write, an empty list included.
  factory ReplacedLiveTexts.fromJson(JsonValue json) =>
      json.asObject().strictly((r) {
        if (!r.has('replaced')) return none;
        final list = r.value('replaced');
        final texts = [
          for (final text in list.asList())
            parsedOrRefused(text, LiveText.of, WantedValue.liveText),
        ];
        return (texts.isEmpty ? null : of(texts)) ??
            refused(list.path, WantedValue.replacedLiveTexts);
      });

  final List<LiveText> texts;

  List<String> get _strings => [for (final text in texts) text.text];

  /// These texts as JSON: `{"replaced": [<text>, ...]}`, or `{}` when there
  /// are none.
  JsonObject toJson() =>
      JsonObject.of({if (texts.isNotEmpty) 'replaced': _strings});

  /// How many texts, never a text.
  @override
  String toString() => 'ReplacedLiveTexts(${texts.length} texts)';
}

/// The body of the outcome-of-proposed-action entry a driver writes for the
/// live permission it took. The logbook settles the take by where the entry
/// sits and never reads this body. No agent loop proposed the action, so
/// `readOutcomeOfProposedAction` reads this body as null.
final class LiveTextOutcome {
  const LiveTextOutcome({
    required this.liveTextPermission,
    required this.result,
  });

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault for anything it doesn't write.
  factory LiveTextOutcome.fromJson(JsonValue json) => json.asObject().strictly(
    (r) => LiveTextOutcome(
      liveTextPermission: parsedOrRefused(
        r.value('liveTextPermission'),
        EntryId.parse,
        WantedValue.entryId,
      ),
      result: Outcome.fromJson(r.value('result'), ReplacedLiveTexts.fromJson),
    ),
  );

  /// The logbook entry that allowed the driver to show the live text, as the
  /// driver says it. The logbook doesn't check it: the permission an outcome
  /// settles is the one whose take it follows.
  final EntryId liveTextPermission;

  /// How showing it ended. `StoppedPartway.done` is null when the driver
  /// doesn't know what it replaced, as after a restart. A driver that can't
  /// fit every replaced text in a [ReplacedLiveTexts] answers
  /// `StoppedPartway` and says so in its `why`, so a record with texts
  /// missing never reads as a whole one.
  final Outcome<ReplacedLiveTexts> result;

  /// This outcome as JSON:
  ///
  ///     {"liveTextPermission": <entry id>, "result": <outcome>}
  ///
  /// A [JsonFieldException] when the result's `why` holds what JSON can't
  /// carry.
  JsonObject toJson() => JsonObject.of({
    'liveTextPermission': liveTextPermission.hex,
    'result': result.toJson((replaced) => replaced.toJson()),
  });

  @override
  String toString() => 'LiveTextOutcome(${liveTextPermission.hex})';
}
