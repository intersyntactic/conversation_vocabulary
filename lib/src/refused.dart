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
  shapeThisDecodes(WantedPhrase('a shape this decodes')),
  serverAssignedMessageId(WantedPhrase('a server-assigned message id')),
  sourceMessageId(WantedPhrase('a source message id')),
  actorId(WantedPhrase('an actor id')),
  addressInExternalSystem(WantedPhrase('an address in an external system')),
  postText(WantedPhrase('a post text, which is never blank')),
  account(WantedPhrase('an account')),
  receivedText(WantedPhrase('a string with no lone surrogate or noncharacter')),
  inputFieldId(WantedPhrase('an input field id')),
  pinName(WantedPhrase('a pin name')),
  oneOrMorePins(WantedPhrase('one or more pins')),
  platformName(WantedPhrase('a platform name')),
  templateName(WantedPhrase('a template name')),
  escapeTableName(WantedPhrase('an escape table name')),
  escapeTable(WantedPhrase('an escape table, each key exactly one character')),
  addressPrefix(
    WantedPhrase('an address prefix: an origin, then a path ending in /'),
  ),
  httpsAddressPrefix(WantedPhrase('an https address prefix')),
  httpsAddressPrefixes(WantedPhrase('one or more https address prefixes')),
  pathSegment(WantedPhrase('a path segment, which is never empty')),
  pinnedSegmentValues(
    WantedPhrase('one or more different path segments, none empty'),
  ),
  bodyNode(WantedPhrase('a body node: an object with one known field')),
  listNode(WantedPhrase('a list node: one or more templates, 0 <= min <= max')),
  approvalCardSecret(
    WantedPhrase('a card button value: 64 lower-case hex characters'),
  ),
  approvalCardSecrets(
    WantedPhrase('two different card button values, one for each button'),
  ),
  cardButton(WantedPhrase('a card button: approve or refuse')),
  shownText(
    WantedPhrase('a card text with every hidden character shown as a mark'),
  ),
  shownTextInOrder(
    WantedPhrase(
      'a card text with every hidden character shown as a mark and its '
      'right-to-left words kept in order',
    ),
  ),
  listInOrderNode(WantedPhrase('a list of one or more template names')),
  textNode(WantedPhrase('a text node with a maxLength of 1 or more')),
  postShape(
    WantedPhrase(
      'a post shape that pins something, whose every name resolves, with '
      'no loop of bare template names, a maxRequestsPerPost of 1 or more, '
      "and slots of a post's text or a card's, a card being one "
      'body that always shows whatItDoes and change and carries each '
      'button\'s value exactly once',
    ),
  ),
  trajectoryId(WantedPhrase('a trajectory id')),
  entryId(WantedPhrase('an entry id')),
  oneOrMoreBodies(WantedPhrase('a list of one or more bodies')),
  streamPosition(WantedPhrase('a stream position with a seq of 0 or more')),
  whyNotDrawn(WantedPhrase('a reason a post was not drawn')),
  driverName(WantedPhrase('a driver name')),
  textSource(WantedPhrase('a text source: post, why, whatItDoes or change')),
  footerJoin(
    WantedPhrase('a footer join: text, never empty, with no carriage return'),
  ),
  liveText(WantedPhrase('a live text: at most 65536 bytes, no lone surrogate')),
  replacedLiveTexts(
    WantedPhrase(
      'one or more replaced live texts, none empty, at most 128 KiB together',
    ),
  ),
  grantToPost(WantedPhrase('a drawn post that fits its shape and content'));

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
