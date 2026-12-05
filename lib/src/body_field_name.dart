/// The name of a field in a reply's JSON body.
library;

/// A name a module gives a field of a reply's JSON body, such as Slack's
/// `channel` or `text`: a letter or `_`, then up to 63 letters, digits or
/// `_`. Narrower than JSON allows, so no name can hide a second meaning in
/// a dot, a look-alike letter or a control character.
final class BodyFieldName {
  const BodyFieldName._(this.value);

  /// The name, as the body writes it.
  final String value;

  /// [s] as a body field name; null unless it fits the alphabet.
  static BodyFieldName? parse(String s) =>
      _name.hasMatch(s) ? BodyFieldName._(s) : null;

  static final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');

  @override
  bool operator ==(Object other) =>
      other is BodyFieldName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
