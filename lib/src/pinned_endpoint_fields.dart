/// A pinned-body endpoint's fields as JSON, which both a reply endpoint's
/// JSON and a posted message's carry. Not exported.
library;

import 'package:checked_json/checked_json.dart';
import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show decodeOrigin, decodeWebPath, encodeOrigin;

import 'refused.dart';
import 'reply_endpoint.dart';

/// [endpoint]'s `origin`, `path` and `pinned` fields.
Map<String, Object?> encodePinnedEndpointFields(
  RepliesWithPinnedBodyFields endpoint,
) => {
  'origin': encodeOrigin(endpoint.origin),
  'path': endpoint.path.value,
  'pinned': encodePinnedBodyFields(endpoint.pinned),
};

/// The `origin`, `path` and `pinned` fields [r] reads, as the endpoint
/// [encodePinnedEndpointFields] wrote.
RepliesWithPinnedBodyFields readPinnedEndpoint(RecordingJsonReader r) {
  final path = r.value('path');
  return RepliesWithPinnedBodyFields.at(
        origin: decodeOrigin(r.value('origin')),
        path: decodeWebPath(path),
        pinned: decodePinnedBodyFields(r.value('pinned')),
      ) ??
      refused(path.path, WantedValue.pathWithNoQuery);
}
