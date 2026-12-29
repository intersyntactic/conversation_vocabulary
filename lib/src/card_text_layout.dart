/// How one of a card's texts is written into a layout: escaped, given places
/// to wrap, and, where a platform's blocks are shorter than the text, cut
/// into parts.
library;

import 'package:checked_json/checked_json.dart' show isInterchangeText;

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

/// Places for an app to wrap a long run of characters: [put] goes in after
/// every [every] characters with no space or line end among them. Without
/// one, an app may cut the run off at the edge of a card and say nothing.
///
/// It never goes beside a character of a right-to-left script, since it would
/// break how Arabic letters join.
final class PlacesToWrap {
  const PlacesToWrap._(this.every, this.put);

  /// Null when [every] is below 1, or [put] is empty or text JSON can't
  /// carry. [put] is the shape's own, such as U+200B: a signer checks that it
  /// draws as nothing.
  static PlacesToWrap? of({required int every, required String put}) =>
      every < 1 || put.isEmpty || !isInterchangeText(put)
      ? null
      : PlacesToWrap._(every, put);

  final int every;
  final String put;
}

/// One uncut piece of a text: what it is, what is written for it, and what
/// goes [before] it unless it starts a block.
typedef _Piece = ({String text, String before, String written});

List<_Piece> _piecesOf(String text, EscapeTable table, PlacesToWrap? wrap) {
  final pieces = <_Piece>[];
  var unbroken = 0;
  for (final match in _uncut.allMatches(text)) {
    final piece = match[0]!; // the whole match
    if (piece.isEmpty) continue;
    final rightToLeft = piece.runes.any(isInRightToLeftBlock);
    if (_isSpace(piece)) unbroken = 0;
    final wraps = wrap != null && unbroken >= wrap.every && !rightToLeft;
    if (wraps) unbroken = 0;
    pieces.add((
      text: piece,
      before: wraps ? wrap.put : '',
      written: table.escape(piece),
    ));
    unbroken = _isSpace(piece) || _endsLine(piece) || rightToLeft
        ? 0
        : unbroken + 1;
  }
  return pieces;
}

/// The whole of [text], escaped by [table], with [wrap]'s places in it.
String wholeText(String text, EscapeTable table, PlacesToWrap? wrap) => [
  for (final piece in _piecesOf(text, table, wrap))
    piece.before + piece.written,
].join();

/// [text] in blocks of at most [maxLength] UTF-16 code units, each escaped by
/// [table], with [wrap]'s places in it. Joined in order, with [lineContinues]
/// taken from the start of each block that has it and the places to wrap
/// taken out, they are the whole text.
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
  PlacesToWrap? wrap,
}) {
  final pieces = _piecesOf(text, table, wrap);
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
