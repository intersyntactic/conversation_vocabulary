/// A pinned-body endpoint's fields as JSON, which both a reply endpoint's
/// JSON and a posted message's carry. Not exported.
library;

import 'package:is_web_address_vocabulary/is_web_address_vocabulary.dart'
    show WebPath, decodeOrigin, encodeOrigin;

import 'refused.dart';
import 'reply_endpoint.dart';
import 'strict_object_reader.dart';

/// [endpoint]'s `origin`, `path` and `pinned` fields.
Map<String, Object?> encodePinnedEndpointFields(
  RepliesWithPinnedBodyFields endpoint,
) => {
  'origin': encodeOrigin(endpoint.origin),
  'path': endpoint.path.value,
  'pinned': encodePinnedBodyFields(endpoint.pinned),
};

/// The `origin`, `path` and `pinned` fields of [object] as the endpoint
/// [encodePinnedEndpointFields] wrote. The caller has already refused any
/// other key.
RepliesWithPinnedBodyFields readPinnedEndpoint(StrictObjectReader object) =>
    RepliesWithPinnedBodyFields.at(
      origin: object.decoded('origin', decodeOrigin, RefusalReason.notAnOrigin),
      path: object.parsed('path', WebPath.parse, RefusalReason.notAWebPath),
      pinned: decodePinnedBodyFields(
        object.raw('pinned'),
        object.nested('pinned'),
      ),
    ) ??
    refused(object.nested('path'), RefusalReason.hasQueryOrIsEmpty);
