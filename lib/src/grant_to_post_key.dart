/// What makes two driver sends the same granted post.
library;

/// Equal exactly when two sends carry the same granted post, including
/// when the enforcer decides that post again after a crash. A driver that
/// chooses its own message ids derives each from this key and the piece's
/// index, so sending the same post again reuses them.
///
/// The enforcer sets it from the id of the proposal entry the post
/// answers: a sha256, written as 64 lower-case hex digits. Not from the
/// decision's: a decision decided again after a crash can be written with
/// different content, and so a different id. Nor from a row number, a
/// sequence or anything random.
final class GrantToPostKey {
  const GrantToPostKey._(this.value);

  /// The key, as 64 lower-case hex digits.
  final String value;

  /// [s] as a key; null unless it is exactly 64 lower-case hex digits.
  static GrantToPostKey? parse(String s) =>
      _key.hasMatch(s) ? GrantToPostKey._(s) : null;

  static final _key = RegExp(r'^[0-9a-f]{64}$');

  @override
  bool operator ==(Object other) =>
      other is GrantToPostKey && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'GrantToPostKey($value)';
}
