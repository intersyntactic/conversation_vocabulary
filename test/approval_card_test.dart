// What a person approves is what they can see, and a press counts only from
// someone who was sent the card: hidden characters are shown, and each
// button carries a secret the drawing never sees.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart' as content_id;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_conversation_vocabulary/post_endpoint.dart' as narrow;
import 'package:is_conversation_vocabulary/src/shown_text.dart';
import 'package:is_conversation_vocabulary/src/stored_order.dart';
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart'
    show BuiltFile, TextRequestBody;
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

String _char(int rune) => String.fromCharCode(rune);

JsonObject _body(ApprovalCardContent texts, {Object? approve, Object? refuse}) {
  String escaped(PostText text) => text.value
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;');
  return JsonObject.of({
    'channel': 'C123',
    'thread_ts': '1700000000.000100',
    'why': escaped(texts.why),
    'whatItDoes': escaped(texts.whatItDoes),
    'change': escaped(texts.change),
    'approve': approve ?? cardSecret('approve'),
    'refuse': refuse ?? cardSecret('refuse'),
  });
}

GrantToPost? _grant(
  ApprovalCardContent texts, {
  JsonObject? body,
  ApprovalCardSecrets? secrets,
}) => GrantToPost.of(
  shape: cardShape,
  to: slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: texts,
  drawn: drawn([body ?? _body(texts)]),
  cardSecrets: secrets ?? cardSecrets,
);

/// The body sent, as the platform reads it.
Object? _sent(GrantToPost granted) => switch (granted.sending) {
  PostSentAsWebRequests(:final requests) =>
    switch (requests.single.proposed.body) {
      TextRequestBody(:final text) => jsonDecode(text),
      BuiltFile() || null => null,
    },
  PostBodiesToConversation(:final bodies) => bodies.single.toJson(),
};

void main() {
  group('hidden characters', () {
    test('a payload spelled in variation selectors is shown, not approved '
        'unseen', () {
      final hidden = [
        for (final byte in utf8.encode('key'))
          _char(byte < 16 ? 0xFE00 + byte : 0xE0100 + byte - 16),
      ].join();
      final shown = card(change: 'Hello$hidden').change.value;
      expect(shown, 'Hello⟨U+E015B⟩⟨U+E0155⟩⟨U+E0169⟩');
      expect(showsEveryCharacter(shown), isTrue);
    });

    test('each kind is marked, and what a reader can see is left alone', () {
      for (final rune in [
        0x00, 0x09, 0x0B, 0x0C, 0x0D, 0x1B, 0x7F, 0x85, // controls, tab too
        0xA0, 0x2003, 0x202F, 0x3000, 0x2028, 0x2029, // other spaces
        0xAD, 0x200B, 0x200D, 0x202E, 0x2066, 0xFEFF, 0xE0041, // formats
        0x034F, 0x115F, 0x3164, 0xFFA0, 0xFE0F, 0xE01EF, // ignorable
        0x2800, 0xFFFC, 0x13441, 0x16FE4, 0x1D159, // blanks
        // Every one Unicode 17 calls an invisible stacker, then others that
        // join or change their neighbours.
        0x1039, 0x17D2, 0x1A60, 0x1BAB, 0xAAF6, 0x10A3F, 0x11133, 0x113D0,
        0x1193E, 0x11A47, 0x11A99, 0x11D45, 0x11D97, 0x11F42,
        0x2D7F, 0x1107F, 0x1BC9D, 0x1DA9B, 0x1DAA0,
        0xE000, 0x10FFFD, 0x0378, 0xE0FFF, // private use, unassigned
        0x27E8, // the bracket that opens a mark
      ]) {
        final hex = rune.toRadixString(16).toUpperCase().padLeft(4, '0');
        expect(showHiddenCharacters('a${_char(rune)}b'), 'a⟨U+$hex⟩b');
        if (rune != 0x0378) {
          expect(showsEveryCharacter(_char(rune)), isFalse, reason: hex);
        }
      }
      const seen =
          'Post “£5” to José, 東京, Привет, عربي, हिन्दी? 👍 {"a": 1}\n⟩';
      expect(showHiddenCharacters(seen), seen);
      expect(showsEveryCharacter(seen), isTrue);
    });

    test('nothing Unicode calls a control, format, separator or ignorable '
        'shows plainly, except a space and a line feed', () {
      final hidden = RegExp(
        r'[\p{Default_Ignorable_Code_Point}\p{C}\p{Z}]',
        unicode: true,
      );
      final missed = [
        for (var rune = 0; rune <= 0x10FFFF; rune++)
          if ((rune < 0xD800 || rune > 0xDFFF) &&
              rune != 0x20 &&
              rune != 0x0A &&
              hidden.hasMatch(_char(rune)) &&
              showHiddenCharacters(_char(rune)) == _char(rune))
            rune.toRadixString(16),
      ];
      expect(missed, isEmpty);
    });

    test(
      'the characters that show plainly are the ones that were looked at',
      () {
        final plain = [
          for (var rune = 0; rune <= 0x10FFFF; rune++)
            if ((rune < 0xD800 || rune > 0xDFFF) &&
                showHiddenCharacters(_char(rune)) == _char(rune))
              rune,
        ];
        // Drawn one by one in two browsers, and none of them was blank in most
        // fonts. A different count means this SDK knows other characters: add
        // each new one that draws as nothing to `_markedAnyway`, starting with
        // Unicode's Invisible_Stacker class, before changing the number.
        expect(plain, hasLength(159302));
      },
    );

    test('text that spells out a mark never looks like one', () {
      final real = showHiddenCharacters('a${_char(0x202E)}');
      final spelled = showHiddenCharacters('a⟨U+202E⟩');
      expect(real, 'a⟨U+202E⟩');
      expect(spelled, 'a⟨U+27E8⟩U+202E⟩');
    });

    test('a card reads back whichever of two SDKs knows a character', () {
      final unassigned = _char(0x0378);
      expect(
        showsEveryCharacter('a$unassigned'),
        isTrue,
        reason: 'plain to a writer whose SDK has learned it',
      );
      expect(
        showsEveryCharacter('a⟨U+1F44D⟩'),
        isTrue,
        reason: 'marked by a writer whose SDK had not',
      );
      expect(
        showsEveryCharacter(_char(0xE0FFF)),
        isFalse,
        reason: 'unassigned, but drawn as nothing',
      );
      expect(showsEveryCharacter('\uD83D⟨U+200B⟩\uDE00'), isFalse);
    });

    test('a card read back with a text that hides or fakes one is refused', () {
      final json = _grant(card())!.toJson();
      for (final (bad, why) in [
        ('Hello${_char(0xFE0F)}', 'hidden'),
        ('a\tb', 'a tab'),
        ('a⟨b', 'a bracket that opens no mark'),
        ('a⟨U+0061⟩', 'the mark of a letter that shows plainly'),
        ('a⟨U+0202E⟩', 'a mark not written as one is'),
        ('a⟨U+202e⟩', 'lower case'),
        ('a⟨U+FFFFFF⟩', 'no character'),
      ]) {
        expect(
          () => GrantToPost.fromJson(
            readUnder(
              ConsumerField.granted,
              JsonObject.of({
                ...json,
                'content': {'why': 'w', 'whatItDoes': 'd', 'change': bad},
              }),
            ),
          ),
          refusedAs(
            '`granted.content.change` is not a card text with every hidden '
            'character shown as a mark and its right-to-left words kept in '
            'order',
          ),
          reason: why,
        );
      }
    });

    test('a card whose texts needed marking is drawn and granted', () {
      final texts = card(why: 'a & b${_char(0x200B)}', change: 'x\r\ny');
      expect(texts.change.value, 'x⟨U+000D⟩\ny');
      final granted = _grant(texts)!;
      expect(
        GrantToPost.fromJson(readUnder(ConsumerField.granted, granted.toJson()))
            .toJson(),
        granted.toJson(),
      );
    });
  });

  group('right-to-left words', () {
    const mark = '\u200E';
    // Two Hebrew words, two Arabic ones, and Arabic-Indic digits, spelled
    // out so this file reads the same whatever draws it.
    const alef = '\u05D0\u05D1', gimel = '\u05D2\u05D3';
    const seen = '\u0633\u0645', kalb = '\u0643\u0644';
    const digits = '\u0661\u0662';

    test('are kept in stored order by a mark after each run', () {
      for (final (text, ordered, why) in [
        ('cp a/b', 'cp a/b', 'none to keep'),
        ('cp $alef/$gimel x', '${mark}cp $alef$mark/$gimel$mark x', 'a path'),
        (
          'a $alef\u2192$gimel',
          '${mark}a $alef$mark\u2192$gimel$mark',
          'an arrow',
        ),
        (
          'a $seen\u{1F600}$kalb',
          '${mark}a $seen$mark\u{1F600}$kalb$mark',
          'an emoji',
        ),
        ('a ${alef}1', '${mark}a $alef${mark}1', 'a digit after'),
        ('a 1$alef', '${mark}a 1$alef$mark', 'a digit before'),
        (
          'a $alef\u00B2',
          '${mark}a $alef$mark\u00B2',
          'a number that is no digit',
        ),
        (
          'a $seen$digits $digits',
          '${mark}a $seen$mark$digits$mark $digits$mark',
          'Arabic-Indic digits are a run of their own',
        ),
        (
          'a $seen\u06F1',
          '${mark}a $seen$mark\u06F1$mark',
          'an extended digit acts as 0 to 9, and is a sign of its block',
        ),
        (
          'a $seen\u061F$kalb',
          '${mark}a $seen\u061F$kalb$mark',
          'punctuation that acts as a letter',
        ),
        (
          'a \u05D0\u05B8\u05D1 x',
          '${mark}a \u05D0\u05B8\u05D1$mark x',
          'a vowel point stays with its letter',
        ),
        (
          'a \u05D1\u05B8/$alef',
          '${mark}a \u05D1\u05B8$mark/$alef$mark',
          'the mark comes after a vowel point',
        ),
        (
          '$alef/$gimel',
          '$mark$alef$mark/$gimel$mark',
          'a line that starts right to left',
        ),
        (
          'x\n1 $alef/$gimel\ny',
          'x\n${mark}1 $alef$mark/$gimel$mark\ny',
          "only the lines that need it, an agent's own among them",
        ),
        (
          'pay \uFBD1 1\u21922',
          '${mark}pay \uFBD1$mark 1\u21922',
          'a sign an older app takes for a letter',
        ),
        (
          'a \u0663\u0897\u0664',
          '${mark}a \u0663$mark\u0897$mark\u0664$mark',
          'a combining mark an older app takes for a letter',
        ),
        (
          'a \u0663\u{10D40}',
          '${mark}a \u0663$mark\u{10D40}$mark',
          'a digit an older app takes for a letter',
        ),
        (
          'a \u06F1\u06F2',
          '${mark}a \u06F1$mark\u06F2$mark',
          'each sign by itself',
        ),
        (
          'a $alef\nb $gimel',
          '${mark}a $alef$mark\n${mark}b $gimel$mark',
          'two lines',
        ),
      ]) {
        expect(inStoredOrder(text), ordered, reason: why);
        expect(isInStoredOrder(ordered), isTrue, reason: why);
        expect(withoutOrderMarks(ordered), text, reason: why);
        if (text != ordered) {
          expect(isInStoredOrder(text), isFalse, reason: why);
        }
      }
    });

    test('every letter of a right-to-left script is one', () {
      final letters = RegExp(
        r'[\p{Script=Hebrew}\p{Script=Arabic}\p{Script=Syriac}'
        r'\p{Script=Thaana}\p{Script=Nko}\p{Script=Samaritan}'
        r'\p{Script=Mandaic}\p{Script=Adlam}\p{Script=Mende_Kikakui}'
        r'\p{Script=Hanifi_Rohingya}]',
        unicode: true,
      );
      final letter = RegExp(r'\p{L}', unicode: true);
      final missed = [
        for (var rune = 0x0590; rune <= 0x1EFFF; rune++)
          if ((rune < 0xD800 || rune > 0xDFFF) &&
              letters.hasMatch(_char(rune)) &&
              letter.hasMatch(_char(rune)) &&
              inStoredOrder(_char(rune)) == _char(rune))
            rune.toRadixString(16),
      ];
      expect(missed, isEmpty);
    });

    test('in the account and the change of a card, but not in its why', () {
      final texts = card(
        why: '$alef/$gimel',
        whatItDoes: 'Moves $alef/$gimel',
        change: 'Path $alef/$gimel',
      );
      expect(texts.why.value, '$alef/$gimel');
      expect(texts.whatItDoes.value, '${mark}Moves $alef$mark/$gimel$mark');
      expect(texts.change.value, '${mark}Path $alef$mark/$gimel$mark');
      final json = _grant(texts)!.toJson();
      expect(
        GrantToPost.fromJson(readUnder(ConsumerField.granted, json)).toJson(),
        json,
      );
      for (final (bad, why) in [
        ('Path $alef/$gimel', 'no marks'),
        ('Path $alef$mark/$gimel$mark', 'none at the start of the line'),
        ('${mark}Path $alef$mark/$gimel$mark$mark', 'one too many'),
        ('Pa${mark}th', 'one where none belongs'),
        ('${mark}Path $alef$mark\uFE0F', 'a hidden character beside one'),
      ]) {
        expect(
          () => GrantToPost.fromJson(
            readUnder(
              ConsumerField.granted,
              JsonObject.of({
                ...json,
                'content': {'why': 'w', 'whatItDoes': 'd', 'change': bad},
              }),
            ),
          ),
          refusedAs(
            '`granted.content.change` is not a card text with every hidden '
            'character shown as a mark and its right-to-left words kept in '
            'order',
          ),
          reason: why,
        );
      }
    });

    test("a mark in the agent's own text is shown, never taken for one", () {
      expect(
        card(change: 'Path $alef$mark/$gimel').change.value,
        '${mark}Path $alef$mark⟨U+200E⟩/$gimel$mark',
      );
    });
  });

  group('button secrets', () {
    test('are filled in by the grant where the drawing left a mark', () {
      final granted = _grant(card())!;
      expect(granted.drawn.bodies.single.toJson(), {
        ..._body(card()).toJson(),
        'approve': {'cardSecret': 'approve'},
        'refuse': {'cardSecret': 'refuse'},
      });
      expect(_sent(granted), {
        ..._body(card()).toJson(),
        'approve': approveSecret.hex,
        'refuse': refuseSecret.hex,
      });
    });

    test('go only where the shape puts them, whatever a text says', () {
      const spelled = '{"cardSecret":"approve"}';
      final texts = card(why: spelled, change: spelled);
      final sent = jsonEncode(_sent(_grant(texts)!));
      expect(approveSecret.hex.allMatches(sent), hasLength(1));
      expect(refuseSecret.hex.allMatches(sent), hasLength(1));
      expect(
        _grant(
          card(),
          body: JsonObject.of({..._body(card()), 'why': cardSecret('approve')}),
        ),
        isNull,
        reason: 'a mark where a text belongs',
      );
    });

    test('a drawing can put nothing but the right mark there', () {
      for (final (approve, refuse, why) in [
        (approveSecret.hex, null, 'a value of its own, even the right one'),
        (cardSecret('refuse'), null, "the other button's mark"),
        (null, cardSecret('approve'), "the other button's mark"),
        ({'cardSecret': 'other'}, null, 'no button'),
        ({'cardSecret': 'approve', 'x': 1}, null, 'more than the mark'),
      ]) {
        expect(
          _grant(
            card(),
            body: _body(card(), approve: approve, refuse: refuse),
          ),
          isNull,
          reason: why,
        );
      }
    });

    test('only a secret node may spell a mark in a card shape, so no text or '
        'literal is ever replaced by a secret', () {
      final fields = <String, Object?>{
        'channel': {'pinned': 'channel'},
        'thread_ts': {'pinned': 'thread_ts'},
        'whatItDoes': text('slack', source: 'whatItDoes'),
        'change': text('slack', source: 'change'),
        'approve': cardSecret('approve'),
        'refuse': cardSecret('refuse'),
      };
      for (final (extra, why) in [
        (literal({'cardSecret': 'approve'}), 'a literal mark'),
        (
          literal([
            {
              'a': {'cardSecret': 'approve'},
            },
          ]),
          'a mark deep in a literal',
        ),
        (
          object({'cardSecret': text('slack', source: 'why')}),
          "the agent's own words as a mark",
        ),
        (
          object({
            'a': object({
              'cardSecret': {'pinned': 'channel'},
            }),
          }),
          'a pin as a mark, nested',
        ),
      ]) {
        expect(
          () => PostShape.fromJson(
            JsonValue.parse({
              ...cardShapeJson(),
              'templates': {
                'card': object({...fields, 'x': extra}),
              },
            }),
          ),
          throwsA(isA<JsonFieldException>()),
          reason: why,
        );
      }
    });

    test('a body holds each secret exactly once', () {
      final shape = PostShape.fromJson(
        JsonValue.parse({
          ...cardShapeJson(),
          'templates': {
            'card': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'whatItDoes': text('slack', source: 'whatItDoes'),
              'change': text('slack', source: 'change'),
              'approve': cardSecret('approve'),
              'refuse': cardSecret('refuse'),
              'more': {
                'list': {
                  'of': ['again'],
                  'min': 0,
                  'max': 1,
                },
              },
            }),
            'again': cardSecret('approve'),
          },
        }),
      );
      GrantToPost? grant(List<Object?> more) => GrantToPost.of(
        shape: shape,
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: card(),
        drawn: drawn([
          JsonObject.of({
            ...{..._body(card()).toJson()}..remove('why'),
            'more': more,
          }),
        ]),
        cardSecrets: cardSecrets,
      );
      expect(grant([]), isNotNull);
      expect(grant([cardSecret('approve')]), isNull);
    });

    test('a shape every body of which holds a secret twice is refused when '
        'read, not when a card is drawn', () {
      PostShape read(Object? more) => PostShape.fromJson(
        JsonValue.parse({
          ...cardShapeJson(),
          'templates': {
            'card': object({
              'channel': {'pinned': 'channel'},
              'thread_ts': {'pinned': 'thread_ts'},
              'whatItDoes': text('slack', source: 'whatItDoes'),
              'change': text('slack', source: 'change'),
              'more': more,
            }),
            'approve': cardSecret('approve'),
            'refuse': cardSecret('refuse'),
            'either': object({
              'a': {'template': 'approve'},
            }),
          },
        }),
      );
      Map<String, Object?> inOrder(List<String> names) => {
        'listInOrder': names,
      };
      expect(read(inOrder(['approve', 'refuse'])), isA<PostShape>());
      for (final (names, why) in [
        (['approve', 'refuse', 'approve'], 'named twice'),
        (['approve', 'refuse', 'either'], 'again through another template'),
      ]) {
        expect(
          () => read(inOrder(names)),
          throwsA(isA<JsonFieldException>()),
          reason: why,
        );
      }
      expect(
        () => read(
          object({
            'both': inOrder(['approve', 'refuse']),
            'more': {
              'list': {
                'of': ['approve', 'either'],
                'min': 1,
                'max': 1,
              },
            },
          }),
        ),
        throwsA(isA<JsonFieldException>()),
        reason: 'whichever item the list holds',
      );
    });

    test('a card needs them, and a post has none', () {
      expect(
        GrantToPost.of(
          shape: cardShape,
          to: slackEndpoint,
          asAccount: hart,
          trajectory: trajectory,
          content: card(),
          drawn: drawn([_body(card())]),
        ),
        isNull,
      );
      GrantToPost? post(ApprovalCardSecrets? secrets) => GrantToPost.of(
        shape: slackShape,
        to: slackEndpoint,
        asAccount: hart,
        trajectory: trajectory,
        content: content('done'),
        drawn: drawn([slackBody('done')]),
        cardSecrets: secrets,
      );
      expect(post(null), isNotNull);
      expect(post(cardSecrets), isNull);
    });

    test('a card shape carries both in every body, and only a card shape '
        'carries any', () {
      Map<String, Object?> fields() => {
        'channel': {'pinned': 'channel'},
        'thread_ts': {'pinned': 'thread_ts'},
        'whatItDoes': text('slack', source: 'whatItDoes'),
        'change': text('slack', source: 'change'),
      };
      PostShape read(Map<String, Object?> card) => PostShape.fromJson(
        JsonValue.parse({
          ...cardShapeJson(),
          'templates': {'card': object(card)},
        }),
      );
      final both = {
        'approve': cardSecret('approve'),
        'refuse': cardSecret('refuse'),
      };
      expect(read({...fields(), ...both}), isA<PostShape>());
      for (final button in both.keys) {
        expect(
          () => read({
            ...fields(),
            ...{...both}..remove(button),
          }),
          throwsA(isA<JsonFieldException>()),
          reason: 'no $button',
        );
      }
      expect(
        () => read({
          'channel': {'pinned': 'channel'},
          'thread_ts': {'pinned': 'thread_ts'},
          'text': text('slack'),
          ...both,
        }),
        throwsA(isA<JsonFieldException>()),
        reason: "a post's shape",
      );
      expect(
        () => read({...fields(), ...both, 'x': cardSecret('later')}),
        throwsA(isA<JsonFieldException>()),
      );
    });

    test('are 32 bytes, differ, and are never printed or repeated', () {
      expect(ApprovalCardSecret.ofBytes(List.filled(32, 255))!.hex, 'f' * 64);
      expect(ApprovalCardSecret.ofBytes(List.filled(31, 1)), isNull);
      expect(ApprovalCardSecret.ofBytes([...List.filled(31, 1), 256]), isNull);
      expect(ApprovalCardSecret.parse('F' * 64), isNull);
      expect(
        ApprovalCardSecrets.of(approve: approveSecret, refuse: approveSecret),
        isNull,
      );
      expect(approveSecret, ApprovalCardSecret.parse('1' * 64));
      expect('$approveSecret $cardSecrets', isNot(contains('11')));
      for (final bad in [
        {'approve': 'planted', 'refuse': '2' * 64},
        {'approve': '7' * 64, 'refuse': '7' * 64},
      ]) {
        expect(
          () => ApprovalCardSecrets.fromJson(JsonValue.parse(bad)),
          throwsA(
            isA<JsonFieldException>().having(
              (e) => '$e',
              'text',
              allOf(isNot(contains('planted')), isNot(contains('777'))),
            ),
          ),
        );
      }
    });

    test('are recorded as the sha256 of their bytes, which the narrow library '
        'can compare', () {
      final bytes = List.generate(32, (i) => i);
      final secret = ApprovalCardSecret.ofBytes(bytes)!;
      expect(
        secret.sha256.bytes,
        content_id.sha256(content_id.Sha256Name.digestOfHex(secret.hex)!),
      );
      // Computed with `shasum -a 256` over the bytes 00 to 1f.
      expect(
        secret.sha256.hex,
        '630dcd2966c4336691125448bbb25b4ff412a49c732db2c8abc1b8581bd710dd',
      );
      expect(
        narrow.ApprovalCardSecretSha256.parse(secret.sha256.hex),
        secret.sha256,
      );
    });
  });
}
