/// What makes two driver sends the same granted reply.
library;

/// Equal exactly when two sends carry the same granted reply, including
/// when the enforcer decides that reply again after a crash. A driver that
/// chooses its own message ids derives each from this key and the piece's
/// index, so sending the same reply again reuses them.
///
/// Opaque here. The enforcer sets it from the grant entry's content hash,
/// never from a row number, a sequence or anything random, since a second
/// decision would give those a new value.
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

  @override
  String toString() => value;
}
