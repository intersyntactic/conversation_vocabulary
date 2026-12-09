/// What makes two driver sends the same granted reply.
library;

/// Equal exactly when two sends carry the same granted reply, including
/// when the enforcer decides that reply again after a crash. A driver that
/// chooses its own message ids derives each from this key and the piece's
/// index, so sending the same reply again reuses them.
///
/// The enforcer sets it from the id of the proposal entry the reply
/// answers: a sha256, written as 64 lower-case hex digits. Not from the
/// decision's: a decision decided again after a crash can be written with
/// different content, and so a different id. Nor from a row number, a
/// sequence or anything random.
final class GrantedReplyKey {
  const GrantedReplyKey._(this.value);

  /// The key, as 64 lower-case hex digits.
  final String value;

  /// [s] as a key; null unless it is exactly 64 lower-case hex digits.
  static GrantedReplyKey? parse(String s) =>
      _key.hasMatch(s) ? GrantedReplyKey._(s) : null;

  static final _key = RegExp(r'^[0-9a-f]{64}$');

  @override
  bool operator ==(Object other) =>
      other is GrantedReplyKey && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'GrantedReplyKey($value)';
}
