/// The names a post shape gives its parts: the values a conversation pins,
/// the places a connector fills, and a card's templates and escape tables.
library;

/// A letter or `_`, then up to 63 letters, digits or `_`: narrower than
/// JSON allows, so no name can hide a second meaning in a dot, a look-alike
/// letter or a control character.
final _name = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,63}$');

/// The name of a value a conversation pins, such as Slack's `channel` or
/// Teams' `serviceUrl`: the relay vouches each one, and a post shape says
/// where in a post's address or body it goes.
final class PinName implements Comparable<PinName> {
  const PinName._(this.value);

  /// [s] as a pin name; null unless it fits the alphabet.
  static PinName? parse(String s) => _name.hasMatch(s) ? PinName._(s) : null;

  final String value;

  @override
  int compareTo(PinName other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is PinName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The name of a place a connector's contents go in, such as `blocks`.
final class PlaceName implements Comparable<PlaceName> {
  const PlaceName._(this.value);

  /// [s] as a place name; null unless it fits the alphabet.
  static PlaceName? parse(String s) =>
      _name.hasMatch(s) ? PlaceName._(s) : null;

  final String value;

  @override
  int compareTo(PlaceName other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) => other is PlaceName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The name of one of an approval card shape's templates.
final class TemplateName implements Comparable<TemplateName> {
  const TemplateName._(this.value);

  /// [s] as a template name; null unless it fits the alphabet.
  static TemplateName? parse(String s) =>
      _name.hasMatch(s) ? TemplateName._(s) : null;

  final String value;

  @override
  int compareTo(TemplateName other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) =>
      other is TemplateName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The name of one of an approval card shape's escape tables.
final class EscapeTableName implements Comparable<EscapeTableName> {
  const EscapeTableName._(this.value);

  /// [s] as an escape table name; null unless it fits the alphabet.
  static EscapeTableName? parse(String s) =>
      _name.hasMatch(s) ? EscapeTableName._(s) : null;

  final String value;

  @override
  int compareTo(EscapeTableName other) => value.compareTo(other.value);

  @override
  bool operator ==(Object other) =>
      other is EscapeTableName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
