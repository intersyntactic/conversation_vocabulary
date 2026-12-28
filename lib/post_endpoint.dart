/// Where posts into an event's conversation go, a `PostEndpoint`, with its
/// JSON, alone.
///
/// For code that must not load a decoder of what strangers sent, such as an
/// enforcer or a driver: this library reaches none of `UserSaid`, `Quote` or
/// `WhatChanged`, and no web response decoder, which the whole package's
/// library reaches through `PostShape`'s reading rule.
library;

export 'src/address_in_external_system.dart';
export 'src/approval_card_secret_sha256.dart';
export 'src/platform_name.dart';
export 'src/post_endpoint.dart';
export 'src/server_assigned_message_id.dart';
export 'src/shape_names.dart';
