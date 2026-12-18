/// Where posts into an event's conversation go, a `PostEndpoint`, and the
/// `PostShape` it names, with their JSON, alone.
///
/// For code that must not load a decoder of what strangers sent, such as an
/// enforcer or a driver: this library reaches none of `UserSaid`, `Quote` or
/// `WhatChanged`, which the whole package's library exports.
library;

export 'src/address_in_external_system.dart';
export 'src/escape_table.dart' hide withLineFeeds;
export 'src/post_endpoint.dart';
export 'src/post_shape.dart';
export 'src/shape_names.dart';
