// A pinned-body reply's body is built from its endpoint and the text alone:
// the pins, and the text under the one field the endpoint names. A web
// address endpoint admits what its prefix covers.
import 'dart:convert';

import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show AddressPrefix, Origin, PathPrefix, WebPath;
import 'package:test/test.dart';

final _slackOrigin = Origin.parse('https://slack.com')!;
final _teamsOrigin = Origin.parse('https://smba.trafficmanager.net')!;

BodyFieldName _name(String s) => BodyFieldName.parse(s)!;

final _text = _name('text');

final _slackThread = PinnedBodyFields.pinning({
  _name('channel'): 'C0123ABC',
  _name('thread_ts'): '1700000000.000100',
}, textField: _text)!;

final _whatsAppChat = PinnedBodyFields.pinningOnly({
  _name('messaging_product'): 'whatsapp',
  _name('recipient_type'): 'individual',
  _name('to'): '61400000000',
})!;

final _teams = RepliesUnderWebAddress(
  AddressPrefix.of(
    _teamsOrigin,
    PathPrefix.parse('/amer/v3/conversations/19:x/activities/')!,
  ),
);

WebPath _path(String s) => WebPath.parse(s)!;

void main() {
  test('a reply body is the pins and the text, and nothing else', () {
    expect(
      jsonEncode(_slackThread.replyBody(ReplyText.parse('hi')!)),
      '{"channel":"C0123ABC","thread_ts":"1700000000.000100","text":"hi"}',
    );
    final hostile = ReplyText.parse('","channel":"C0999XYZ')!;
    expect(
      _slackThread.replyBody(hostile)!.raw('channel'),
      'C0123ABC',
      reason: 'text is a string value, never a key or a pin',
    );
  });

  test('a pin is read by its typed name, and the pins as pairs', () {
    expect(_slackThread.pinned(_name('channel')), 'C0123ABC');
    expect(_slackThread.pinned(_name('text')), isNull);
    expect(_slackThread.pins.toSet(), {
      (_name('channel'), 'C0123ABC'),
      (_name('thread_ts'), '1700000000.000100'),
    });
  });

  test('a conversation pinned only has no reply body', () {
    expect(_whatsAppChat.textField, isNull);
    expect(_whatsAppChat.replyBody(ReplyText.parse('hi')!), isNull);
  });

  test('pinned fields need one pin, and never pin the text field', () {
    expect(PinnedBodyFields.pinning({}, textField: _text), isNull);
    expect(PinnedBodyFields.pinningOnly({}), isNull);
    expect(PinnedBodyFields.pinning({_text: 'C1'}, textField: _text), isNull);
    expect(
      PinnedBodyFields.pinning({
        _name('a'): '1',
        _name('b'): '2',
      }, textField: _text),
      PinnedBodyFields.pinning({
        _name('b'): '2',
        _name('a'): '1',
      }, textField: _text),
    );
    expect(
      PinnedBodyFields.pinning({_name('a'): '1'}, textField: _text),
      isNot(PinnedBodyFields.pinningOnly({_name('a'): '1'})),
    );
    expect(
      PinnedBodyFields.pinning({_name('a'): '1'}, textField: _text),
      isNot(PinnedBodyFields.pinning({_name('a'): '1'}, textField: _name('b'))),
    );
  });

  test('a body field name is a letter or _ then letters, digits or _', () {
    for (final s in ['channel', 'thread_ts', '_x', 'A1', 'a' * 64]) {
      expect(BodyFieldName.parse(s)?.value, s, reason: s);
    }
    for (final s in [
      '',
      '1a',
      'a.b',
      'a b',
      'a-b',
      'chаnnel', // Cyrillic а
      'a\u0000',
      'a' * 65,
    ]) {
      expect(BodyFieldName.parse(s), isNull, reason: s);
    }
  });

  test('a pinned endpoint is never at a path with a query, or at none', () {
    for (final path in ['/api/chat.postMessage?channel=C9', '']) {
      expect(
        RepliesWithPinnedBodyFields.at(
          origin: _slackOrigin,
          path: _path(path),
          pinned: _slackThread,
        ),
        isNull,
        reason: path,
      );
    }
  });

  test('a web address endpoint admits what its prefix covers', () {
    const under = '/amer/v3/conversations/19:x/activities/';
    expect(_teams.admitsAddress(_teamsOrigin, _path('${under}abc')), isTrue);
    for (final path in [
      '/amer/v3/conversations/19:x/activities',
      '/amer/v3/conversations/19:y/activities/abc',
      '/',
    ]) {
      expect(
        _teams.admitsAddress(_teamsOrigin, _path(path)),
        isFalse,
        reason: path,
      );
    }
    expect(_teams.admitsAddress(_slackOrigin, _path('${under}abc')), isFalse);
  });

  test('every web endpoint names the site its replies are sent to', () {
    final slack = RepliesWithPinnedBodyFields.at(
      origin: _slackOrigin,
      path: _path('/api/chat.postMessage'),
      pinned: _slackThread,
    )!;
    expect(<WebReplyEndpoint>[slack, _teams].map((e) => e.origin), [
      _slackOrigin,
      _teamsOrigin,
    ]);
  });
}
