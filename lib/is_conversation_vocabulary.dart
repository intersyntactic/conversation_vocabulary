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
/// signs off; where it goes is a `PostEndpoint`, the platform and the values
/// the conversation pins. The connector answers with a `DrawnPost`, what goes
/// in each place the shape names, and our side writes the messages, so the
/// connector never says where one goes. Nothing checks what the places hold.
/// An approval card is the exception: the connector draws all of it, and
/// every part is checked. A notice that something was refused is all our
/// side's, words included. What the flight director allows is a `GrantToPost`,
/// and what was posted a `PostedMessage`. A post is never an HTTP response,
/// and never a model's output until it is sent there; a reply shown while it
/// is written is live text, which has a `LiveTextShape` and is no post.
///
/// Where: an `AddressInExternalSystem`, such as a channel or one of its
/// threads, on a `PlatformName`, and `missionAddress`, the address of the
/// mission it belongs to. No platform is named in code: a platform's name
/// is data, from a relay or a signed-off shape.
library;

export 'src/address_in_external_system.dart';
export 'src/approval_card_secret.dart';
export 'src/approval_card_secret_sha256.dart';
export 'src/card_body_node.dart'
    hide
        decodeCardNode,
        decodeEscapeTable,
        encodeCardNode,
        leastInEveryBody,
        pinsInCard,
        spellsCardSecretMark,
        textSlotsFrom;
export 'src/conversation_kind.dart';
export 'src/drawn_post.dart';
export 'src/escape_table.dart';
export 'src/grant_to_post.dart';
export 'src/input_field_id.dart';
export 'src/live_text_outcome.dart';
export 'src/message_parts.dart'
    hide
        decodeNoticeBody,
        decodePostBody,
        encodeField,
        partsIn,
        writeNotice,
        writePost;
export 'src/platform_name.dart';
export 'src/post_address.dart'
    hide
        decodeToConversation,
        decodeWebRequests,
        encodeDelivery,
        pinsOfDelivery;
export 'src/post_content.dart';
export 'src/post_endpoint.dart';
export 'src/post_shape.dart';
export 'src/post_text.dart';
export 'src/posted_message.dart';
export 'src/quote.dart';
export 'src/refusal_notice.dart';
export 'src/server_assigned_message_id.dart';
export 'src/received_text.dart' show ReceivedText;
export 'src/shape_names.dart';
export 'src/source_message_id.dart';
export 'src/user_said.dart';
export 'src/verdict_on_shown_message.dart';
export 'src/what_changed.dart';
