# is_conversation_vocabulary

An external chat conversation, such as a Slack thread or a Teams chat, in
both directions: what a person said in it and what became of that message,
and the agent's posts into it. A post is not an HTTP response, and not
a model's output until it is sent there.

It holds types and does nothing. It depends on `checked_json`,
`is_web_address_vocabulary` and, for `ActorId` and `TrajectoryId` alone,
`is_node_vocabulary`. A shape file may import it: everything it imports is on import admission's pure
list.

Its decoders read a `checked_json` value: a `JsonValue` for each
`decodeX`, a `JsonObject` for each `fromJson`. Read wire text with
`JsonValue.decode`, never `jsonDecode`, which keeps the last of two
same-named keys, so a duplicate is gone before any decoder here could
refuse it. Read a field of your own with `r.value('postEndpoint')`
inside `strictly`, and hand that on.

A refusal is a `JsonFieldException` naming the whole path the read took
to the fault and what it wanted there, such as
`` `postEndpoint.addressPrefix.origin` is not an origin ``. The path
starts with the steps your own read took to the value, and this package
adds only keys it names in code and positions: a name in `mustEqual` is
the sender's, so it is named by position, `mustEqual{2}`. So a refusal
repeats no sender text only if your read didn't put any there: reach the
value by literal keys, never by a key the sender sent. An object keyed by
the sender is read with `decodedFields`, which names a field by position.

It replaces two packages, and declares its own types, so a package moves
its dependency and every import to this name in one change:
- `is_conversation_shapes`, discontinued at 0.8.4. `UserSaid`, `Quote` and
  `WhatChanged` moved here with their JSON unchanged. Its `PostText`
  node, `ReplyChunk`, `UserSaidChanged` and `AgentName` did not move:
  nothing built them.
- `is_conversation_reply_vocabulary`, discontinued at 0.1.0, and before it
  `is_reply_vocabulary`. Everything in it moved here unchanged.

## What a person said

- `UserSaid`: who said it (an `ActorId`), the message's `SourceMessageId`,
  its text, and the `Quote` it carries, if any. The text may be empty, as
  in a reply that is only a quote and an @-mention.
- `Quote`: the quoted message's `SourceMessageId`, its author, and a
  shortened copy of its text if the source showed one. The author is a
  `QuotedAuthor`, sealed: `KnownAuthor` (an `ActorId`) or `UnknownAuthor`
  (whatever display name the source showed, never an identity).
- `WhatChanged`: what an earlier message became at its source, sealed:
  `Edited` (the new text and quote, wholesale), `Deleted` or `Restored`.
- `VerdictOnShownMessage`: a person's call on a message shown to them (a
  card press, a button), sealed: `ApprovedVerdict`, `HeldOffVerdict` or
  `ProposedCorrectionVerdict`, whose inputs are what they typed, by the
  card's input ids. It has no target: whoever knows which node the message
  showed builds the annotations from it.
- `SourceMessageId`: a message's id in its source's own terms, made only
  by `parse` (1 to 512 printable ASCII characters, no space).
- `ReceivedText`: the text in each of these. A message that already
  happened is never refused for its characters:
  `ReceivedText.withBadCharactersReplaced` puts U+FFFD in place of each
  lone surrogate and noncharacter, which JSON can't hold, and keeps the
  rest.

These travel in a node's map form, `{"shape": "<class name>", ...fields}`,
through `fromJson` and `toJson`. `fromJson` refuses an unknown shape or a
field that is missing, extra, of the wrong type or a malformed id.
`UserSaid.shapeName`, `WhatChanged.shapeNames` and
`VerdictOnShownMessage.shapeNames` name the top-level shapes, for a check that no two packages' shapes collide. Keys are
written sorted, as checked_json writes every object.

    {"author":"teams:f6a2","quotes":{"author":{"actor":"agent:7f3a9c21","shape":"KnownAuthor"},"source":"1234567890.123456"},"shape":"UserSaid","source":"1234567890.654321","text":""}
    {"shape":"Edited","text":"actually, tomorrow"}

## A post

- `PostEndpoint`: where posts into an event's conversation go, sealed,
  one case for each way a post is kept to its conversation. No case names
  a chat service.
  - `WebPostEndpoint`, sealed, for posts sent as web requests. It has
    an `origin`.
    - `PostsUnderWebAddress`: an `AddressPrefix` that names the
      conversation, as Teams' Bot Connector takes posts.
      `admitsAddress(to, path)` says whether a request is under it.
    - `PostsWithPinnedBodyFields`: one path on an origin, and the
      `PinnedBodyFields` that name the conversation in a post's JSON body,
      as Slack's `chat.postMessage` takes posts. No writer authors a
      request to one: the enforcer builds each from the post's text alone.
      - `PinnedBodyFields`: the fields that put a post in its
        conversation, `mustEqual` (each `BodyFieldName` with the exact
        string it holds), and the `textField` a post's text goes in.
        Made by `pinning(mustEqual, textField:)`. `postBody(text)` is the
        only body a post is sent with: the pins and the text under
        `textField`, nothing else. A conversation whose text goes in a
        nested field, as WhatsApp Cloud's `text.body` does, has no post
        endpoint: its module emits none.
        A pin is read with `pinned(name)`, and all of them as `pins`, pairs
        of name and string; the map itself is private, so a `String` key
        or a spread into JSON doesn't compile.
      - `BodyFieldName`: a letter or `_`, then up to 63 letters, digits or
        `_`.
  - `PostsThroughDriverToAddress`: an `AddressInExternalSystem` that a
    driver sends the post to over its service's own protocol, as a
    WhatsApp linked device does. No web request is made. The post's
    writer draws only content, so it can't name an address. The type
    doesn't confine a post by itself: the enforcer must check the address
    is the trajectory's own, then build the driver's `SendToAddress` from
    the endpoint it granted.
- `PostContent`: a post's `PostText` and an optional footer, such as
  a turn's usage. Its JSON is `{"text": …, "footer": …?}`.
- `PostedMessage`: the message the agent posted, sealed, with one case for
  each `PostEndpoint` case. Each case is made only by `answering`, which
  takes the endpoint it answers and its conversation from it, or by
  `decodePostedMessage`.
  - `PostedUnderWebAddress`: the conversation's `AddressPrefix` and the
    `ServerAssignedMessageId` its server gave the message.
  - `PostedWithPinnedBodyFields`: the whole endpoint (origin, path and
    `PinnedBodyFields`, since a path can name the account that posted, as
    WhatsApp's sending number does) and the `ServerAssignedMessageId` the
    service gave the message, such as a Slack `ts`.
  - `PostedThroughDriverToAddress`: the endpoint's
    `AddressInExternalSystem` and the message's `SourceMessageId`, which a
    sender may choose, as a WhatsApp linked device does.
- `SendToAddress`: what a driver sends for a post to a
  `PostsThroughDriverToAddress`: the endpoint's address and the post's
  `PostText` pieces, in order, each posted as a message of its own, and
  the `GrantToPostKey` of the granted post. Made only by `answering` the
  endpoint, never with no pieces or no key.
- `GrantToPostKey`: equal exactly when two sends are the same granted
  post, even after the enforcer decides it again. The enforcer sets it
  from the proposal entry's id, which deciding again never changes, as it
  can the decision's; a driver that picks its own message
  ids derives each from it and the piece's index, so a resend reuses them.
  It is exactly 64 lower-case hex digits, the way an entry id is written,
  and prints as itself.
- `PostText`: what a post says, never only whitespace or Unicode format
  characters (such as U+200B), kept exactly as given. It has no length
  limit; a driver splits a long text. Its JSON is a plain string.
- `ServerAssignedMessageId` (1 to 256 printable ASCII characters, no
  space) and `SourceMessageId` (1 to 512 of them) are made only by
  `parse`, which returns null for anything else.
- `editPath(postedTo, id)`: the path that edits a posted message, the
  path the post was sent to plus `/` and its `ServerAssignedMessageId`.
  Null when the id isn't 1 to 256 of `A`-`Z`, `a`-`z`, `0`-`9`, `_` or
  `-`, or when the posted path is the bare origin, ends in `/`, has a
  query, or has a segment that, percent-decoded, holds `/`, `\`, `?` or
  `#` or is `.` or `..`, so the edit is one segment under the post's path
  at any server.

## Where

- `AddressInExternalSystem`: a source, a colon and the rest, such as
  `teams:19:abc@thread.v2`. The source is an `AddressSource`, read by
  `source`, so code that decides by where an address came from switches on
  it and never reads the text: `teams`, `slack`, `whatsapp` (a business
  number through the Cloud API), `whatsappLinked` (`whatsapp-linked`, a
  linked device) and `github`. `parse` returns null for any other source.
- `missionAddress(address:, containingAddress:)`: the address of the
  mission an address belongs to.

`package:is_conversation_vocabulary/post_endpoint.dart` exports
`PostEndpoint`, `SendToAddress` and their JSON alone, for code that must
not load a decoder of what strangers sent, such as an enforcer or a
driver: it reaches none of `UserSaid`, `Quote` or `WhatChanged`.

Each sealed post type has an `encodeX` / `decodeX` pair. A decode
refuses an unknown case or a field that is missing, extra or malformed.
An endpoint and the message posted to it name their case the same
way:

    {"case":"with-pinned-body-fields","origin":"https://slack.com","path":"/api/chat.postMessage","pinned":{"mustEqual":{"channel":"C0123ABC","thread_ts":"1700000000.000100"},"textField":"text"}}
    {"case":"with-pinned-body-fields","origin":"https://slack.com","path":"/api/chat.postMessage","pinned":{"mustEqual":{"channel":"C0123ABC","thread_ts":"1700000000.000100"},"textField":"text"},"id":"1700000000.000200"}
    {"case":"through-driver-to-address","address":"whatsapp-linked:61400000000@s.whatsapp.net"}
    {"case":"through-driver-to-address","address":"whatsapp-linked:61400000000@s.whatsapp.net","id":"3EB0C767D26A1D8E4F21"}

Each form is read only as this version writes it. A logbook entry records
the code that wrote it, so a logbook from an earlier version is replayed
under that version, and a breaking upgrade starts a new logbook.
