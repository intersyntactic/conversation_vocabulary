/// The name of an outside platform, as data.
library;

/// The name of an outside platform a conversation lives on, such as
/// `slack`, `teams` or `whatsapp-linked`: lowercase letters and digits, in
/// words joined by single hyphens, at most 32 characters.
///
/// An open set: no platform is named in code, so a program that reads one
/// knows nothing about any platform when it is compiled. A name comes from
/// a relay's vouched address or endpoint, or from a signed-off post shape,
/// and two are compared by equality alone.
final class PlatformName {
  const PlatformName._(this.value);

  /// [s] as a platform name; null unless it fits the alphabet.
  static PlatformName? parse(String s) =>
      s.length <= 32 && _name.hasMatch(s) ? PlatformName._(s) : null;

  static final _name = RegExp(r'^[a-z][a-z0-9]*(-[a-z0-9]+)*$');

  /// The name, as an address and a shape write it.
  final String value;

  @override
  bool operator ==(Object other) =>
      other is PlatformName && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
