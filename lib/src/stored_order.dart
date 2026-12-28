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
  (0x10D40, 0x10D49),
  (0x10E60, 0x10E7E),
];

enum _Run { rightToLeft, arabicNumber }

bool _isIn(List<(int, int)> ranges, int rune) =>
    ranges.any((range) => range.$1 <= rune && rune <= range.$2);

_Run? _runOf(int rune) => rune < 0x0590
    ? null
    : _isIn(_arabicNumber, rune)
    ? _Run.arabicNumber
    : _isIn(_rightToLeft, rune)
    ? _Run.rightToLeft
    : null;

final _combining = RegExp(r'^\p{M}$', unicode: true);

/// [text], which holds no U+200E, with one after each run of right-to-left
/// characters and after each run of Arabic numbers, so everything on a line
/// that starts with a left-to-right letter is drawn in the order it is
/// stored, and each word still reads right to left. A combining mark belongs
/// to the run it is in: a U+200E never parts a vowel point from its letter.
String inStoredOrder(String text) {
  final out = StringBuffer();
  _Run? open;
  for (final rune in text.runes) {
    final char = String.fromCharCode(rune);
    final run = open != null && _combining.hasMatch(char) ? open : _runOf(rune);
    if (open != null && run != open) out.write(_leftToRightMark);
    out.write(char);
    open = run;
  }
  if (open != null) out.write(_leftToRightMark);
  return out.toString();
}

/// Whether [text] is one [inStoredOrder] gives: a U+200E after each run, and
/// nowhere else.
bool isInStoredOrder(String text) =>
    inStoredOrder(withoutOrderMarks(text)) == text;

/// [text] without what [inStoredOrder] added.
String withoutOrderMarks(String text) => text.replaceAll(_leftToRightMark, '');
