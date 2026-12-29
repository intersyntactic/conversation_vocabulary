// Our side writes the whole of an approval card from its shape and what it
// says: every field, in order, in places of its own, or nothing at all.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

/// The blocks of the card [shape] writes for [content].
Object? _blocks(ApprovalCardShape shape, ApprovalCardContent content) =>
    switch (writeCard(shape, content)) {
      CardWritten(:final message) => message.toJson()['blocks'],
      final CardNotWritten why => throw StateError('not written: $why'),
    };

ApprovalCardShape _shape(List<Object?> blocks, {int? mostBytes}) =>
    approvalCardShape(cardShapeJson(blocks: blocks, mostBytes: mostBytes));

/// A card whose changes' values go over blocks of at most [maxLength].
ApprovalCardShape _inBlocks(int maxLength, {int? most, int? wrapEvery}) {
  final items = <Object?>[
    eachField('whatItDoes'),
    eachField('change', [
      label,
      {
        'valueInBlocks': object({
          'type': fixed('section'),
          'text': {
            'list': [
              {'textBlock': style(maxLength: maxLength, wrapEvery: wrapEvery)},
            ],
          },
        }),
      },
    ]),
  ];
  return _shape([
    if (most == null)
      {'list': items}
    else
      {
        'listOfAtMost': {'most': most, 'items': items},
      },
  ]);
}

Map<String, Object?> _section(String text) => {
  'type': 'section',
  'text': [text],
};

Matcher _tooLong(Matcher what) =>
    isA<CardTooLong>().having((c) => c.what, 'what', what);

Matcher _field(String label) =>
    isA<FieldIsTooLong>().having((f) => f.label.value, 'label', label);

void main() {
  test('a card is its fixed parts, each field in order with its label and '
      'value apart, the reason, the pins and the secrets', () {
    final written = writeCard(
      cardShape,
      card(
        why: 'a & b',
        whatItDoes: {'Effect': 'posts'},
        change: {'Method': 'POST', 'Path': '/a<b', 'Text': 'one\ntwo'},
      ),
    );
    expect(
      written,
      isA<CardWritten>().having((c) => c.message.toJson(), 'message', {
        'channel': 'C123',
        'thread_ts': '1700000000.000100',
        'blocks': [
          'What it does',
          'Effect',
          'posts',
          'The change',
          'Method',
          'POST',
          'Path',
          '/a&lt;b',
          'Text',
          'one\ntwo',
          'a &amp; b',
        ],
        'approve': approveSecret.hex,
        'refuse': refuseSecret.hex,
      }),
    );
  });

  test('fields may be shown inside anything, at any depth, and hold the pins '
      'and the trajectory', () {
    final shape = _shape([
      object({
        'rows': {
          'list': [
            eachField('whatItDoes', [
              {
                'list': [
                  object({'box': label}),
                  object({
                    'box': value(),
                    'in': {'pinned': 'channel'},
                    'id': {'trajectory': <String, Object?>{}},
                  }),
                ],
              },
            ]),
          ],
        },
      }),
      eachField('change'),
    ]);
    expect(
      _blocks(
        shape,
        card(whatItDoes: {'A': '1', 'B': '2'}, change: {'C': '3'}),
      ),
      [
        {
          'rows': [
            for (final (label, value) in [('A', '1'), ('B', '2')])
              [
                {'box': label},
                {'box': value, 'in': 'C123', 'id': trajectory.hex},
              ],
          ],
        },
        'C',
        '3',
      ],
    );
  });

  test('two fields may have one label, and each is shown', () {
    final path = CardLabel.parse('Path')!;
    final texts = ApprovalCardContent.showing(
      why: PostText.parse('w')!,
      whatItDoes: [CardField.of(path, 'a')!],
      change: [CardField.of(path, 'a')!, CardField.of(path, 'a')!],
    )!;
    expect(
      _blocks(_shape([eachField('whatItDoes'), eachField('change')]), texts),
      ['Path', 'a', 'Path', 'a', 'Path', 'a'],
    );
  });

  test('a value over several blocks is whole, each block in the shape\'s own '
      'part', () {
    expect(
      _blocks(
        _inBlocks(24),
        card(
          whatItDoes: {'A': 'x'},
          change: {'Text': 'first line\nsecond line & more', 'Path': '/p'},
        ),
      ),
      [
        [
          'A',
          'x',
          'Text',
          _section('first line\n'),
          _section('second line &amp; more'),
          'Path',
          _section('/p'),
        ],
      ],
    );
  });

  group('a card is refused, never cut short,', () {
    test('when the reason is longer than its place, escaped', () {
      final shape = _shape([
        eachField('whatItDoes'),
        eachField('change'),
        why(style(maxLength: 6)),
      ]);
      expect(writeCard(shape, card(why: 'a&')), isA<CardWritten>());
      expect(writeCard(shape, card(why: 'ab&')), _tooLong(isA<WhyIsTooLong>()));
    });

    test('when a value is longer than its place, naming its field', () {
      final shape = _shape([
        eachField('whatItDoes'),
        eachField('change', [label, value(style(maxLength: 3))]),
      ]);
      expect(
        writeCard(shape, card(change: {'Row': 'abc', 'Place': '\u{1f600}x'})),
        isA<CardWritten>(),
      );
      expect(
        writeCard(shape, card(change: {'Row': 'abc', 'Place': 'abcd'})),
        _tooLong(_field('Place')),
      );
    });

    test('when a block has no room for a character of a value', () {
      expect(
        writeCard(_inBlocks(3), card(change: {'Row': 'abcd'})),
        _tooLong(_field('Row')),
      );
    });

    test('when the fields and their blocks are more than a list holds', () {
      final lines = {'Text': 'line one\nline two\nline three\n'};
      ApprovalCardContent texts(Map<String, String> change) =>
          card(whatItDoes: {'A': 'x'}, change: change);
      expect(_blocks(_inBlocks(11), texts(lines)), [
        [
          'A',
          'x',
          'Text',
          _section('line one\n'),
          _section('line two\n'),
          _section('line three\n'),
        ],
      ]);
      expect(
        writeCard(_inBlocks(11, most: 6), texts(lines)),
        isA<CardWritten>(),
      );
      for (final (most, change) in [
        (5, lines),
        (6, {...lines, 'B': 'y'}),
      ]) {
        expect(
          writeCard(_inBlocks(11, most: most), texts(change)),
          _tooLong(isA<TooManyBlocks>()),
        );
      }
    });

    test('when the whole card is more bytes than its shape allows, counted '
        'as sent, secrets and all', () {
      final texts = card(why: 'é"');
      final bytes = switch (writeCard(cardShape, texts)) {
        CardWritten(:final message) => utf8.encode(jsonEncode(message)).length,
        CardNotWritten() => throw StateError('not written'),
      };
      CardWriting ofAtMost(int most) =>
          writeCard(approvalCardShape(cardShapeJson(mostBytes: most)), texts);
      expect(ofAtMost(bytes), isA<CardWritten>());
      expect(ofAtMost(bytes - 1), _tooLong(isA<WholeCardIsTooLong>()));
    });

    test('when it is more than checked_json holds', () {
      final shape = _inBlocks(18);
      expect(
        writeCard(shape, card(change: {'Text': 'x' * jsonValueCountLimit})),
        _tooLong(isA<WholeCardIsTooLong>()),
      );
    });
  });

  test('a shape that is not for the conversation is another answer than too '
      'long', () {
    final elsewhere = PostEndpoint.of(
      PlatformName.parse('teams')!,
      slackEndpoint.pinMap,
    )!;
    expect(
      cardShape.write(
        to: elsewhere,
        trajectory: trajectory,
        content: card(),
        secrets: cardSecrets,
      ),
      isA<CardNotForThisConversation>(),
    );
    expect(
      grantCard(to: elsewhere),
      isA<CardNotGranted>().having(
        (n) => n.why,
        'why',
        isA<CardNotForThisConversation>(),
      ),
    );
    expect(
      grantCard(content: card(why: 'x' * 4001)),
      isA<CardNotGranted>().having(
        (n) => n.why,
        'why',
        _tooLong(isA<WhyIsTooLong>()),
      ),
    );
  });

  test('a grant sends the very card its shape writes, holds no drawing, and '
      'reads back', () {
    final granted = grantedCard();
    final written = writeCard(cardShape, card());
    expect(
      granted.sending,
      isA<PostSentAsWebRequests>().having(
        (s) => s.requests,
        'requests',
        hasLength(1),
      ),
    );
    final json = granted.toJson();
    expect(
      json.keys,
      unorderedEquals([
        'shape',
        'to',
        'asAccount',
        'trajectory',
        'content',
        'cardSecrets',
      ]),
    );
    final back = GrantToPost.fromJson(readUnder(ConsumerField.granted, json));
    expect(back, isA<ApprovalCardGrant>());
    expect(back.toJson(), json);
    expect(back.trajectory, trajectory);
    expect(written, isA<CardWritten>());
  });

  test('a grant whose content no longer fits its shape is refused', () {
    expect(
      () => GrantToPost.fromJson(
        readUnder(ConsumerField.granted, {
          ...grantedCard().toJson(),
          'content': card(why: 'x' * 4001).toJson(),
        }),
      ),
      refusedAs(
        '`granted` is not an approval card its shape has room for, to an '
        'endpoint its shape admits',
      ),
    );
  });

  test('its shape reads back to the same JSON and id, limits and all', () {
    for (final shape in [
      cardShape,
      _inBlocks(24, most: 50, wrapEvery: 10),
      _shape([eachField('whatItDoes'), eachField('change')], mostBytes: 28000),
    ]) {
      final back = PostShape.fromJson(
        JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
      );
      expect(back.toJson(), shape.toJson());
      expect(back.id, shape.id);
      expect(back, isA<ApprovalCardShape>());
    }
  });

  group('what a card says', () {
    test('is never without an account or a change', () {
      final one = fields({'A': 'x'});
      ApprovalCardContent? of(List<CardField> does, List<CardField> change) =>
          ApprovalCardContent.showing(
            why: PostText.parse('w')!,
            whatItDoes: does,
            change: change,
          );
      expect(of(one, one), isNotNull);
      expect(of([], one), isNull);
      expect(of(one, []), isNull);
      for (final key in ['whatItDoes', 'change']) {
        expect(
          () => ApprovalCardContent.fromJson(
            readUnder(ConsumerField.content, {
              ...card().toJson(),
              key: <Object?>[],
            }),
          ),
          refusedAs('`content.$key` is not a list of one or more card fields'),
        );
      }
    });

    test('has labels of 1 to 24 Latin letters and single spaces', () {
      for (final good in ['A', 'What it does', 'x' * 24]) {
        expect(CardLabel.parse(good)?.value, good);
      }
      for (final bad in [
        '',
        ' A',
        'A ',
        'A  B',
        'A:',
        'A1',
        'É',
        'А', // Cyrillic
        'A\n',
        'x' * 25,
      ]) {
        expect(CardLabel.parse(bad), isNull, reason: jsonEncode(bad));
      }
    });

    test('has values JSON can carry, and can\'t be changed once made', () {
      expect(CardField.of(CardLabel.parse('A')!, 'a\uFFFE'), isNull);
      expect(CardField.of(CardLabel.parse('A')!, '\uD800'), isNull);
      final given = fields({'A': 'x'});
      final texts = ApprovalCardContent.showing(
        why: PostText.parse('w')!,
        whatItDoes: given,
        change: given,
      )!;
      given.clear();
      expect(texts.change, hasLength(1));
      expect(() => texts.change.clear(), throwsUnsupportedError);
    });
  });
}
