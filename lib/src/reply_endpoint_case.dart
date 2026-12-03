/// Which way a reply is kept to its conversation, as the `case` field that
/// both a reply endpoint's and a posted message's JSON name it by.
library;

enum ReplyEndpointCase {
  /// The conversation is in the web address a reply is sent to.
  underWebAddress('under-web-address'),

  /// The conversation is in fields the reply's body must carry.
  withPinnedBodyFields('with-pinned-body-fields'),

  /// The conversation is the address a driver sends the reply to.
  throughDriverToAddress('through-driver-to-address');

  const ReplyEndpointCase(this.wire);

  /// The case as its JSON's `case` field writes it.
  final String wire;

  /// The case whose [wire] is [json]; null unless one is.
  static ReplyEndpointCase? parse(Object? json) {
    for (final kind in values) {
      if (kind.wire == json) return kind;
    }
    return null;
  }
}
