// A type holding text from outside prints its shape, never the text, so no
// log line that prints one can carry a control character, an escape
// sequence or a direction override.
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'shapes.dart';

const _hostile = 'hi\x1b[31m\u{202e}\n\x00forged';

final _printableAscii = RegExp(r'^[\x20-\x7e]*$');

void main() {
  final text = PostText.parse(_hostile)!;
  final hostileEndpoint = PostEndpoint.of(PlatformName.parse('slack')!, {
    PinName.parse('channel')!: _hostile,
    PinName.parse('thread_ts')!: _hostile,
  })!;
  final drawing = drawn([
    {'text': _hostile},
  ]);

  test('post text prints its length in code points', () {
    expect(text.toString(), 'PostText(code points: 16)');
    expect(PostText.parse('\u{1f600}')!.toString(), 'PostText(code points: 1)');
  });

  test('post content prints its parts as post text prints', () {
    expect(
      PostContent(text: text, footer: PostText.parse('1.4')).toString(),
      'PostContent(PostText(code points: 16), PostText(code points: 3))',
    );
  });

  test('an endpoint prints its pin names, never their values', () {
    expect(
      hostileEndpoint.toString(),
      'PostEndpoint(slack, channel, thread_ts)',
    );
  });

  test('every printed form is printable ASCII', () {
    for (final printed in [
      '$text',
      '${PostContent(text: text, footer: text)}',
      '$hostileEndpoint',
      '$drawing',
      '${drawing.contents.single}',
      '${card(why: _hostile, change: {'Text': _hostile})}',
      '${card(change: {'Text': _hostile}).change.single}',
      '${writeCard(cardShape, card(why: _hostile))}',
      '$slackShape',
    ]) {
      expect(printed, matches(_printableAscii));
    }
  });
}
