/// The id of an input field on a message shown to a person.
library;

/// The id of an input field on a card or message the agent showed: a Teams
/// `Input.*` id, a Slack `action_id`. The card named it, and the person's
/// client sends it back beside what they typed.
final class InputFieldId {
  const InputFieldId._(this.value);

  /// The id, as the card named it.
  final String value;

  /// [s] as an input field id; null unless it is 1 to 255 printable ASCII
  /// characters other than space. Ids are names a card chose, so a control
  /// character, a bidirectional override or a character JSON can't hold
  /// never gets in, and a refused one is refused here, never later when
  /// it is written.
  static InputFieldId? parse(String s) =>
      _alphabet.hasMatch(s) ? InputFieldId._(s) : null;

  static final _alphabet = RegExp(r'^[\x21-\x7e]{1,255}$');

  @override
  bool operator ==(Object other) =>
      other is InputFieldId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
