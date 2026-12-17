// A person's call on a shown message, as a module reads a press and passes
// it on, and as whoever knows the node reads it back.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

ReceivedText _received(String text) =>
    ReceivedText.withBadCharactersReplaced(text);

InputFieldId _id(String id) => InputFieldId.parse(id)!;

VerdictOnShownMessage _read(String text) =>
    VerdictOnShownMessage.fromJson(JsonObject.decode(text));

void main() {
  test('a proposal holds its inputs as they were sent', () {
    final typed = {_id('level'): _received('1')};
    final proposed = ProposedCorrectionVerdict(typed);
    typed[_id('level')] = _received('2');
    expect(proposed.inputs, {_id('level'): _received('1')});
    expect(
      () => proposed.inputs[_id('level')] = _received('3'),
      throwsUnsupportedError,
    );
  });

  test('a typed input holding a lone surrogate is kept, with U+FFFD in '
      'its place', () {
    final proposed = ProposedCorrectionVerdict({
      _id('why'): _received('too high \u{d800}'),
    });
    final back = VerdictOnShownMessage.fromJson(
      JsonObject.parse(jsonDecode(jsonEncode(proposed.toJson())))!,
    );
    expect(
      back,
      isA<ProposedCorrectionVerdict>().having(
        (p) => p.inputs[_id('why')]?.text,
        'why',
        'too high \u{fffd}',
      ),
    );
  });

  test('an input field id is 1 to 255 printable ASCII characters', () {
    expect(InputFieldId.parse('level')?.value, 'level');
    expect(InputFieldId.parse('x' * 255), isNotNull);
    for (final bad in [
      '',
      'x' * 256,
      'a b',
      'a\nb',
      'caf\u{e9}',
      'a\u{d800}',
    ]) {
      expect(InputFieldId.parse(bad), isNull, reason: bad);
    }
  });

  test('a typed input sent with a lone surrogate, read through the replacing '
      'door, arrives with U+FFFD in its place', () {
    final verdict = VerdictOnShownMessage.fromJson(
      JsonObject.decodeReplacingNonInterchangeCharacters(
        r'{"shape":"ProposedCorrectionVerdict","inputs":{"why":"no\ud800"}}',
      ),
    );
    expect(
      verdict,
      isA<ProposedCorrectionVerdict>().having(
        (p) => p.inputs[_id('why')]?.text,
        'why',
        'no\u{fffd}',
      ),
    );
  });

  test('an input field id that is not one is refused by its position', () {
    for (final key in ['secret key', 'secret\u{e9}', '']) {
      expect(
        () => VerdictOnShownMessage.fromJson(
          JsonObject.of({
            'inputs': {'a': '1', key: '2'},
            'shape': 'ProposedCorrectionVerdict',
          }),
        ),
        throwsA(
          isA<JsonFieldException>()
              .having((e) => e.message, 'message', isNot(contains('secret')))
              .having(
                (e) => e.message,
                'message',
                endsWith('an input field id'),
              ),
        ),
        reason: key,
      );
    }
  });

  group('a verdict as JSON', () {
    test('names every shape it writes, and reads each one it names', () {
      final written = {
        for (final verdict in [
          const ApprovedVerdict(),
          const HeldOffVerdict(),
          ProposedCorrectionVerdict({}),
        ])
          verdict.toJson().string('shape'),
      };
      expect(VerdictOnShownMessage.shapeNames, written);
      for (final name in VerdictOnShownMessage.shapeNames) {
        final json = name == ProposedCorrectionVerdict.shapeName
            ? {'shape': name, 'inputs': <String, Object?>{}}
            : {'shape': name};
        expect(
          VerdictOnShownMessage.fromJson(JsonObject.of(json))
              .toJson()
              .string('shape'),
          name,
        );
      }
    });

    test("is written in a node's map form, to the byte", () {
      expect(
        jsonEncode(const ApprovedVerdict()),
        '{"shape":"ApprovedVerdict"}',
      );
      expect(jsonEncode(const HeldOffVerdict()), '{"shape":"HeldOffVerdict"}');
      expect(
        jsonEncode(
          ProposedCorrectionVerdict({
            _id('why'): _received('too high'),
            _id('level'): _received('1'),
          }),
        ),
        '{"inputs":{"level":"1","why":"too high"},'
        '"shape":"ProposedCorrectionVerdict"}',
      );
    });

    test('reads back as the verdict it was', () {
      expect(_read('{"shape":"ApprovedVerdict"}'), isA<ApprovedVerdict>());
      expect(_read('{"shape":"HeldOffVerdict"}'), isA<HeldOffVerdict>());
      expect(
        _read(
          jsonEncode(ProposedCorrectionVerdict({_id('level'): _received('1')})),
        ),
        isA<ProposedCorrectionVerdict>().having((p) => p.inputs, 'inputs', {
          _id('level'): _received('1'),
        }),
      );
      expect(
        _read('{"shape":"ProposedCorrectionVerdict","inputs":{}}'),
        isA<ProposedCorrectionVerdict>().having(
          (p) => p.inputs,
          'inputs',
          isEmpty,
        ),
      );
    });

    test("read back, a proposal's inputs refuse changes", () {
      final proposed = _read(
        '{"shape":"ProposedCorrectionVerdict","inputs":{"a":"1"}}',
      );
      expect(
        () => switch (proposed) {
          ProposedCorrectionVerdict(:final inputs) =>
            inputs[_id('a')] = _received('2'),
          ApprovedVerdict() || HeldOffVerdict() => fail('not a proposal'),
        },
        throwsUnsupportedError,
      );
    });

    final refused = {
      'an unknown shape': '{"shape":"Approve"}',
      "another package's shape": '{"shape":"UserSaid"}',
      'no shape': '{}',
      'a shape that is not a string': '{"shape":1}',
      'an extra field': '{"shape":"ApprovedVerdict","by":"example:sam"}',
      'an extra field on a proposal':
          '{"shape":"ProposedCorrectionVerdict","inputs":{},"target":"x"}',
      'a proposal with no inputs': '{"shape":"ProposedCorrectionVerdict"}',
      'inputs that are not an object':
          '{"shape":"ProposedCorrectionVerdict","inputs":[]}',
      'null inputs': '{"shape":"ProposedCorrectionVerdict","inputs":null}',
      'an input that is not text':
          '{"shape":"ProposedCorrectionVerdict","inputs":{"level":1}}',
      'a null input':
          '{"shape":"ProposedCorrectionVerdict","inputs":{"level":null}}',
    };
    for (final MapEntry(key: what, value: text) in refused.entries) {
      test('refuses $what', () {
        expect(() => _read(text), throwsA(isA<JsonFieldException>()));
      });
    }

    test('names a refused input by its position, not its key', () {
      expect(
        () => _read(
          '{"shape":"ProposedCorrectionVerdict",'
          '"inputs":{"a":"1","secret-key":2}}',
        ),
        throwsA(
          isA<JsonFieldException>()
              .having((e) => '${e.path}', 'path', 'inputs{1}')
              .having((e) => e.message, 'message', isNot(contains('secret'))),
        ),
      );
    });

    test(
      "refuses an unknown shape by the names it knows, not the sender's",
      () {
        expect(
          () => _read('{"shape":"secret-shape"}'),
          throwsA(
            isA<JsonFieldException>()
                .having((e) => '${e.path}', 'path', 'shape')
                .having(
                  (e) => e.message,
                  'message',
                  allOf([
                    for (final name in VerdictOnShownMessage.shapeNames)
                      contains('`$name`'),
                  ]),
                ),
          ),
        );
      },
    );

    for (final text in [
      '{"shape":"secret-shape"}',
      '{"shape":{"secret-key":"secret-value"}}',
      '{"shape":["secret-value"]}',
      '{"shape":"HeldOffVerdict","secret-key":"secret-value"}',
      '{"shape":"ProposedCorrectionVerdict","inputs":{},'
          '"secret-key":"secret-value"}',
      '{"shape":"ProposedCorrectionVerdict",'
          '"inputs":{"secret-key":{"secret-key":"secret-value"}}}',
    ]) {
      test("a refusal repeats none of the sender's text: $text", () {
        expect(
          () => _read(text),
          throwsA(
            isA<JsonFieldException>().having(
              (e) => '$e',
              'text',
              isNot(contains('secret')),
            ),
          ),
        );
      });
    }
  });
}
