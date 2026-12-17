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
  postEndpointCase(WantedPhrase('a post endpoint case')),
  webPostEndpoint(WantedPhrase('a post endpoint sent as web requests')),
  shapeThisDecodes(WantedPhrase('a shape this decodes')),
  pathWithNoQuery(
    WantedPhrase('a path with no query, other than the bare origin'),
  ),
  serverAssignedMessageId(WantedPhrase('a server-assigned message id')),
  sourceMessageId(WantedPhrase('a source message id')),
  actorId(WantedPhrase('an actor id')),
  addressInExternalSystem(WantedPhrase('an address in an external system')),
  grantToPostKey(WantedPhrase('a key of a grant to post')),
  postText(WantedPhrase('a post text, which is never blank')),
  oneOrMorePostTexts(WantedPhrase('a list of one or more post texts')),
  bodyFieldName(WantedPhrase('a body field name')),
  pinnedBodyFields(
    WantedPhrase(
      'pinned body fields: one or more to equal, and a text field not '
      'among them',
    ),
  ),
  account(WantedPhrase('an account')),
  receivedText(WantedPhrase('a string with no lone surrogate or noncharacter')),
  inputFieldId(WantedPhrase('an input field id')),
  grantToPost(WantedPhrase('a post that can be granted to its endpoint'));

  const WantedValue(this.phrase);

  /// What a refusal says the value should have been: `a body field name`.
  final WantedPhrase phrase;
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
