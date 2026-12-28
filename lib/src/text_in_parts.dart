/// A card's text cut into parts, for a platform whose blocks are shorter
/// than the text.
library;

import 'escape_table.dart';

/// What starts a part that carries on a line the part before it broke.
/// Without it a cut would look like a line end, and a part could start with
/// a right-to-left letter, which turns the whole part around. A card's text
/// can't hold it: a `⟨` there is always shown as a mark.
const lineContinues = '⟨line continues⟩';

/// What is never cut: a hidden character's mark, a flag's two halves, or one
/// character, with up to 30 accents, vowel points, skin tones or direction
/// marks that belong to it, then up to 30 line ends, so none of them starts
/// a part. 30 is as many marks as Unicode expects on one character. Two SDKs
/// may differ on whether a new character is an accent; a drawing cut by one
/// is then refused by the other, never granted wrongly.
final _uncut = RegExp(
  r'(?:(?:⟨[^⟩]*⟩|[\u{1F1E6}-\u{1F1FF}]{2}|[^\n])'
  r'[\p{M}\u{1F3FB}-\u{1F3FF}\u200E]{0,30})?\n{0,30}',
  unicode: true,
);

/// A character a person can see.
final _visible = RegExp(r'[^ \n\u200E]', unicode: true);

/// [text], one of a card's as `textSlotSources` gives it, in parts of at
/// most [maxLength] UTF-16 code units once escaped by [table], each escaped.
/// Joined in order, with [lineContinues] taken from the start of each part
/// that has it, they are the whole text.
///
/// Null when [text] is empty, when a part would show nothing, as one of
/// thousands of blank lines would, or when [maxLength] is too short for a
/// character, what belongs to it, and the [lineContinues] before it.
///
/// Each part but the last ends at the last line end that fits and has
/// something to show after it. When none does, it ends before the last space that fits, or else between two
/// characters, and the next part starts with [lineContinues]. The cut comes
/// before the space, not after, since a space at the end of a block can't
/// be seen.
///
/// `GrantToPost.of` takes these parts and no others, so a drawing program
/// draws them with this.
List<String>? textInParts(String text, EscapeTable table, int maxLength) {
  final pieces = [
    for (final match in _uncut.allMatches(text))
      if (match[0] case final piece? when piece.isNotEmpty) piece,
  ];
  if (pieces.isEmpty) return null;
  final escaped = [for (final piece in pieces) table.escape(piece).text];
  final continues = table.escape(lineContinues).text;
  final lastVisible = pieces.lastIndexWhere(_isVisible);
  final parts = <String>[];
  var start = 0;
  var opening = '';
  do {
    var length = opening.length;
    var end = start;
    while (end < pieces.length && length + escaped[end].length <= maxLength) {
      length += escaped[end].length;
      end++;
    }
    if (end < pieces.length) {
      if (end == start) return null;
      end = _cut(pieces, start, end, lastVisible);
    }
    if (opening.isEmpty && !pieces.getRange(start, end).any(_isVisible)) {
      return null;
    }
    parts.add(opening + escaped.sublist(start, end).join());
    opening = _endsLine(pieces[end - 1]) ? '' : continues;
    start = end;
  } while (start < pieces.length);
  return parts;
}

bool _isVisible(String piece) => _visible.hasMatch(piece);

bool _endsLine(String piece) => piece.codeUnits.last == 0x0A;

bool _isSpace(String piece) => piece.codeUnitAt(0) == 0x20;

/// Where to end a part that starts at [start] and has room up to [end],
/// before the end of [pieces]: somewhere after its first visible character,
/// when it has one, and at a line end only when a visible one follows, the
/// last being at [lastVisible], so that no part shows nothing.
int _cut(List<String> pieces, int start, int end, int lastVisible) {
  var shown = start;
  while (shown < end && !_isVisible(pieces[shown])) {
    shown++;
  }
  for (var at = end; at > shown; at--) {
    if (at <= lastVisible && _endsLine(pieces[at - 1])) return at;
  }
  for (var at = end; at > shown; at--) {
    final before = pieces[at - 1];
    if (_isSpace(pieces[at]) && !_isSpace(before) && !_endsLine(before)) {
      return at;
    }
  }
  var at = end;
  while (at > shown + 1 && _endsLine(pieces[at - 1])) {
    at--;
  }
  return at;
}
