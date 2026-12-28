/// The random values an approval card's buttons carry, so a press is
/// accepted only from someone who was sent the card.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_content_id/is_content_id.dart' show Sha256Name;
import 'package:is_content_id/is_content_id.dart' as content_id show sha256;

import 'approval_card_secret_sha256.dart';
import 'refused.dart';

/// A button an approval card has.
enum CardButton {
  approve('approve'),
  refuse('refuse');

  const CardButton(this.wire);

  /// The button as JSON writes it.
  final String wire;

  /// The button whose [wire] is [s]; null unless one is.
  static CardButton? parse(String s) {
    for (final button in values) {
      if (button.wire == s) return button;
    }
    return null;
  }
}

/// The 32 random bytes one button of one approval card carries, as 64
/// lower-case hex characters.
///
/// It stops someone who holds a stolen platform token but hasn't seen the
/// card from forging a press. It doesn't stop someone who holds a token and
/// can see the card, and alone it approves nothing: a press must still
/// arrive as a listed person's, on that card's message.
///
/// The model must never be shown it. [toString] doesn't print it, and a
/// relay records [sha256] instead. A platform's own history may return a
/// message with its buttons' data, so an agent must get no tool or rule
/// that returns raw messages from a conversation where cards are posted.
final class ApprovalCardSecret {
  const ApprovalCardSecret._(this.hex);

  /// [bytes], from a secure random source, as a secret; null unless they
  /// are 32 bytes.
  static ApprovalCardSecret? ofBytes(List<int> bytes) =>
      bytes.length != 32 || bytes.any((b) => b < 0 || b > 255)
      ? null
      : ApprovalCardSecret._(_hexOf(bytes));

  /// [s] as a secret read off a press; null unless it is 64 lower-case hex
  /// characters.
  static ApprovalCardSecret? parse(String s) =>
      Sha256Name.digestOfHex(s) == null ? null : ApprovalCardSecret._(s);

  final String hex;

  /// The sha256 of the 32 bytes, which a relay records.
  ApprovalCardSecretSha256 get sha256 => ApprovalCardSecretSha256.parse(
    _hexOf(content_id.sha256(Sha256Name.digestOfHex(hex)!)), // 64 hex
  )!; // a sha256 is 32 bytes

  @override
  bool operator ==(Object other) =>
      other is ApprovalCardSecret && other.hex == hex;

  @override
  int get hashCode => hex.hashCode;

  @override
  String toString() => 'ApprovalCardSecret(not shown)';
}

String _hexOf(List<int> bytes) =>
    [for (final b in bytes) b.toRadixString(16).padLeft(2, '0')].join();

/// One approval card's secrets, a different one for each button, so whoever
/// sees a refusal go by learns nothing that approves.
final class ApprovalCardSecrets {
  const ApprovalCardSecrets._(this.approve, this.refuse);

  /// Null when the two are the same.
  static ApprovalCardSecrets? of({
    required ApprovalCardSecret approve,
    required ApprovalCardSecret refuse,
  }) => approve == refuse ? null : ApprovalCardSecrets._(approve, refuse);

  /// [json] read back as [toJson] wrote it. A [JsonFieldException] naming
  /// the path to the fault, never a value, for anything it doesn't write.
  factory ApprovalCardSecrets.fromJson(JsonValue json) =>
      json.asObject().strictly((r) {
        ApprovalCardSecret at(JsonValue secret) => parsedOrRefused(
          secret,
          ApprovalCardSecret.parse,
          WantedValue.approvalCardSecret,
        );
        return ApprovalCardSecrets.of(
              approve: at(r.value('approve')),
              refuse: at(r.value('refuse')),
            ) ??
            refused(json.path, WantedValue.approvalCardSecrets);
      });

  final ApprovalCardSecret approve;
  final ApprovalCardSecret refuse;

  ApprovalCardSecret operator [](CardButton button) => switch (button) {
    CardButton.approve => approve,
    CardButton.refuse => refuse,
  };

  JsonObject toJson() =>
      JsonObject.of({'approve': approve.hex, 'refuse': refuse.hex});

  @override
  String toString() => 'ApprovalCardSecrets(not shown)';
}
