/// The one place this package builds a refusal, and every phrase it gives.
library;

import 'package:checked_json/checked_json.dart';

/// What a refused value should have been, said without the value.
///
/// A closed set, so a refusal's message holds only text written here and a
/// path checked_json built from the keys the code read and from positions:
/// a value a sender chose can be a token, and an exception's message
/// reaches logs with wider readers than the logbook.
enum WantedValue {
  replyEndpointCase('a reply endpoint case'),
  webReplyEndpoint('a reply endpoint sent as web requests'),
  shapeThisDecodes('a shape this decodes'),
  pathWithNoQuery('a path with no query, other than the bare origin'),
  serverAssignedMessageId('a server-assigned message id'),
  sourceMessageId('a source message id'),
  actorId('an actor id'),
  addressInExternalSystem('an address in an external system'),
  grantedReplyKey('a granted reply key'),
  replyText('a reply text, which is never blank'),
  oneOrMoreReplyTexts('a list of one or more reply texts'),
  bodyFieldName('a body field name'),
  pinnedBodyFields(
    'pinned body fields: one or more to equal, and a text field not '
    'among them',
  ),
  signIn('a sign-in'),
  grantedReply('a reply that can be granted to its endpoint');

  const WantedValue(this.phrase);

  /// What a refusal says the value should have been: `a body field name`.
  final String phrase;
}

/// Refuses the value at [where] as not [wanted].
Never refused(FieldPath where, WantedValue wanted) =>
    throw JsonFieldException.at(where, wanted.phrase);

/// [json] as a string read by [parse], or a refusal saying it should have
/// been [wanted].
T parsedOrRefused<T extends Object>(
  JsonValue json,
  T? Function(String) parse,
  WantedValue wanted,
) => json.asParsed(parse, wanted.phrase);
