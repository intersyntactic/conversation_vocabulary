import 'package:checked_json/checked_json.dart';
import 'package:test/test.dart';

/// A field a consumer keeps one of this package's values in.
enum ConsumerField { content, granted, postEndpoint, posted, send, text }

/// [json] as a consumer reads it from its own field [field], so a refusal
/// names a path that starts there: `` `postEndpoint.origin` ``.
JsonValue readUnder(ConsumerField field, Object? json) {
  final consumer = JsonValue.parse({field.name: json}).asObject();
  return switch (field) {
    ConsumerField.content => consumer.value('content'),
    ConsumerField.granted => consumer.value('granted'),
    ConsumerField.postEndpoint => consumer.value('postEndpoint'),
    ConsumerField.posted => consumer.value('posted'),
    ConsumerField.send => consumer.value('send'),
    ConsumerField.text => consumer.value('text'),
  };
}

/// A refusal whose message names a path starting at [field].
Matcher refusedUnder(String field) => throwsA(
  isA<JsonFieldException>().having(
    (e) => e.message,
    'message',
    startsWith('`$field'),
  ),
);

/// A refusal whose message is exactly [message].
Matcher refusedAs(String message) => throwsA(
  isA<JsonFieldException>().having((e) => e.message, 'message', message),
);
