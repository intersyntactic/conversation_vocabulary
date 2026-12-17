/// An external chat conversation, such as a Slack thread or a Teams chat,
/// both ways.
///
/// Into the trajectory: what a person said, a `UserSaid`, which may carry
/// a `Quote`; and what became of that message at its source, a
/// `WhatChanged`. Each travels in a node's map form,
/// `{"shape": "<class name>", ...its fields}`.
///
/// Back out: a post, a message the agent sends into the conversation an
/// event came from. Where it goes, a `PostEndpoint`; what it says, a
/// `PostContent` of `PostText`; and the message it posted, a
/// `PostedMessage`. A post that a driver sends, rather than a web
/// request, goes as a `SendToAddress`: the address, the pieces, and the
/// `GrantToPostKey` that makes sending it again the same post. A chat
/// module draws a post for its endpoint with a `WritesPostRequests`, a
/// `WritesPinnedBodyPostRequests` or a `WritesPostContentForDriver`, and
/// the airlock grants what was drawn as a `GrantToPost`. A post is never
/// an HTTP response, and never a model's output until it is sent there.
///
/// Where: an `AddressInExternalSystem`, such as a channel or one of its
/// threads, and `missionAddress`, the address of the mission it belongs to.
library;

export 'src/address_in_external_system.dart';
export 'src/body_field_name.dart';
export 'src/conversation_kind.dart';
export 'src/grant_to_post_key.dart';
export 'src/input_field_id.dart';
export 'src/posted_message.dart';
export 'src/quote.dart';
export 'src/received_text.dart' show ReceivedText;
export 'src/post_content.dart';
export 'src/post_endpoint.dart';
export 'src/post_requests.dart';
export 'src/post_text.dart';
export 'src/send_to_address.dart';
export 'src/source_message_id.dart';
export 'src/user_said.dart';
export 'src/verdict_on_shown_message.dart';
export 'src/what_changed.dart';
