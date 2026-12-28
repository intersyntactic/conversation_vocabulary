// A driver's outcome for a live permission keeps the texts it showed and
// then took back, within a limit no larger record can be built past.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:is_outcome_vocabulary/is_outcome_vocabulary.dart';
import 'package:test/test.dart';

final _permission = EntryId.parse('e' * 64)!;

LiveText _live(String s) => LiveText.of(s)!;

ReplacedLiveTexts _replaced(List<String> texts) =>
    ReplacedLiveTexts.of(texts.map(_live))!;

Map<String, Object?> _written(Outcome<ReplacedLiveTexts> result) =>
    LiveTextOutcome(liveTextPermission: _permission, result: result).toJson();

LiveTextOutcome _read(Object? json) =>
    LiveTextOutcome.fromJson(JsonValue.parse(json));

Map<String, Object?> _ran(Object? output) => {
  'liveTextPermission': _permission.hex,
  'result': {'kind': 'ran', 'output': output},
};

Matcher _refusedAt(String path) => throwsA(
  isA<JsonFieldException>().having((e) => e.path.toString(), 'path', path),
);

void main() {
  test('writes the permission and the outcome, with replaced texts in the '
      'order given, repeats kept', () {
    expect(_written(Ran(_replaced(['b', ' ', 'b']))), {
      'liveTextPermission': _permission.hex,
      'result': {
        'kind': 'ran',
        'output': {
          'replaced': ['b', ' ', 'b'],
        },
      },
    });
  });

  test('leaves replaced out when nothing was replaced', () {
    expect(_written(Ran(ReplacedLiveTexts.none)), _ran(<String, Object?>{}));
    expect(
      _written(Ran(ReplacedLiveTexts.of(const [])!)),
      _ran(<String, Object?>{}),
    );
  });

  test('every kind of result reads back as it was written', () {
    final results = <Outcome<ReplacedLiveTexts>>[
      Ran(ReplacedLiveTexts.none),
      Ran(_replaced(['Hel', 'Good'])),
      const NothingRan('no conversation'),
      const StoppedPartway(why: 'restarted', done: null),
      StoppedPartway(why: 'refused', done: ReplacedLiveTexts.none),
      StoppedPartway(why: 'refused', done: _replaced(['Hel'])),
    ];
    for (final result in results) {
      final written = _written(result);
      final back = _read(jsonDecode(jsonEncode(written)));
      expect(back.liveTextPermission, _permission);
      expect(back.result.runtimeType, result.runtimeType);
      expect(back.toJson(), written);
    }
  });

  test('a done that is not known is told apart from nothing replaced', () {
    Map<String, Object?> result(ReplacedLiveTexts? done) => JsonObject.of(
      StoppedPartway(why: 'x', done: done).toJson((r) => r.toJson()),
    );
    expect(result(null).containsKey('done'), isFalse);
    expect(result(ReplacedLiveTexts.none)['done'], isEmpty);
  });

  group('replaced texts', () {
    test('are never empty, since every text starts with the empty one', () {
      expect(ReplacedLiveTexts.of([_live('a'), _live('')]), isNull);
    });

    test('hold each noncharacter as it was shown, replaced', () {
      final replaced = _replaced(['a\uFFFEb', 'a\u{1FFFF}b', '\uFDD0']);
      expect(replaced.toJson(), {
        'replaced': ['a\uFFFDb', 'a\uFFFDb', '\uFFFD'],
      });
    });

    test('can be the longest live text, all of it noncharacters', () {
      final longest = '\uFFFE' * (LiveText.maxBytes ~/ 3);
      expect(ReplacedLiveTexts.of([_live(longest)]), isNotNull);
    });

    test('take at most 128 KiB as a JSON list, and not a byte more', () {
      // `["` + `","` + `"]` is 7 bytes around two texts.
      final half = replacedLiveTextsByteLimit ~/ 2;
      final first = _live('x' * half);
      expect(ReplacedLiveTexts.of([first, _live('x' * (half - 7))]), isNotNull);
      expect(ReplacedLiveTexts.of([first, _live('x' * (half - 6))]), isNull);
    });

    test('are measured in UTF-8 with JSON\'s escapes', () {
      // `é` is two bytes and U+0001 is six, as `\u0001`.
      expect(
        ReplacedLiveTexts.of([
          for (var i = 0; i < 3; i++) _live('é' * 32 * 1024),
        ]),
        isNull,
      );
      expect(ReplacedLiveTexts.of([_live('\x01' * 30000)]), isNull);
      expect(ReplacedLiveTexts.of([_live('\x01' * 20000)]), isNotNull);
    });

    test('can\'t be changed once made', () {
      final given = [_live('a')];
      final replaced = ReplacedLiveTexts.of(given)!;
      given.add(_live(''));
      expect(replaced.texts, hasLength(1));
      expect(() => replaced.texts.add(_live('')), throwsUnsupportedError);
    });

    test('print how many there are, never one', () {
      expect(
        _replaced(['hi\x1b[31m']).toString(),
        'ReplacedLiveTexts(1 texts)',
      );
    });
  });

  group('refuses to read', () {
    test('an empty list, which is written as no field', () {
      expect(
        () => _read(_ran({'replaced': <Object?>[]})),
        _refusedAt('result.output.replaced'),
      );
    });

    test('an empty text', () {
      expect(
        () => _read(
          _ran({
            'replaced': ['a', ''],
          }),
        ),
        _refusedAt('result.output.replaced'),
      );
    });

    test('a text too long to be live text', () {
      expect(
        () => _read(
          _ran({
            'replaced': ['a', 'x' * 65537],
          }),
        ),
        _refusedAt('result.output.replaced[1]'),
      );
    });

    test('texts past the limit', () {
      expect(
        () => _read(
          _ran({
            'replaced': [for (var i = 0; i < 3; i++) 'x' * 65000],
          }),
        ),
        _refusedAt('result.output.replaced'),
      );
    });

    test('a field it never writes, and an id that is not one', () {
      expect(
        () => _read({..._ran(<String, Object?>{}), 'proposed': 'x'}),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => _read(_ran({'shown': <Object?>[]})),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => _read({..._ran(<String, Object?>{}), 'liveTextPermission': 'no'}),
        _refusedAt('liveTextPermission'),
      );
    });
  });

  test('is never read as the outcome of an action an agent loop proposed, '
      'nor that outcome as this one', () {
    for (final result in <Outcome<ReplacedLiveTexts>>[
      Ran(ReplacedLiveTexts.none),
      Ran(_replaced(['Hel'])),
      const NothingRan('x'),
      const StoppedPartway(why: 'x', done: null),
    ]) {
      expect(readOutcomeOfProposedAction(jsonEncode(_written(result))), isNull);
    }
    final proposed = outcomeOfProposedActionToJson(
      _permission,
      Ran(ReplacedLiveTexts.none).toJson((r) => r.toJson()),
    );
    expect(readOutcomeOfProposedAction(jsonEncode(proposed)), isNotNull);
    expect(() => _read(proposed), throwsA(isA<JsonFieldException>()));
  });
}
