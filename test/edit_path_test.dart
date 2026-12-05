// An edit's path is built from the service's id, which is untrusted, so
// every id that could reach past one segment under the posted path is
// refused here rather than encoded.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show PathPrefix, WebPath;
import 'package:test/test.dart';

final _posted = WebPath.parse(
  '/amer/v3/conversations/19%3Aabc%40thread.v2/activities',
)!;

ServerAssignedMessageId _id(String s) => ServerAssignedMessageId.parse(s)!;

void main() {
  test('a Teams activity id edits that activity under the posted path', () {
    expect(
      editPath(_posted, _id('1794969959813'))?.value,
      '/amer/v3/conversations/19%3Aabc%40thread.v2/activities/1794969959813',
    );
  });

  test('letters, digits, _ and - make an edit, up to 256', () {
    expect(editPath(_posted, _id('aZ09_-')), isNotNull);
    expect(editPath(_posted, _id('a' * 256)), isNotNull);
  });

  test('is under the conversation the post was sent in', () {
    final conversation = PathPrefix.parse(
      '/amer/v3/conversations/19%3Aabc%40thread.v2/',
    )!;
    expect(
      conversation.covers(editPath(_posted, _id('1794969959813'))!),
      isTrue,
    );
  });

  group('no edit for an id outside the edit alphabet', () {
    for (final id in [
      'a/b',
      '../../x',
      '.',
      '..',
      'a..b',
      '1717.123',
      '%2e',
      'a%2Fb',
      'a?b',
      'a#b',
      r'a\b',
      'a;b',
      '1:abc',
      'a@b',
    ]) {
      test(id, () => expect(editPath(_posted, _id(id)), isNull));
    }
  });

  group('no edit when the posted path is not a collection', () {
    test('the bare origin', () {
      expect(editPath(WebPath.root, _id('1')), isNull);
    });
    test('a path ending in /', () {
      expect(editPath(WebPath.parse('/v3/activities/')!, _id('1')), isNull);
    });
    // A server that decodes before routing reads these as structure, so the
    // appended id would land after a separator, in a query or in a fragment.
    for (final posted in [
      '/v3/activities%2F',
      '/v3/activities%5C',
      '/v3/activities%3F',
      '/v3/activities%23',
      '/v3/a%2Fb/activities',
      '/v3/a%3Fb/activities',
      '/v3/a%23b/activities',
    ]) {
      test(
        'a path holding an escaped separator, query or fragment: $posted',
        () {
          expect(editPath(WebPath.parse(posted)!, _id('1')), isNull);
        },
      );
    }
    test('a path holding other escapes, such as a Teams conversation id', () {
      expect(editPath(_posted, _id('1')), isNotNull);
    });
    test('a path with a query', () {
      expect(editPath(WebPath.parse('/v3/activities?x=1')!, _id('1')), isNull);
    });
  });
}
