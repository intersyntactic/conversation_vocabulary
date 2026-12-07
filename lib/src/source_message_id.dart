/// A message's id in its source's own terms.
library;

/// A message's id in its source's own terms: a Teams activity id, a Slack
/// `ts`. This package doesn't read its parts; it only checks that it is
/// printable ASCII of a bounded length (see [parse]).
///
/// A module that must tell Teams' ids from Slack's wraps this on its own
/// side.
final class SourceMessageId {
  const SourceMessageId._(this.value);

  /// The id, as its source wrote it.
  final String value;

  /// [s] as a source message id, read back from text; null unless it is 1
  /// to 512 printable ASCII characters other than space. A sender chooses
  /// it, and it leaves this type three ways: through [toString], in the
  /// logbook's JSON, and through [value] to every consumer. Making
  /// [toString] hide it would close only the first, so the alphabet is
  /// checked here instead, and a control character, a bidirectional
  /// override or an escape sequence never gets in. 512 leaves room for a
  /// module that joins a long conversation id and a message id.
  ///
  /// Safe to print, not to put in a URL: it may hold `/`, `?`, `#` and `%`.
  static SourceMessageId? parse(String s) =>
      _alphabet.hasMatch(s) ? SourceMessageId._(s) : null;

  static final _alphabet = RegExp(r'^[\x21-\x7e]{1,512}$');

  @override
  bool operator ==(Object other) =>
      other is SourceMessageId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
