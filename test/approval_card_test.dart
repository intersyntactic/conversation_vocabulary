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

/// The body sent, as the platform reads it.
Object? _sent(GrantToPost granted) => switch (granted.sending) {
  PostSentAsWebRequests(:final requests) =>
    switch (requests.single.proposed.body) {
      TextRequestBody(:final text) => jsonDecode(text),
      BuiltFile() || null => null,
    },
  PostBodiesToConversation(:final bodies) => bodies.single.toJson(),
};

/// [value] as a card shows it.
String _shown(String value) =>
    CardField.of(CardLabel.parse('Text')!, value)!.shown.value;

void main() {
  group('hidden characters', () {
    test('a payload spelled in variation selectors is shown, not approved '
        'unseen', () {
      final hidden = [
        for (final byte in utf8.encode('key'))
          _char(byte < 16 ? 0xFE00 + byte : 0xE0100 + byte - 16),
      ].join();
      final shown = _shown('Hello$hidden');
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
      final json = grantedCard().toJson();
      for (final (bad, why) in [
        ('Hello${_char(0xFE0F)}', 'hidden'),
        ('a\tb', 'a tab'),
        ('a⟨b', 'a bracket that opens no mark'),
        ('a⟨U+0061⟩', 'the mark of a letter that shows plainly'),
        ('a⟨U+0202E⟩', 'a mark not written as one is'),
        ('a⟨U+202e⟩', 'lower case'),
        ('a⟨U+FFFFFF⟩', 'no character'),
        ('⟨blank⟩a', 'a value said to be blank that is not'),
        ('a⟨blank⟩', 'the word for blank after something'),
      ]) {
        for (final (content, place) in [
          (
            {
              'why': 'w',
              'whatItDoes': [
                {'label': 'Text', 'value': 'd'},
              ],
              'change': [
                {'label': 'Text', 'value': 'd'},
                {'label': 'Text', 'value': bad},
              ],
            },
            '`granted.content.change[1].value` is not a card text with every '
                'hidden character shown as a mark and its right-to-left words '
                'kept in order',
          ),
          (
            {...card().toJson(), 'why': bad},
            '`granted.content.why` is not a card text with every hidden '
                'character shown as a mark',
          ),
        ]) {
          expect(
            () => GrantToPost.fromJson(
              readUnder(ConsumerField.granted, {...json, 'content': content}),
            ),
            refusedAs(place),
            reason: why,
          );
        }
      }
    });

    test('a card whose texts needed marking is written and granted', () {
      final texts = card(
        why: 'a & b${_char(0x200B)}',
        change: {'Text': 'x\r\ny'},
      );
      expect(texts.change.single.shown.value, 'x⟨U+000D⟩\ny');
      final granted = grantedCard(content: texts);
      expect(
        GrantToPost.fromJson(readUnder(ConsumerField.granted, granted.toJson()))
            .toJson(),
        granted.toJson(),
      );
    });

    test('a value that would show nothing says so, and what it holds', () {
      for (final (value, shown) in [
        ('', '⟨blank⟩'),
        ('  ', '⟨blank⟩  '),
        (' \n', '⟨blank⟩ \n'),
        ('\t', '⟨U+0009⟩'),
        ('⟨blank⟩', '⟨U+27E8⟩blank⟩'),
      ]) {
        expect(_shown(value), shown);
        final field = CardField.of(CardLabel.parse('Text')!, value)!;
        expect(CardField.fromJson(field.toJson()), field);
      }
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
        whatItDoes: {'Text': 'Moves $alef/$gimel'},
        change: {'Text': 'Path $alef/$gimel'},
      );
      expect(texts.why.value, '$alef/$gimel');
      expect(
        texts.whatItDoes.single.shown.value,
        '${mark}Moves $alef$mark/$gimel$mark',
      );
      expect(
        texts.change.single.shown.value,
        '${mark}Path $alef$mark/$gimel$mark',
      );
      expect(ApprovalCardContent.fromJson(texts.toJson()), texts);
      for (final (bad, why) in [
        ('Path $alef/$gimel', 'no marks'),
        ('Path $alef$mark/$gimel$mark', 'none at the start of the line'),
        ('${mark}Path $alef$mark/$gimel$mark$mark', 'one too many'),
        ('Pa${mark}th', 'one where none belongs'),
        ('${mark}Path $alef$mark\uFE0F', 'a hidden character beside one'),
      ]) {
        expect(
          () => CardField.fromJson(
            readUnder(ConsumerField.text, {'label': 'Text', 'value': bad}),
          ),
          refusedAs(
            '`text.value` is not a card text with every hidden character shown '
            'as a mark and its right-to-left words kept in order',
          ),
          reason: why,
        );
      }
    });

    test("a mark in the agent's own text is shown, never taken for one", () {
      expect(
        _shown('Path $alef$mark/$gimel'),
        '${mark}Path $alef$mark⟨U+200E⟩/$gimel$mark',
      );
    });
  });

  group('button secrets', () {
    test('are written where the shape puts them and nowhere else, whatever a '
        'text says', () {
      const spelled = '{"cardSecret":"approve"}';
      final sent = jsonEncode(
        _sent(
          grantedCard(
            content: card(why: spelled, change: {'A': spelled}),
          ),
        ),
      );
      expect(approveSecret.hex.allMatches(sent), hasLength(1));
      expect(refuseSecret.hex.allMatches(sent), hasLength(1));
      expect(
        _sent(grantedCard()),
        allOf(
          containsPair('approve', approveSecret.hex),
          containsPair('refuse', refuseSecret.hex),
        ),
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
