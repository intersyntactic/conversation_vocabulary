/// How one of a card's texts is written into a layout: escaped, given places
/// to wrap, and, where a platform's blocks are shorter than the text, cut
/// into parts.
library;

import 'escape_table.dart';
import 'stored_order.dart';

/// What starts a part that carries on a line the part before it broke.
/// Without it a cut would look like a line end, and a part could start with
/// a right-to-left letter, which turns the whole part around. A card's text
/// can't hold it: a `⟨` there is always shown as a mark.
const lineContinues = '⟨line continues⟩';

/// What is never cut: a hidden character's mark, a flag's two halves, or one
/// character, with up to 30 accents, vowel points, skin tones or direction
/// marks that belong to it, then up to 30 line ends, so none of them starts
/// a part. 30 is as many marks as Unicode expects on one character. Two SDKs
/// may differ on whether a new character is an accent, and then cut a text
/// in different places, each showing all of it.
final _uncut = RegExp(
  r'(?:(?:⟨[^⟩]*⟩|[\u{1F1E6}-\u{1F1FF}]{2}|[^\n])'
  r'[\p{M}\u{1F3FB}-\u{1F3FF}\u200E]{0,30})?\n{0,30}',
  unicode: true,
);

/// A character a person can see.
final _visible = RegExp(r'[^ \n\u200E]', unicode: true);

/// Where an app may wrap a long run of characters: U+200B, which Unicode has
/// for this and which draws as nothing. A card's text can't hold one of its
/// own, since a hidden character there is shown as a mark.
const placeToWrap = '\u200B';

/// One uncut piece of a text: what it is, what is written for it, and what
/// goes [before] it unless it starts a block.
typedef _Piece = ({String text, String before, String written});

/// [text]'s pieces, a [placeToWrap] before one that would make a run longer
/// than [wrapEvery] characters with nowhere to wrap. Every character counts,
/// an accent or sign on a letter too, since some take up room, and a mark
/// such as `⟨U+202E⟩` counts as the characters it is shown by.
///
/// Inside a word of right-to-left letters, whose shapes one might break, it
/// waits until the run would be twice that long, and then goes in all the
/// same: an app may cut a run off at the edge of a card and say nothing, so
/// no text may go on without one. One also goes after each space, since
/// Unicode's rules let no line end at a space beside a sign such as `(`.
List<_Piece> _piecesOf(String text, EscapeTable table, int? wrapEvery) {
  final pieces = <_Piece>[];
  var run = 0;
  var afterSpace = false;
  var inRightToLeftWord = false;
  for (final match in _uncut.allMatches(text)) {
    final piece = match[0]!; // the whole match
    if (piece.isEmpty) continue;
    final written = table.escape(piece);
    final endsRun = _wrapsAfter.hasMatch(written);
    final width = piece.runes
        .where((rune) => rune != 0x200E && (rune != 0x0A || !endsRun))
        .length;
    final rightToLeft = piece.runes.any(isInRightToLeftBlock);
    var wraps = false;
    if (wrapEvery != null && !_isSpace(piece)) {
      final most = inRightToLeftWord && rightToLeft ? 2 * wrapEvery : wrapEvery;
      wraps =
          run > 0 && run + width > most || afterSpace && !_endsLine(piece[0]);
    }
    if (wraps) run = 0;
    pieces.add((
      text: piece,
      before: wraps ? placeToWrap : '',
      written: written,
    ));
    // A space an escape table writes as one that never wraps ends no run.
    run = endsRun ? 0 : run + width;
    afterSpace = _isSpace(piece) && !_endsInAPlace.hasMatch(written);
    // A U+200E ends a word: `inStoredOrder` puts one after each.
    inRightToLeftWord = rightToLeft && !piece.endsWith('\u200E');
  }
  return pieces;
}

final _endsInAPlace = RegExp('$placeToWrap\u200E*\$');

/// Written text an app may end a line after.
final _wrapsAfter = RegExp('[ \n$placeToWrap]\u200E*\$');

/// The whole of [text], escaped by [table], with a [placeToWrap] in each run
/// longer than [wrapEvery] characters, when that isn't null.
String wholeText(String text, EscapeTable table, int? wrapEvery) => [
  for (final piece in _piecesOf(text, table, wrapEvery))
    piece.before + piece.written,
].join();

/// [text] in blocks of at most [maxLength] UTF-16 code units, each escaped by
/// [table], with a [placeToWrap] in each run longer than [wrapEvery]
/// characters. Joined in order, with [lineContinues] taken from the start of
/// each block that has it and the places to wrap taken out, they are the
/// whole text.
///
/// Null when [text] is empty, when a block would show nothing, as one of
/// thousands of blank lines would, or when [maxLength] is too short for a
/// character, what belongs to it, and the [lineContinues] before it.
///
/// Each block but the last ends at the last line end that fits and has
/// something to show after it. When none does, it ends before the last space
/// that fits, or else between two characters, and the next block starts with
/// [lineContinues]. The cut comes before the space, not after, since a space
/// at the end of a block can't be seen.
List<String>? textInBlocks(
  String text,
  EscapeTable table,
  int maxLength, {
  int? wrapEvery,
}) {
  final pieces = _piecesOf(text, table, wrapEvery);
  if (pieces.isEmpty) return null;
  final texts = [for (final piece in pieces) piece.text];
  final continues = table.escape(lineContinues);
  final lastVisible = texts.lastIndexWhere(_isVisible);
  final blocks = <String>[];
  var start = 0;
  var opening = '';
  String from(int at) =>
      at == start ? pieces[at].written : pieces[at].before + pieces[at].written;
  do {
    var length = opening.length;
    var end = start;
    while (end < pieces.length && length + from(end).length <= maxLength) {
      length += from(end).length;
      end++;
    }
    if (end < pieces.length) {
      if (end == start) return null;
      end = _cut(texts, start, end, lastVisible);
    }
    if (opening.isEmpty && !texts.getRange(start, end).any(_isVisible)) {
      return null;
    }
    blocks.add(
      opening + [for (var at = start; at < end; at++) from(at)].join(),
    );
    opening = _endsLine(texts[end - 1]) ? '' : continues;
    start = end;
  } while (start < pieces.length);
  return blocks;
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
