/// An external chat conversation, such as a Slack thread or a Teams chat,
/// both ways.
///
/// Into the trajectory: what a person said, a `UserSaid`, which may carry
/// a `Quote`; and what became of that message at its source, a
/// `WhatChanged`. Each travels in a node's map form,
/// `{"shape": "<class name>", ...its fields}`.
///
/// Back out: a post, a message the agent sends into the conversation an
/// event came from. What it says is a `PostContent` of `PostText`. How its
/// platform takes it is a `PostShape`, data a connector declares and Nick
/// signs off; where it goes is a `PostEndpoint`, the shape's id and the
/// values the conversation pins. The connector's drawing program proposes
/// the request bodies as a `DrawnPost`, and the flight director grants
/// them as a `GrantToPost` only when every body fits the shape and every
/// text slot is an escaped run of the approved text. What was posted is a
/// `PostedMessage`. A post is never an HTTP response, and never a model's
/// output until it is sent there.
///
/// Where: an `AddressInExternalSystem`, such as a channel or one of its
/// threads, on a `PlatformName`, and `missionAddress`, the address of the
/// mission it belongs to. No platform is named in code: a platform's name
/// is data, from a relay or a signed-off shape.
library;

export 'src/address_in_external_system.dart';
export 'src/approval_card_secret.dart';
export 'src/approval_card_secret_sha256.dart';
export 'src/conversation_kind.dart';
export 'src/draw_from_shape.dart';
export 'src/drawn_post.dart';
export 'src/escape_table.dart';
export 'src/grant_to_post.dart';
export 'src/input_field_id.dart';
export 'src/live_text_outcome.dart';
export 'src/platform_name.dart';
export 'src/post_content.dart';
export 'src/post_endpoint.dart';
export 'src/post_shape.dart';
export 'src/post_text.dart';
export 'src/posted_message.dart';
export 'src/quote.dart';
export 'src/server_assigned_message_id.dart';
export 'src/received_text.dart' show ReceivedText;
export 'src/shape_names.dart';
export 'src/source_message_id.dart';
export 'src/stream_position.dart';
export 'src/user_said.dart';
export 'src/verdict_on_shown_message.dart';
export 'src/what_changed.dart';
