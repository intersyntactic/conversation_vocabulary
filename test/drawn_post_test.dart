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
}
