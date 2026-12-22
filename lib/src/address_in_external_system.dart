/// Where something sits in an external system, and the mission it belongs to.
library;

import 'platform_name.dart';

/// An address in an external system: a Teams chat, channel or channel thread, a
/// Slack channel. Each one is kept under a trajectory, and one that others
/// sit inside, such as a channel, as a mission.
///
/// Written like an `ActorId`, a platform, a colon and the rest, such as
/// `teams:19:abc@thread.v2`, so two modules never name two addresses
/// alike. Code that decides by where an address came from compares
/// [platform] with a [PlatformName] it was given as data, and never reads
/// the text.
final class AddressInExternalSystem {
  const AddressInExternalSystem._(this.platform, this.value);

  /// The platform the address is on.
  final PlatformName platform;

  /// The whole address, platform included, as text.
  final String value;

  /// [s] as an address; null unless it is a [PlatformName], a colon, and
  /// the rest, with the rest printable ASCII and no spaces.
  static AddressInExternalSystem? parse(String s) {
    final match = _id.firstMatch(s);
    final platform = match == null ? null : PlatformName.parse(match[1]!);
    return platform == null ? null : AddressInExternalSystem._(platform, s);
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
