// Live text is one place holding the whole reply so far, empty or blank
// too, sent only to a pinned conversation.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_logbook_vocabulary/is_logbook_vocabulary.dart' show LiveText;
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

JsonObject? _show(String live, {PostEndpoint? to, LiveTextShape? shape}) =>
    (shape ?? liveShape).message(
      to: to ?? xflowEndpoint,
      trajectory: trajectory,
      live: LiveText.of(live)!,
    );

void main() {
  test('is the shape with the text in its place, line ends read as \\n', () {
    expect(_show('a & <b>\r\nc\rd')!.toJson(), {
      'kind': 'liveText',
      'text': 'a & <b>\nc\nd',
    });
  });

  test('may be empty or blank, which no post\'s text can be', () {
    for (final blank in ['', ' ', '\n\n', '\u200B']) {
      expect(PostText.parse(blank), isNull);
      expect(_show(blank)!.toJson()['text'], blank);
    }
  });

  test('of the greatest length still fits', () {
    expect(_show('x' * LiveText.maxBytes), isNotNull);
  });

  test('holding a noncharacter shows nothing until the caller replaces it', () {
    for (final bad in ['a\uFFFEb', 'a\uFDD0b', 'a\u{1FFFF}b']) {
      expect(_show(bad), isNull);
      expect(
        _show(replaceNonInterchangeCharacters(bad))!.toJson()['text'],
        'a\uFFFDb',
      );
    }
  });

  test('goes nowhere the shape does not admit', () {
    expect(_show('hi', to: slackEndpoint), isNull);
    expect(
      _show(
        'hi',
        to: PostEndpoint.of(liveShape.platform, {
          PinName.parse('conversation')!: '',
        }),
      ),
      isNull,
    );
  });

  test('its shape reads back, and is another shape than the post\'s', () {
    final back = PostShape.fromJson(liveShape.toJson());
    expect(back, isA<LiveTextShape>());
    expect(back.id, liveShape.id);
    expect(back.id, isNot(conversationShape.id));
  });

  group('its shape is refused', () {
    for (final (what, body) in [
      ('with no place', object({'kind': fixed('liveText')})),
      (
        'with two places',
        object({
          'text': place('text', takes: 'text'),
          'more': place('more', takes: 'text'),
        }),
      ),
      ('with a place that takes any JSON', object({'text': place('text')})),
      (
        'with a place that may be left out',
        object({'text': place('text', takes: 'text', mayBeLeftOut: true)}),
      ),
      (
        'with a part only the last message has',
        object({
          'text': place('text', takes: 'text'),
          'end': {'onLastMessageOnly': fixed(1)},
        }),
      ),
      (
        'with such a part deep inside',
        object({
          'text': place('text', takes: 'text'),
          'in': {
            'list': [
              object({
                'end': {'onLastMessageOnly': fixed(1)},
              }),
            ],
          },
        }),
      ),
    ]) {
      test(what, () {
        expect(
          () => liveTextShape(withBody(liveShapeJson(), body)),
          refusedAs(
            'the value is not the shape of live text, whose body has one '
            'place, which takes text, and no part that is sometimes left out',
          ),
        );
      });
    }

    test('when it is sent as web requests, each of which would post '
        'another message', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse(
            {...liveShapeJson(), 'webRequests': slackShapeJson()['webRequests']}
              ..remove('toConversation'),
          ),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });
}
