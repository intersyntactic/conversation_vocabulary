/// Which way a post is kept to its conversation, as the `case` field that
/// both a post endpoint's and a posted message's JSON name it by.
library;

enum PostEndpointCase {
  /// The conversation is in the web address a post is sent to.
  underWebAddress('under-web-address'),

  /// The conversation is in fields the post's body must carry.
  withPinnedBodyFields('with-pinned-body-fields'),

  /// The conversation is the address a driver sends the post to.
  throughDriverToAddress('through-driver-to-address');

  const PostEndpointCase(this.wire);

  /// The case as its JSON's `case` field writes it.
  final String wire;

  /// The case whose [wire] is [s]; null unless one is.
  static PostEndpointCase? parse(String s) {
    for (final kind in values) {
      if (kind.wire == s) return kind;
    }
    return null;
  }
}
