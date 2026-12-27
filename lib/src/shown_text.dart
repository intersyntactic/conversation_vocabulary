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

/// Characters [_plain] takes that must be marked all the same: ones that
/// draw as nothing, alone or by joining their neighbours, and the bracket
/// that opens a mark, so text that spells out a mark never looks like one.
///
/// Khmer and Burmese write U+17D2 and U+1039 in ordinary words, which then
/// read with marks in them.
final _markedAnyway = {
  0x27E8, // the bracket ⟨
  0x2800, // braille blank
  0xFFFC, // object replacement, which some fonts draw with no width
  // Unicode's invisible stackers, and two joiners like them.
  0x1039, 0x17D2, 0x1A60, 0x1BAB, 0xAAF6, 0x10A3F, 0x11133, 0x113D0, //
  0x1193E, 0x11A47, 0x11A99, 0x11D45, 0x11D97, 0x11F42, //
  0x2D7F, 0x1107F, //
  0x13440, 0x13441, 0x13442, // hieroglyph mirror and blanks
  0x16FE4, // Khitan filler
  0x1BC9D, // shorthand thick letter selector
  0x1D159, // musical null notehead
  for (var rune = 0x1DA9B; rune <= 0x1DAAF; rune++) rune, // SignWriting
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
/// stacked combining marks, or a long run of ordinary spaces or line feeds.
///
/// Nor does it keep words in order on the screen. Hebrew and Arabic words
/// swap places across the spaces and punctuation between them, so a path of
/// two Hebrew folders reads the wrong way round. Marking their letters would
/// make them unreadable, so it falls to a card shape's escape table to keep
/// them as stored, and to its connector to test that with Unicode's
/// bidirectional algorithm. U+200E after each separator isn't enough: digits
/// need it before them too, and a symbol the table doesn't list, such as an
/// emoji, still swaps the words on either side of it.
String showHiddenCharacters(String text) => [
  for (final rune in text.runes)
    _showsPlainly(rune) ? String.fromCharCode(rune) : _mark(rune),
].join();

final _markPattern = RegExp('⟨U\\+([0-9A-F]{4,6})⟩');

final _unassigned = RegExp(
  r'^(?!\p{Default_Ignorable_Code_Point})\p{Cn}$',
  unicode: true,
);

/// Whether [text] is one [showHiddenCharacters] gives: every character
/// shows plainly, and every `⟨` opens a mark.
///
/// Which characters are assigned grows with each Unicode version, so a card
/// may be read by a program whose SDK knows more or fewer of them than its
/// writer's. A character this SDK has yet to learn is taken as it is, and a
/// mark of any but an ASCII character that shows plainly is taken as a
/// mark, so the two never disagree about a card.
///
/// So this alone doesn't promise that a person sees every character: a few
/// unassigned ones draw as nothing. [showHiddenCharacters] marks them all,
/// so only a program that writes a card's JSON without it could leave one,
/// or an SDK that has since learned a new character that draws as nothing.
/// A test fails when an SDK learns new characters, so they are looked at.
bool showsEveryCharacter(String text) => text
    .replaceAllMapped(_markPattern, (match) {
      final mark = match[0]!; // the whole match
      final rune = int.parse(match[1]!, radix: 16); // hex, from the pattern
      return rune <= 0x10FFFF &&
              _mark(rune) == mark &&
              (rune > 0x7F || !_showsPlainly(rune))
          ? 'x'
          : mark;
    })
    .runes
    .every(
      (rune) =>
          _showsPlainly(rune) ||
          (!_markedAnyway.contains(rune) &&
              _unassigned.hasMatch(String.fromCharCode(rune))),
    );
