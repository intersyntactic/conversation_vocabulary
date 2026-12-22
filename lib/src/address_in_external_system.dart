/// Where something sits in an external system, and the mission it belongs to.
library;

/// Where an address was reached: a system, and for one reached more than
/// one way, which way. Each holds the [prefix] its addresses are written
/// with.
enum AddressSource {
  /// Microsoft Teams, through its Bot Connector.
  teams('teams'),

  /// Slack.
  slack('slack'),

  /// WhatsApp, through its Cloud API as a business number.
  whatsapp('whatsapp'),

  /// WhatsApp, through a linked device: the same system as [whatsapp],
  /// reached another way, so whoever decides how a post may go can tell
  /// the two apart.
  whatsappLinked('whatsapp-linked'),

  /// GitHub, such as an issue or pull request's thread.
  github('github'),

  /// xflow, an iPad reading app whose answers stream into its margin,
  /// through xflow's own server.
  xflow('xflow');

  const AddressSource(this.prefix);

  /// What an address from this source starts with, before its colon.
  final String prefix;

  /// The source whose [prefix] is [s]; null unless one is.
  static AddressSource? parse(String s) {
    for (final source in values) {
      if (source.prefix == s) return source;
    }
    return null;
  }
}

/// An address in an external system: a Teams chat, channel or channel thread, a
/// Slack channel. Each one is kept under a trajectory, and one that others
/// sit inside, such as a channel, as a mission.
///
/// Written like an `ActorId`, a source, a colon and the rest, such as
/// `teams:19:abc@thread.v2`, so two modules never name two addresses
/// alike. The source is one of [AddressSource]'s, so code that decides by
/// where an address came from switches on [source] and never reads the
/// text.
final class AddressInExternalSystem {
  const AddressInExternalSystem._(this.source, this.value);

  /// Where the address was reached.
  final AddressSource source;

  /// The whole address, source included, as text.
  final String value;

  /// [s] as an address; null unless it is an [AddressSource]'s prefix, a
  /// colon, and the rest, with the rest printable ASCII and no spaces.
  static AddressInExternalSystem? parse(String s) {
    final match = _id.firstMatch(s);
    final source = match == null ? null : AddressSource.parse(match[1]!);
    return source == null ? null : AddressInExternalSystem._(source, s);
  }

  static final _id = RegExp(r'^([a-z][a-z0-9-]*):[\x21-\x7e]+$');

  @override
  bool operator ==(Object other) =>
      other is AddressInExternalSystem && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}

/// The address of the mission [address] belongs to: [containingAddress],
/// the address it sits inside, such as a thread's channel; or [address]
/// itself when it sits inside none, as a chat with no threads does.
///
/// Whatever groups addresses into missions reads it here, so no two
/// sides can disagree. Both parameters are named because they share a
/// type, and swapped they would still compile.
AddressInExternalSystem missionAddress({
  required AddressInExternalSystem address,
  required AddressInExternalSystem? containingAddress,
}) => containingAddress ?? address;
