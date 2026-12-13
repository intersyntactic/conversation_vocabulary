import 'package:checked_json/checked_json.dart';
import 'package:test/test.dart';

/// [json] as a consumer reads it from its own field [field], so a refusal
/// names a path that starts there: `` `replyEndpoint.origin` ``.
JsonValue readUnder(String field, Object? json) =>
    JsonValue.parse({field: json}).asObject().value(field);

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
