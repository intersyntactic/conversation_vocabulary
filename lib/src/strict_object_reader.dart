/// A JSON object read strictly under a field's name: every refusal is a
/// [FormatException] whose message starts with that name.
library;

import 'package:checked_json/checked_json.dart';

import 'refused.dart';
import 'reply_endpoint_case.dart';

/// [_json], the object found at [_field], read so that anything the
/// encoder doesn't write is refused, naming [_field].
final class StrictObjectReader {
  StrictObjectReader._(this._json, this._field);

  /// [json] as an object to read, refused naming [field] unless it is one.
  ///
  /// `checked_json`'s own refusals of a map it can't hold name the path to
  /// the fault, inside the map and not from [field], so each is refused
  /// here again, naming only [field], as every refusal here does.
  factory StrictObjectReader.of(Object? json, String field) {
    final JsonObject? object;
    try {
      object = JsonObject.parse(json);
    } on FormatException {
      refused(field, RefusalReason.notJsonWithinLimits);
    }
    if (object == null) refused(field, RefusalReason.notAnObject);
    return StrictObjectReader._(object, field);
  }

  final JsonObject _json;
  final String _field;

  /// The name of the nested field [key], for a decoder that reads it.
  String nested(String key) => '$_field.$key';

  /// Whether the object has a field [key], even one holding null.
  bool has(String key) => _json.has(key);

  /// The object's field names, for a decoder whose fields are not fixed.
  Iterable<String> get keys => _json.keys;

  /// The field [key] as it was decoded, for a decoder that reads it.
  Object? raw(String key) => _json.raw(key);

  /// The field [key] read by [decode], a decoder that takes a [JsonValue],
  /// refused for [why] when it is absent or [decode] refuses it. Its own
  /// refusal names a path that starts at [key], not at the field, so it is
  /// raised again here, naming the field, as every refusal here does.
  T decoded<T>(String key, T Function(JsonValue) decode, RefusalReason why) {
    try {
      return decode(_json.value(key));
    } on JsonFieldException {
      refused(nested(key), why);
    }
  }

  /// Refuses the object, naming the field, because of [why].
  Never refuse(RefusalReason why) => refused(_field, why);

  /// Refuses any key not in [keys], without naming it, since a key can be
  /// any text a sender chose.
  void allowOnly(Set<String> keys) {
    if (!keys.containsAll(_json.keys)) refuse(RefusalReason.keyNotExpected);
  }

  /// The `case` field as a [ReplyEndpointCase].
  ReplyEndpointCase kind() =>
      ReplyEndpointCase.parse(_json.raw('case')) ??
      refused(nested('case'), RefusalReason.unknownCase);

  /// The string field [key] read by [parse], refused for [why] when it is
  /// absent, not a string, or one [parse] rejects.
  T parsed<T extends Object>(
    String key,
    T? Function(String) parse,
    RefusalReason why,
  ) =>
      switch (_json.raw(key)) {
        final String s => parse(s),
        _ => null,
      } ??
      refused(nested(key), why);

  /// As [parsed], but null when [key] is absent. A field present as null
  /// is refused, since the encoder leaves it out instead.
  T? parsedIfPresent<T extends Object>(
    String key,
    T? Function(String) parse,
    RefusalReason why,
  ) => _json.has(key) ? parsed(key, parse, why) : null;
}
