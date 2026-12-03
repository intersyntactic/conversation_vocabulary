/// Where replies to an event go, a `ReplyEndpoint`, and what a driver sends
/// to one, a `SendToAddress`, with their JSON, alone.
///
/// For code that must not load a decoder of what strangers sent, such as an
/// enforcer or a driver: this library reaches none of `UserSaid`, `Quote` or
/// `WhatChanged`, which the whole package's library exports.
library;

export 'src/address_in_external_system.dart';
export 'src/body_field_name.dart';
export 'src/granted_reply_key.dart';
export 'src/reply_endpoint.dart';
export 'src/send_to_address.dart';
