/// What a press on an approval card is recorded with in place of the secret
/// its button carried, on its own so code that must reach no decoder can
/// compare it.
library;

import 'package:is_content_id/is_content_id.dart' show Sha256Name;

/// The sha256 of an approval card secret's 32 bytes. A relay records this
/// and never the secret, so nobody who reads the press later, such as the
/// model, learns a value that approves.
///
/// Made from a secret by `ApprovalCardSecret.sha256`; [parse] is only for
/// reading one back off the wire. A secret's text looks the same, 64
/// lower-case hex characters, so [parse] can't tell the two apart.
final class ApprovalCardSecretSha256 extends Sha256Name {
  ApprovalCardSecretSha256._(super.digest);

  /// [s] as [Sha256Name.hex] wrote it; null unless it is 64 lower-case hex
  /// characters.
  static ApprovalCardSecretSha256? parse(String s) =>
      switch (Sha256Name.digestOfHex(s)) {
        final d? => ApprovalCardSecretSha256._(d),
        null => null,
      };
}
