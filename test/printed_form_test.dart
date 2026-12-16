// A type holding text from outside prints its shape, never the text, so no
// log line that prints one can carry a control character, an escape
// sequence or a direction override.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

const _keyHex =
    '9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08';

const _hostile = 'hi\x1b[31m\u{202e}\n\x00forged';

final _printableAscii = RegExp(r'^[\x20-\x7e]*$');

void main() {
  final text = PostText.parse(_hostile)!;
  final key = GrantToPostKey.parse(_keyHex)!;
  final send = SendToAddress.answering(
    PostsThroughDriverToAddress(AddressInExternalSystem.parse('slack:C1')!),
    key,
    [text, PostText.parse('ok')!],
  )!;

  test('post text prints its length in code points', () {
    expect(text.toString(), 'PostText(code points: 16)');
    expect(PostText.parse('\u{1f600}')!.toString(), 'PostText(code points: 1)');
  });

  test('a key of a grant to post prints itself: it can only be hex', () {
    expect(key.toString(), 'GrantToPostKey($_keyHex)');
  });

  test('post content prints its parts as post text prints', () {
    expect(
      PostContent(text: text, footer: PostText.parse('1.4')).toString(),
      'PostContent(PostText(code points: 16), PostText(code points: 3))',
    );
  });

  test('a send prints its address, and its key and pieces as they print', () {
    expect(
      send.toString(),
      'SendToAddress(slack:C1, GrantToPostKey($_keyHex), '
      '[PostText(code points: 16), PostText(code points: 2)])',
    );
  });

  test('every printed form is printable ASCII', () {
    for (final printed in [
      '$text',
      '$key',
      '${PostContent(text: text, footer: text)}',
      '$send',
    ]) {
      expect(printed, matches(_printableAscii));
    }
  });
}
