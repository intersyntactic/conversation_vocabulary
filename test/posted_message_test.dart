// A posted message is named at the endpoint it was granted to.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

void main() {
  final posted = PostedMessage.answering(
    teamsEndpoint,
    ServerAssignedMessageId.parse('1:abc')!,
  );

  test('reads back as it was written', () {
    expect(
      decodePostedMessage(
        readUnder(ConsumerField.posted, encodePostedMessage(posted)),
      ),
      posted,
    );
  });

  test('an id that is not a server-assigned message id is refused', () {
    expect(
      () => decodePostedMessage(
        readUnder(ConsumerField.posted, {
          'to': encodePostEndpoint(teamsEndpoint),
          'id': 'has a space',
        }),
      ),
      refusedAs('`posted.id` is not a server-assigned message id'),
    );
  });

  test('a server-assigned id is 1 to 256 printable ASCII', () {
    expect(ServerAssignedMessageId.parse('1712345678.000100'), isNotNull);
    expect(ServerAssignedMessageId.parse(''), isNull);
    expect(ServerAssignedMessageId.parse('a' * 257), isNull);
    expect(ServerAssignedMessageId.parse('a\u202eb'), isNull);
  });
}
