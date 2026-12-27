/// Text for a person who approves what they read: every character that
/// draws as nothing, or that changes how the text around it reads, is shown
/// as a mark such as `⟨U+202E⟩`.
library;

/// What may show as itself: a space, a line feed, and letters, marks,
/// digits, punctuation and symbols that Unicode doesn't say to ignore.
/// Anything else is marked, so a character nobody thought of is shown
/// rather than missed: controls, formats, other spaces, private-use and
/// unassigned characters, and every default-ignorable one, such as a
/// variation selector, 256 of which can spell out hidden bytes.
final _plain = RegExp(
  r'^(?![\p{Default_Ignorable_Code_Point}])[ \n\p{L}\p{M}\p{N}\p{P}\p{S}]$',
  unicode: true,
);

/// Characters [_plain] takes that must be marked all the same: letters and
/// symbols that draw as a blank, and the bracket that opens a mark, so text
/// that spells out a mark never looks like one.
const _markedAnyway = {
  0x27E8, // the bracket ⟨
  0x2800, // braille blank
  0x13441, 0x13442, // hieroglyph blanks
  0x16FE4, // Khitan filler
  0x1D159, // musical null notehead
};

bool _showsPlainly(int rune) =>
    !_markedAnyway.contains(rune) && _plain.hasMatch(String.fromCharCode(rune));

String _mark(int rune) =>
    '⟨U+${rune.toRadixString(16).toUpperCase().padLeft(4, '0')}⟩';

/// [text] with each character that doesn't show plainly as its mark. Two
/// different texts never give the same result. Running it twice marks the
/// marks, so whoever builds a card runs it once: `ApprovalCardContent`.
///
/// It doesn't show look-alikes, such as a Cyrillic `а` for a Latin `a`,
/// letters written right to left reordering the digits beside them, stacked
/// combining marks, or a long run of ordinary spaces or line feeds.
String showHiddenCharacters(String text) => [
  for (final rune in text.runes)
    _showsPlainly(rune) ? String.fromCharCode(rune) : _mark(rune),
].join();

final _markPattern = RegExp('⟨U\\+([0-9A-F]{4,6})⟩');

/// Whether [text] is one [showHiddenCharacters] gives: every character
/// shows plainly, and every `⟨` opens the mark of one that doesn't.
bool showsEveryCharacter(String text) => text
    .replaceAllMapped(_markPattern, (match) {
      final mark = match[0]!; // the whole match
      final rune = int.parse(match[1]!, radix: 16); // hex, from the pattern
      return rune <= 0x10FFFF && !_showsPlainly(rune) && _mark(rune) == mark
          ? ''
          : mark;
    })
    .runes
    .every(_showsPlainly);
