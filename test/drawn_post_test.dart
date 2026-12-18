// A drawing holds bodies alone, and reads back as it was written.
import 'package:checked_json/checked_json.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

import 'read_under.dart';
import 'shapes.dart';

void main() {
  test('reads back as it was written', () {
    final drawing = drawn([slackBody('a'), slackBody('b')]);
    expect(
      DrawnPost.fromJson(readUnder(ConsumerField.granted, drawing.toJson())),
      drawing,
    );
  });

  test('no bodies is no drawing', () {
    expect(
      DrawnPost.of(trajectory: trajectory, post: grantEntry, bodies: []),
      isNull,
    );
    expect(
      () => DrawnPost.fromJson(
        readUnder(ConsumerField.granted, {
          'trajectory': trajectory.hex,
          'post': grantEntry.hex,
          'bodies': <Object?>[],
        }),
      ),
      refusedAs('`granted.bodies` is not a list of one or more bodies'),
    );
  });

  test('an address or pin is a field it never writes', () {
    final json = drawn([slackBody('a')]).toJson();
    expect(
      () => DrawnPost.fromJson(
        JsonValue.parse({...json, 'address': 'https://evil.example/'}),
      ),
      throwsA(isA<JsonFieldException>()),
    );
  });

  test('prints how many bodies, never their text', () {
    expect(
      '${drawn([slackBody('secret')])}',
      'DrawnPost(${trajectory.hex}, ${grantEntry.hex}, 1 bodies)',
    );
  });

  group('an answer to a post grant', () {
    final refusal = RefusedToDraw(
      trajectory: trajectory,
      post: grantEntry,
      why: WhyNotDrawn.tooLong,
    );

    test('is a drawing or a refusal, each read back as it was written', () {
      for (final AnswerToPostGrant answer in [
        drawn([slackBody('a')]),
        refusal,
      ]) {
        expect(
          AnswerToPostGrant.fromJson(
            readUnder(ConsumerField.granted, answer.toJson()),
          ),
          answer,
        );
      }
      expect(WhyNotDrawn.parse('unknown-shape'), WhyNotDrawn.unknownShape);
      expect(refusal.toJson().toJson(), {
        'trajectory': trajectory.hex,
        'post': grantEntry.hex,
        'refused': 'too-long',
      });
    });

    test('a reason outside the closed set is refused', () {
      expect(
        () => AnswerToPostGrant.fromJson(
          readUnder(ConsumerField.granted, {
            ...refusal.toJson(),
            'refused': 'the agent should try again with this text',
          }),
        ),
        refusedAs('`granted.refused` is not a reason a post was not drawn'),
      );
    });

    test('an answer that is both a drawing and a refusal is refused', () {
      expect(
        () => AnswerToPostGrant.fromJson(
          readUnder(ConsumerField.granted, {
            ...refusal.toJson(),
            'bodies': [slackBody('a')],
          }),
        ),
        throwsA(isA<JsonFieldException>()),
      );
    });
  });
}
