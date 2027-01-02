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
  webRequests(
    WantedPhrase('an address whose fixed segments hold text JSON can carry'),
  ),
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
  trajectoryId(WantedPhrase('a trajectory id')),
  entryId(WantedPhrase('an entry id')),
  driverName(WantedPhrase('a driver name')),
  liveText(WantedPhrase('a live text: at most 65536 bytes, no lone surrogate')),
  replacedLiveTexts(
    WantedPhrase(
      'one or more replaced live texts, none empty, at most 128 KiB together',
    ),
  ),
  ordinaryPostShape(
    WantedPhrase(
      'the shape of a post, which pins something, has one or more places, '
      'each named once, and a maxRequestsPerPost of 1 or more',
    ),
  ),
  approvalCardShape(
    WantedPhrase(
      'the shape of an approval card, which pins something, names only the '
      'escape tables it gives, none of which hides a character, shows the reason at most once, and each field '
      "of whatItDoes and of change once with its label and value, and has each "
      "button's value once",
    ),
  ),
  answeredCardShape(
    WantedPhrase(
      'the shape of an answered card, which pins something and nothing it '
      'says it has no use for, goes by web request, names the message it changes, says the result once with room for a name of 64 characters, and shows '
      'the rest as an approval card does',
    ),
  ),
  pinsNotUsed(WantedPhrase('one or more different pin names')),
  cardResult(
    WantedPhrase('how a card ended: approvedBy, refusedBy or timedOut'),
  ),
  cardPersonName(
    WantedPhrase('a name on one line with every hidden character shown'),
  ),
  answeredCardGrant(
    WantedPhrase(
      'an answered card its shape has room for, on a message its shape can '
      'change',
    ),
  ),
  methodOfRequest(WantedPhrase('a method: put or patch')),
  cardLabel(
    WantedPhrase('a card label: 1 to 24 Latin letters and single spaces'),
  ),
  oneOrMoreCardFields(WantedPhrase('a list of one or more card fields')),
  cardFields(WantedPhrase("a card's fields: whatItDoes or change")),
  listOfAtMost(
    WantedPhrase('a list whose most is no less than the entries it names'),
  ),
  cardTextStyle(
    WantedPhrase(
      'a text style with a maxLength and any wrapEvery of 1 or more',
    ),
  ),
  approvalCardGrant(
    WantedPhrase(
      'an approval card its shape has room for, to an endpoint its shape '
      'admits',
    ),
  ),
  liveTextShape(
    WantedPhrase(
      'the shape of live text, whose body has one place, which takes text, '
      'and no part that is sometimes left out',
    ),
  ),
  noticeShape(
    WantedPhrase(
      'the shape of a notice, which pins something, says its sentence exactly '
      'once and whether the turn ends at most once',
    ),
  ),
  sentencePart(
    WantedPhrase("a notice's sentence with a maxLength of 1 or more"),
  ),
  whetherTurnEnds(
    WantedPhrase('two different values, one for a turn that ends'),
  ),
  noticeGrant(
    WantedPhrase(
      'a notice its shape has room for, to an endpoint its shape admits',
    ),
  ),
  shapeAGrantGoesUnder(WantedPhrase('the shape of a post, a card or a notice')),
  messageBody(WantedPhrase('a message body, which is an object')),
  messagePart(
    WantedPhrase('a part of a message: an object with one known field'),
  ),
  partAlwaysThere(WantedPhrase('a part that is in every message')),
  placeName(WantedPhrase('a place name')),
  placeTakes(WantedPhrase('what a place takes: json or text')),
  oneOrMoreMessages(WantedPhrase('a list of one or more messages')),
  whyNotDrawn(
    WantedPhrase(
      'a reason nothing was drawn: tooManyMessages of 2 or more, tooLong '
      'with a length over its most, drawingTookTooLong with a limit of 1 or '
      'more, or unknownShape',
    ),
  ),
  ordinaryPostGrant(
    WantedPhrase('a post whose contents fill the places its shape has'),
  );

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
