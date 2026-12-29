// A shape names the driver that carries its messages, and either web
// requests or bodies to a pinned conversation.
import 'dart:convert';

import 'package:checked_json/checked_json.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart' show EntryId;
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

JsonObject _posted(String text) =>
    JsonObject.of({'kind': 'posted', 'text': text});

OrdinaryPostGrant _toConversation(String text) =>
    grantPost(conversationShape, xflowEndpoint, [
      {'text': text},
    ])!;

void main() {
  group('a shape names its driver', () {
    test('and reads back with it, for both kinds of delivery', () {
      for (final shape in [slackShape, conversationShape, cardShape]) {
        final back = PostShape.fromJson(
          JsonValue.parse(jsonDecode(jsonEncode(shape.toJson()))),
        );
        expect(back.toJson(), shape.toJson());
        expect(back.id, shape.id);
      }
      expect(slackShape.driver.name, 'web-driver');
      expect(conversationShape.driver.name, 'xflow-driver');
      expect(
        PostShape.fromJson(
          JsonValue.parse({...conversationShapeJson(), 'driver': 'other'}),
        ).id,
        isNot(conversationShape.id),
        reason: 'the driver is signed off with the shape',
      );
    });

    test('and is refused without one, or with one that is no name', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson()}..remove('driver')),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson(), 'driver': 'no spaces'}),
        ),
        refusedAs('`driver` is not a driver name'),
      );
    });

    test('a shape delivers one way: web requests or a pinned conversation, '
        'never both or neither', () {
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({
            ...slackShapeJson(),
            'toConversation': {'pinned': 'channel'},
          }),
        ),
        throwsA(isA<JsonFieldException>()),
      );
      expect(
        () => PostShape.fromJson(
          JsonValue.parse({...slackShapeJson()}..remove('webRequests')),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });

  group('bodies to a pinned conversation', () {
    test('the conversation pin is one the shape needs', () {
      expect(conversationShape.pinNames, {PinName.parse('conversation')!});
      expect(
        conversationShape.delivery,
        isA<BodiesToPinnedConversation>().having(
          (d) => d.conversation,
          'conversation',
          PinName.parse('conversation')!,
        ),
      );
    });

    test('are granted as the checked bodies for the pinned conversation, '
        'with no web request, to the shape\'s driver', () {
      final granted = _toConversation('all done');
      expect(granted.driver.name, 'xflow-driver');
      expect(
        granted.sending,
        isA<PostBodiesToConversation>()
            .having(
              (s) => s.conversation.value,
              'conversation',
              '7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
            )
            .having((s) => s.bodies, 'bodies', [_posted('all done')]),
      );
    });

    test('become the message named by the entry that allowed them, when '
        'the post is one body', () {
      final allow = EntryId.parse('e' * 64)!;
      final sending = _toConversation('all done').sending;
      expect(
        (sending as PostBodiesToConversation).postedAs(allow),
        PostedMessage.answering(
          xflowEndpoint,
          ServerAssignedMessageId.parse('e' * 64)!,
        ),
      );
      final two = grantPost(
        postShape(
          withBody(
            conversationShapeJson(),
            object({'text': place('text', takes: 'text')}),
          ),
        ),
        xflowEndpoint,
        [
          {'text': 'all'},
          {'text': 'done'},
        ],
      )!;
      expect(
        (two.sending as PostBodiesToConversation).postedAs(allow),
        isNull,
        reason: 'two messages can not share one name',
      );
    });

    test('read back as the grant they were', () {
      final granted = _toConversation('all done');
      final json = granted.toJson();
      final back = GrantToPost.fromJson(readUnder(ConsumerField.granted, json));
      expect(back.toJson(), json);
      expect(back.sending, isA<PostBodiesToConversation>());
    });
  });
}
