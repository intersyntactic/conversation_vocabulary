/// Where posts into an event's conversation go, a `PostEndpoint`, and
/// what a driver sends to one, a `SendToAddress`, with their JSON, alone.
///
/// For code that must not load a decoder of what strangers sent, such as an
/// enforcer or a driver: this library reaches none of `UserSaid`, `Quote` or
/// `WhatChanged`, which the whole package's library exports.
library;

export 'src/address_in_external_system.dart';
export 'src/body_field_name.dart';
export 'src/grant_to_post_key.dart';
export 'src/post_endpoint.dart';
export 'src/send_to_address.dart';
