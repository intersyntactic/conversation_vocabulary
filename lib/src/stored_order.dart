/// Text for a person who approves what they read, in the order it is stored.
///
/// A screen draws Hebrew and Arabic right to left, and whatever sits between
/// two such words, a space, an arrow or an emoji, takes their direction, so
/// the words swap places: `cp A B` can read `cp B A`.
library;

/// The left-to-right mark, which draws as nothing and is where the text
/// after it takes its direction from.
const _leftToRightMark = '\u200E';

/// Characters whose Bidi_Class is R or AL, unassigned ones included, from
/// Unicode 18's DerivedBidiClass.txt. Letters, and the punctuation that
/// behaves as they do, such as `؟`.
const _rightToLeft = <(int, int)>[
  (0x0590, 0x0590),
  (0x05BE, 0x05BE),
  (0x05C0, 0x05C0),
  (0x05C3, 0x05C3),
  (0x05C6, 0x05C6),
  (0x05CA, 0x05FF),
  (0x0608, 0x0608),
  (0x060B, 0x060B),
  (0x060D, 0x060D),
  (0x061B, 0x064A),
  (0x066D, 0x066F),
  (0x0671, 0x06D5),
  (0x06E5, 0x06E6),
  (0x06EE, 0x06EF),
  (0x06FA, 0x0710),
  (0x0712, 0x072F),
  (0x074B, 0x07A5),
  (0x07B1, 0x07EA),
  (0x07F4, 0x07F5),
  (0x07FA, 0x07FC),
  (0x07FE, 0x0815),
  (0x081A, 0x081A),
  (0x0824, 0x0824),
  (0x0828, 0x0828),
  (0x082E, 0x0858),
  (0x085C, 0x088F),
  (0x0892, 0x0896),
  (0x08A0, 0x08C9),
  (0x200F, 0x200F),
  (0xFB1D, 0xFB1D),
  (0xFB1F, 0xFB28),
  (0xFB2A, 0xFBC2),
  (0xFBD3, 0xFD3D),
  (0xFD50, 0xFD8F),
  (0xFD92, 0xFDC7),
  (0xFDF0, 0xFDFC),
  (0xFE70, 0xFEFE),
  (0x10800, 0x1091E),
  (0x10920, 0x10A00),
  (0x10A04, 0x10A04),
  (0x10A07, 0x10A0B),
  (0x10A10, 0x10A37),
  (0x10A3B, 0x10A3E),
  (0x10A40, 0x10AE4),
  (0x10AE7, 0x10B38),
  (0x10B40, 0x10D23),
  (0x10D28, 0x10D2F),
  (0x10D3A, 0x10D3F),
  (0x10D4A, 0x10D68),
  (0x10D6F, 0x10E5F),
  (0x10E7F, 0x10EAA),
  (0x10EAD, 0x10ECA),
  (0x10ED9, 0x10EEF),
  (0x10F00, 0x10F45),
  (0x10F51, 0x10F81),
  (0x10F86, 0x10FFF),
  (0x1E800, 0x1E8CF),
  (0x1E8D7, 0x1E943),
  (0x1E94B, 0x1EEEF),
  (0x1EEF2, 0x1EFFF),
];

/// Characters whose Bidi_Class is AN, from the same file: Arabic-Indic
/// digits and signs, which run left to right but sit among words as those
/// do. The extended digits U+06F0 to U+06F9 aren't: they act as 0 to 9.
const _arabicNumber = <(int, int)>[
  (0x0600, 0x0605),
  (0x0660, 0x0669),
  (0x066B, 0x066C),
  (0x06DD, 0x06DD),
  (0x0890, 0x0891),
  (0x08E2, 0x08E2),
  (0x10D30, 0x10D39),
  (0x10E60, 0x10E7E),
];

/// Combining marks, Bidi_Class NSM in the same file, that are written with
/// right-to-left letters: those in the blocks below and the ones any script
/// may use. Ones newer than Unicode 14 are left out, here and among the
/// numbers above: an app that doesn't know one takes it for a letter, so
/// each is a sign of its own. A table, never the SDK's own data, so two programs built with
/// different SDKs put the marks in the same places.
const _combining = <(int, int)>[
  (0x0300, 0x036F),
  (0x0591, 0x05BD),
  (0x05BF, 0x05BF),
  (0x05C1, 0x05C2),
  (0x05C4, 0x05C5),
  (0x05C7, 0x05C9),
  (0x0610, 0x061A),
  (0x064B, 0x065F),
  (0x0670, 0x0670),
  (0x06D6, 0x06DC),
  (0x06DF, 0x06E4),
  (0x06E7, 0x06E8),
  (0x06EA, 0x06ED),
  (0x0711, 0x0711),
  (0x0730, 0x074A),
  (0x07A6, 0x07B0),
  (0x07EB, 0x07F3),
  (0x07FD, 0x07FD),
  (0x0816, 0x0819),
  (0x081B, 0x0823),
  (0x0825, 0x0827),
  (0x0829, 0x082D),
  (0x0859, 0x085B),
  (0x0898, 0x089F),
  (0x08CA, 0x08E1),
  (0x08E3, 0x08FF),
  (0x1AB0, 0x1ACE),
  (0x1DC0, 0x1DFF),
  (0x20D0, 0x20F0),
  (0xFB1E, 0xFB1E),
  (0xFE20, 0xFE2F),
  (0x10A01, 0x10A03),
  (0x10A05, 0x10A06),
  (0x10A0C, 0x10A0F),
  (0x10A38, 0x10A3A),
  (0x10A3F, 0x10A3F),
  (0x10AE5, 0x10AE6),
  (0x10D24, 0x10D27),
  (0x10EAB, 0x10EAC),
  (0x10F46, 0x10F50),
  (0x10F82, 0x10F85),
  (0x1E8D0, 0x1E8D6),
  (0x1E944, 0x1E94A),
];

/// The blocks Unicode keeps for right-to-left scripts, where an app takes a
/// character it doesn't know yet for a letter.
const _rightToLeftBlocks = <(int, int)>[
  (0x0590, 0x08FF),
  (0xFB1D, 0xFDFF),
  (0xFE70, 0xFEFF),
  (0x10800, 0x10FFF),
  (0x1E800, 0x1EFFF),
];

enum _Run {
  rightToLeft,
  arabicNumber,

  /// One character of a right-to-left block that is neither: a sign or a
  /// digit. An app whose Unicode data is older than the sign takes it for a
  /// letter, so each is a run by itself, whatever this file knows of it.
  sign,
}

bool _isIn(List<(int, int)> ranges, int rune) =>
    ranges.any((range) => range.$1 <= rune && rune <= range.$2);

_Run? _runOf(int rune) => !_isIn(_rightToLeftBlocks, rune) && rune != 0x200F
    ? null
    : _isIn(_arabicNumber, rune)
    ? _Run.arabicNumber
    : _isIn(_rightToLeft, rune)
    ? _Run.rightToLeft
    : _Run.sign;

/// Whether [rune] is in a block Unicode keeps for right-to-left scripts.
bool isInRightToLeftBlock(int rune) => _isIn(_rightToLeftBlocks, rune);

/// [text], which holds no U+200E, with one after each run of right-to-left
/// characters, after each run of Arabic numbers and after each sign of a
/// right-to-left block, and one at the start of each line that holds any of
/// these. Everything is then drawn in the order it is stored, whatever the
/// line starts with, and each word still reads right to left.
///
/// A combining mark belongs to the run it is in, so a U+200E never parts a
/// vowel point from its letter.
///
/// It holds only where each text is laid out by itself. An app that picks
/// one direction for a whole element takes it from the element's first
/// letter, so a card shape keeps the agent's words out of the element that
/// shows the action.
String inStoredOrder(String text) =>
    text.split('\n').map(_lineInStoredOrder).join('\n');

String _lineInStoredOrder(String line) {
  final out = StringBuffer();
  _Run? open;
  for (final rune in line.runes) {
    final run = open != null && _isIn(_combining, rune) ? open : _runOf(rune);
    if (open != null &&
        (run != open || run == _Run.sign && !_isIn(_combining, rune))) {
      out.write(_leftToRightMark);
    }
    out.writeCharCode(rune);
    open = run;
  }
  if (open != null) out.write(_leftToRightMark);
  final marked = out.toString();
  return marked == line ? line : '$_leftToRightMark$marked';
}

/// Whether [text] is one [inStoredOrder] gives: a U+200E in each place it
/// puts one, and nowhere else.
bool isInStoredOrder(String text) =>
    inStoredOrder(withoutOrderMarks(text)) == text;

/// [text] without what [inStoredOrder] added.
String withoutOrderMarks(String text) => text.replaceAll(_leftToRightMark, '');
