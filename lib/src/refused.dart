/// The one place this package builds a [FormatException], and every reason
/// it gives.
library;

/// What was wrong with a refused field, said without the field's value.
///
/// A closed set, so a refusal's message holds only text written here: a key
/// or value a sender chose can be a token, and an exception's message
/// reaches logs with wider readers than the logbook.
enum RefusalReason {
  notAnObject('not an object'),
  notJsonWithinLimits('not JSON values within the nesting limit'),
  keyNotExpected('carries a key not expected here'),
  unknownCase('not a case this decodes'),
  unknownShape('not a shape this decodes'),
  notAWebPath('not a web path'),
  hasQueryOrIsEmpty('has a query or is empty'),
  notAMessageId('not a message id'),
  notAnAddressInExternalSystem('not an address in an external system'),
  notAGrantedReplyKey('not a granted reply key'),
  notASlackChannelId('not a Slack channel id'),
  notASlackThreadTimestamp('not a Slack thread timestamp'),
  notASlackMessageTimestamp('not a Slack message timestamp'),
  notAReplyText('not a reply text, which is never blank'),
  notOneOrMoreReplyTexts('not a list of one or more reply texts'),
  holdsAValueNotAString('holds a value that is not a string'),
  bothMustBeAbsentAndOnlyOtherFields(
    'has both `mustBeAbsent` and `onlyOtherFields`',
  ),
  noValidPinnedFields(
    'no fields to equal, a field with no name, or one both pinned and '
    'named again',
  ),
  notAListOfNames('not a list of names'),
  namesRepeatedOrNotSorted('names repeated or not sorted');

  const RefusalReason(this.text);

  /// The reason as a refusal's message says it.
  final String text;
}

/// Refuses [field] for [why]. Every decode refusal goes through here, and it
/// is never given the refused value. [field] is built only from this
/// package's own names and list positions, or a caller's field name.
Never refused(String field, RefusalReason why) =>
    throw FormatException('$field: ${why.text}');
