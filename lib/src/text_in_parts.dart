/// A card's text cut into parts, for a platform whose blocks are shorter
/// than the text.
library;

import 'escape_table.dart';

/// What starts a part that carries on a line the part before it broke.
/// Without it a cut would look like a line end, and a part could start with
/// a right-to-left letter, which turns the whole part around. A card's text
/// can't hold it: a `⟨` there is always shown as a mark.
const lineContinues = '⟨line continues⟩';

/// A mark for a hidden character, which is never cut, or one character.
final _uncut = RegExp(r'⟨[^⟩]*⟩|[^]', unicode: true);

/// [text], one of a card's as `textSlotSources` gives it, in parts of at
/// most [maxLength] UTF-16 code units once escaped by [table], each escaped.
/// Joined in order, with [lineContinues] taken from the start of each part
/// that has it, they are the whole text. Null when [text] is empty, or [maxLength] is too short
/// for a character and the [lineContinues] before it.
///
/// Each part but the last ends at the last line end that fits. When none
/// does, it ends before the last space that fits, or else between two
/// characters, and the next part starts with [lineContinues]. The cut comes
/// before the space, not after, since a space at the end of a block can't
/// be seen.
///
/// `GrantToPost.of` takes these parts and no others, so a drawing program
/// draws them with this.
List<String>? textInParts(String text, EscapeTable table, int maxLength) {
  final pieces = [for (final match in _uncut.allMatches(text)) match[0]!];
  if (pieces.isEmpty) return null;
  final escaped = [for (final piece in pieces) table.escape(piece).text];
  final continues = table.escape(lineContinues).text;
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
      end = _cut(pieces, start, end);
    }
    parts.add(opening + escaped.sublist(start, end).join());
    opening = _endsLine(pieces[end - 1]) ? '' : continues;
    start = end;
  } while (start < pieces.length);
  return parts;
}

bool _endsLine(String piece) => piece.codeUnitAt(0) == 0x0A;

bool _isSpace(String piece) => piece.codeUnitAt(0) == 0x20;

/// Where to end a part that starts at [start] and has room up to [end],
/// before the end of [pieces].
int _cut(List<String> pieces, int start, int end) {
  for (var at = end; at > start; at--) {
    if (_endsLine(pieces[at - 1])) return at;
  }
  for (var at = end; at > start; at--) {
    if (_isSpace(pieces[at]) && !_isSpace(pieces[at - 1])) {
      return at;
    }
  }
  return end;
}
