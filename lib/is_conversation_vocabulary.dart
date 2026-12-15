/// An external chat conversation, such as a Slack thread or a Teams chat,
/// both ways.
///
/// Into the trajectory: what a person said, a `UserSaid`, which may carry
/// a `Quote`; and what became of that message at its source, a
/// `WhatChanged`. Each travels in a node's map form,
/// `{"shape": "<class name>", ...its fields}`.
///
/// Back out: a reply, a message posted back into the conversation an
/// event came from. Where it goes, a `ReplyEndpoint`; what it says, a
/// `ReplyContent` of `ReplyText`; and the message it posted, a
/// `PostedMessage`. A reply that a driver sends, rather than a web
/// request, goes as a `SendToAddress`: the address, the pieces, and the
/// `GrantedReplyKey` that makes sending it again the same reply. A chat
/// module draws a reply for its endpoint with a `WritesReplyRequests`, a
/// `WritesPinnedBodyReplyRequests` or a `WritesReplyContentForDriver`, and
/// the airlock grants what was drawn as a `GrantedReply`. A reply is never
/// an HTTP response, and never a model's output until it is sent there.
///
/// Where: an `AddressInExternalSystem`, such as a channel or one of its
/// threads, and `missionAddress`, the address of the mission it belongs to.
library;

export 'src/address_in_external_system.dart';
export 'src/body_field_name.dart';
export 'src/conversation_kind.dart';
export 'src/granted_reply_key.dart';
export 'src/posted_message.dart';
export 'src/quote.dart';
export 'src/reply_content.dart';
export 'src/reply_endpoint.dart';
export 'src/reply_requests.dart';
export 'src/reply_text.dart';
export 'src/send_to_address.dart';
export 'src/source_message_id.dart';
export 'src/user_said.dart';
export 'src/what_changed.dart';
