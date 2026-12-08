/// What makes two driver sends the same granted reply.
library;

/// Equal exactly when two sends carry the same granted reply, including
/// when the enforcer decides that reply again after a crash. A driver that
/// chooses its own message ids derives each from this key and the piece's
/// index, so sending the same reply again reuses them.
///
/// Opaque here. The enforcer sets it from the id of the proposal entry the
/// reply answers. Not from the decision's: a decision decided again after a
/// crash can be written with different content, and so a different id. Nor
/// from a row number, a sequence or anything random.
final class GrantedReplyKey {
  const GrantedReplyKey._(this.value);

  /// The key, as text.
  final String value;

  /// [s] as a key; null for an empty string or one with any whitespace.
  static GrantedReplyKey? parse(String s) =>
      _key.hasMatch(s) ? GrantedReplyKey._(s) : null;

  static final _key = RegExp(r'^\S+$');

  @override
  bool operator ==(Object other) =>
      other is GrantedReplyKey && other.value == value;

  @override
  int get hashCode => value.hashCode;

  /// How long the key is, never the key: any non-whitespace is allowed,
  /// so printing it could put a control character or a direction
  /// override in a log. Read [value] for the key itself.
  @override
  String toString() => 'GrantedReplyKey(code points: ${value.runes.length})';
}
