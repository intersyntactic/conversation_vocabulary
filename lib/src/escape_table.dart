/// How a platform's text field must escape a post's characters, and the
/// check that a drawn slot is exactly an escaped run of approved text.
library;

/// What each character of a post's text becomes in one kind of text slot,
/// such as Slack's `&` to `&amp;`, `<` to `&lt;` and `>` to `&gt;`. A
/// character the table doesn't list stays as it is, so the empty table
/// leaves text unchanged, as WhatsApp's `text.body` takes it. JSON's own
/// escaping is the wire's, never a table's.
final class EscapeTable {
  const EscapeTable._(this._replacements);

  /// The table that replaces each character, a Unicode scalar value, with
  /// its string; null when a key isn't exactly one character.
  static EscapeTable? of(Map<String, String> replacements) {
    final byRune = <int, String>{};
    for (final MapEntry(:key, :value) in replacements.entries) {
      final runes = key.runes;
      if (runes.length != 1) return null;
      byRune[runes.single] = value;
    }
    return EscapeTable._(Map.unmodifiable(byRune));
  }

  /// The table that changes nothing.
  static const none = EscapeTable._({});

  final Map<int, String> _replacements;

  /// Each listed character and what it becomes, ordered by character.
  Iterable<(String, String)> get replacements {
    final runes = _replacements.keys.toList()..sort();
    return [
      for (final rune in runes)
        (String.fromCharCode(rune), _replacements[rune]!), // a key just read
    ];
  }

  /// [text] escaped, and where each character of [text] starts in the
  /// result, with the result's length last: the only places an escaped run
  /// may start or end.
  EscapedText escape(String text) {
    final escaped = StringBuffer();
    final boundaries = <int>{};
    for (final rune in text.runes) {
      boundaries.add(escaped.length);
      escaped.write(_replacements[rune] ?? String.fromCharCode(rune));
    }
    boundaries.add(escaped.length);
    return EscapedText._(escaped.toString(), boundaries);
  }

  @override
  bool operator ==(Object other) =>
      other is EscapeTable &&
      other._replacements.length == _replacements.length &&
      _replacements.entries.every((e) => other._replacements[e.key] == e.value);

  @override
  int get hashCode => Object.hashAllUnordered(
    _replacements.entries.map((e) => Object.hash(e.key, e.value)),
  );
}

/// Approved text escaped by one [EscapeTable], with the places in it where
/// a character of the text begins or ends.
final class EscapedText {
  const EscapedText._(this._text, this._boundaries);

  final String _text;
  final Set<int> _boundaries;

  /// The whole text, escaped.
  String get text => _text;

  /// Whether [slot] is exactly the escaped form of a contiguous run of the
  /// text: it occurs here starting and ending where characters of the text
  /// begin or end, so it can never be part of one character's escape, such
  /// as `amp;` of `&amp;`. The empty slot is the empty run.
  bool holdsRun(String slot) {
    if (slot.isEmpty) return true;
    for (
      var at = _text.indexOf(slot);
      at >= 0;
      at = _text.indexOf(slot, at + 1)
    ) {
      if (_boundaries.contains(at) && _boundaries.contains(at + slot.length)) {
        return true;
      }
    }
    return false;
  }
}

/// [text] with each `\r\n` and lone `\r` read as `\n`, as a post's text is
/// compared with what was drawn from it. A drawing program cuts its runs
/// from this, so it and the check read line ends the same way.
String withLineFeeds(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
