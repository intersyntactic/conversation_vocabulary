/// A message's id in its source's own terms.
library;

/// A message's id in its source's own terms: a Teams activity id, a Slack
/// `ts`. Opaque here: this package can't say what either source's ids look
/// like, only that a message carries one rather than a bare [String].
///
/// A module that must tell Teams' ids from Slack's wraps this on its own
/// side.
final class SourceMessageId {
  const SourceMessageId._(this.value);

  /// The id, as its source wrote it.
  final String value;

  /// [s] as a source message id, read back from text; null unless it is 1
  /// to 512 printable ASCII characters other than space. A sender chooses
  /// it and [toString] prints it, so a control character, a bidirectional
  /// override or an escape sequence never gets in. 512 leaves room for a
  /// module that joins a long conversation id and a message id.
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
