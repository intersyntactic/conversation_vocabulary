/// The id a service gave a message posted to it, on its own so code that
/// must reach no decoder can compare a message's id.
library;

/// The id a server gave a message posted to it, such as the `id` in Teams'
/// Bot Connector's `{"id": "..."}` response. Its form is not documented as
/// a fixed pattern, so any printable ASCII with no space, 1 to 256
/// characters, is one: no control character or text direction override
/// can reach a log line that prints it, and none is stored at any length.
final class ServerAssignedMessageId {
  const ServerAssignedMessageId._(this.value);

  /// The id, as the server wrote it.
  final String value;

  /// [s] as a message id; null unless it is 1 to 256 characters from `!`
  /// to `~`.
  static ServerAssignedMessageId? parse(String s) =>
      _id.hasMatch(s) ? ServerAssignedMessageId._(s) : null;

  static final _id = RegExp(r'^[\x21-\x7e]{1,256}$');

  @override
  bool operator ==(Object other) =>
      other is ServerAssignedMessageId && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
