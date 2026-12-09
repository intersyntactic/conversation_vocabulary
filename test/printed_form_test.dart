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
  final text = ReplyText.parse(_hostile)!;
  final key = GrantedReplyKey.parse(_keyHex)!;
  final send = SendToAddress.answering(
    RepliesThroughDriverToAddress(AddressInExternalSystem.parse('slack:C1')!),
    key,
    [text, ReplyText.parse('ok')!],
  )!;

  test('reply text prints its length in code points', () {
    expect(text.toString(), 'ReplyText(code points: 16)');
    expect(
      ReplyText.parse('\u{1f600}')!.toString(),
      'ReplyText(code points: 1)',
    );
  });

  test('a granted reply key prints itself: it can only be hex', () {
    expect(key.toString(), 'GrantedReplyKey($_keyHex)');
  });

  test('reply content prints its parts as reply text prints', () {
    expect(
      ReplyContent(text: text, footer: ReplyText.parse('1.4')).toString(),
      'ReplyContent(ReplyText(code points: 16), ReplyText(code points: 3))',
    );
  });

  test('a send prints its address, and its key and pieces as they print', () {
    expect(
      send.toString(),
      'SendToAddress(slack:C1, GrantedReplyKey($_keyHex), '
      '[ReplyText(code points: 16), ReplyText(code points: 2)])',
    );
  });

  test('every printed form is printable ASCII', () {
    for (final printed in [
      '$text',
      '$key',
      '${ReplyContent(text: text, footer: text)}',
      '$send',
    ]) {
      expect(printed, matches(_printableAscii));
    }
  });
}
