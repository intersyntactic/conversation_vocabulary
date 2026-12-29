/// How a card's or a notice's text must be escaped.
library;

/// What each character of a card's or a notice's text becomes in one place,
/// such as Slack's `&` to `&amp;`, `<` to `&lt;` and `>` to `&gt;`. A
/// character the table doesn't list stays as it is, so the empty table
/// leaves text unchanged. JSON's own escaping is the wire's, never a
/// table's.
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

  /// [text] with each character replaced by what this table says.
  String escape(String text) => [
    for (final rune in text.runes)
      _replacements[rune] ?? String.fromCharCode(rune),
  ].join();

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

/// [text] with each `\r\n` and lone `\r` as `\n`, as a card's texts are
/// compared with what was drawn from them.
String withLineFeeds(String text) =>
    text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
