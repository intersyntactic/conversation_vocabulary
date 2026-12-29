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
`` `postEndpoint.shape` is not a post shape id ``. The path starts with
the steps your own read took to the value, and this package adds only
keys it names in code and positions: a pinned name is the sender's, so it
is named by position, `pinned{2}`. So a refusal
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
`VerdictOnShownMessage.shapeNames` name the top-level shapes, for a check
that no two packages' shapes collide. Keys are written sorted, as
checked_json writes every object.

    {"author":"teams:f6a2","quotes":{"author":{"actor":"agent:7f3a9c21","shape":"KnownAuthor"},"source":"1234567890.123456"},"shape":"UserSaid","source":"1234567890.654321","text":""}
    {"shape":"Edited","text":"actually, tomorrow"}

## A post

A post goes out in three steps. The flight director asks for a post's
`ApprovedText` to be drawn, which decides nothing. The platform's connector, a program of its own, draws the
JSON body of each request and proposes them as a `DrawnPost`. The flight
director grants them as a `GrantToPost` only when every body fits the
platform's signed-off `PostShape` and every text slot is exactly an escaped
run of the approved text; the web driver sends what was granted. No core
program links a connector's code, and the connector sends nothing and holds
no credentials.

Every byte of a granted post is a part of a signed-off shape, approved text, a
pinned value the relay vouched for, or a value the flight director fills in
from its own records: the trajectory's id and a streamed piece's position. Faithful rendering is not promised: a drawing may drop, reorder or
repeat text, which the connector's own tests answer for. A known limit,
accepted: which templates a drawing uses, and in what order, is a covert
channel only a tampered drawing program could use; it carries a few bits a
post and no new bytes.

Live text, a reply shown while the model is still writing it, is not a post
and has no `GrantToPost`: nobody approves its words, and this package checks
only that they fit. What bounds it is the shape and the pinned values
`drawLiveTextFromShape` is given, and the live permission the flight
director writes, which names the driver, the place and the shape. A driver
that draws live text must hold one.

- `PostShape`: how one platform's posts look, as data, made by `of` or
  read by `fromJson`, refused when a template or escape table it names
  isn't given, its `body` isn't a template, templates only name each other
  round a loop, `maxRequestsPerPost` is below 1, it holds text JSON can't
  carry, or it pins nothing. Its `id`, a `PostShapeId`, is the sha256 of
  its canonical JSON, by which a rules row names it. It holds:
  - `platform`: the `PlatformName` whose conversations it posts to.
  - `driver`: the `DriverName` (`is_logbook_vocabulary`) of the driver
    that carries its posts, signed off with the shape.
  - `delivery`, sealed: `PostAsWebRequests`, an `address` and the
    `response` `CreationReadingRule` that reads each answer; or
    `BodiesToPinnedConversation`, the pin naming the conversation the
    driver hands each body to, with no web request. An `address` is a
    `PostAddress`, its `base` either a `LiteralBase` (one
    https `AddressPrefix`) or a `PinnedBase` (a pinned value that must lie
    within one of its https prefixes, compared as parsed addresses with
    `AddressPrefix.covers`, never as text), then `segments`, each a
    `LiteralSegment` or `PinnedSegment`, sent percent-encoded as one
    segment so a pinned value can't add a `/`, `?` or `#`. A
    `PinnedSegment` takes any value, or only one of its `oneOf`
    (`PinnedSegment.limitedTo`), compared exactly: for a token that could
    post from more places than were signed off, as one WhatsApp Business
    token can from every number on the account.
  - `escapeTables`: each an `EscapeTable`, what each listed character
    becomes in a text slot, such as Slack's `&` → `&amp;`; a character it
    doesn't list stays as it is. JSON's own escaping is the wire's.
  - `templates`, each a `BodyNode`: `LiteralNode` (exactly this JSON,
    booleans included), `ObjectNode` (exactly these keys), `ListNode` (`min`
    to `max` items, each fitting one of its templates), `ListInOrderNode`
    (exactly as many items as it names templates, each fitting its own, in
    order), `CardSecretNode` (an approval card button's secret, which the
    grant fills in where a drawing left the node's mark), `PinnedNode` (the
    conversation's value), `TextNode` (an escaped run of the approved text
    its `source` names, a `TextSource`: `post`, or a card's `why`,
    `whatItDoes` or `change`, never both kinds in one shape; at most
    `maxLength` UTF-16 code units, and not empty when `nonEmpty`),
    `TrajectoryNode` (the posting trajectory's id in hex),
    `StreamPositionNode` (a streamed piece's position), `TemplateNode`.
  - `textSlots`: every text slot a body can hold, with its escape table,
    limits and source, for a drawing program that cuts text without
    walking the nodes.
  - `body`, the template every body must fit, and `maxRequestsPerPost`.
  - No headers: the content type is `postContentType`, and the web driver
    adds the account's credential.
- `PostEndpoint`: where posts into a conversation go, its `platform` (a
  `PlatformName`) and the values the conversation pins (`pinned(name)`,
  `pins`), never which shape: a platform may have several, such as Slack's
  with link previews and without, and each agency's rules name the one it
  signed. Made by `of(platform, pins)`, never with no pins or one JSON
  can't carry. The values come from the relay's vouched admission, never
  from a drawing. `GrantToPost.of` grants under a shape only to an endpoint
  of the shape's platform whose pins the shape admits (`admitsPins`):
  exactly its `pinNames`, a pinned base within its prefixes, a pinned
  segment in its `oneOf` when it has one.
- `DrawnPost`: the bodies a connector drew for `drawingRequest` (the
  `EntryId` of the flight director's request), in `trajectory`, as `JsonObject`s, never none. It holds
  no address, method, account or pin. The flight director checks only the
  first drawing for a request, and refuses one whose trajectory isn't the
  request's.
- `AnswerToDrawingRequest`, sealed, what a connector answers to a request
  to draw a post, which itself grants nothing: a `DrawnPost`, or a `RefusedToDraw` with a `WhyNotDrawn` from a
  closed set (`tooLong`, `unknownShape`), which the flight director turns
  into a deny
  carrying that reason. The first answer to a request wins, either kind.
- `drawFromShape(shape:, to:, trajectory:, text:, streamPosition:)`: the
  one body a shape with no list makes of a text, from the shape's data
  alone, or null when it needs a drawing program of its own. What it draws
  is granted; the flight director uses it to draw a streamed piece.
- `drawLiveTextFromShape(shape:, to:, trajectory:, live:,
  streamPosition:)`: the same body for a reply still being written, from
  is_logbook_vocabulary's `LiveText`, which may be empty (take back what was
  shown) or blank. Null too for a text holding a noncharacter, which
  `PostText.parse` refuses. It is no post: no grant can hold a blank text.
- `LiveTextOutcome`: the outcome a driver writes for a live permission it
  took, `{"liveTextPermission": …, "result": …}`. The result's output is
  `ReplacedLiveTexts`, each text shown and then replaced by one it isn't
  the start of: `{"replaced": […]}`, or `{}` for none. At most 128 KiB as a
  JSON list, so a longer record can't be built; a driver that can't fit
  them all answers `StoppedPartway` and says so.
- `StreamPosition`: a streamed piece's place, the proposal id of its model
  call and its `seq` from 0, which a `StreamPositionNode` slot holds,
  filled in by the flight director, never a drawing. A receiver orders by
  `seq`, treats a gap as missing preview text, and drops anything for a
  call once it has the call's whole answer or its end.
- `textSlotSources(shape, content, source)`: the strings a text slot of
  that source is cut from, the very ones `GrantToPost.of` checks against,
  so a drawing program cuts what the check accepts without a copy of the
  rule; null when the content has no such text.
- `GrantToPost`: made only by `of(shape:, to:, asAccount:, trajectory:,
  content:, drawn:)`, which is the check. Each text slot must EQUAL its
  table's escape of a contiguous run of a string `textSlotSources` gives
  for the slot's source: the content's text, or its footer, never
  straddling the two, after `\r\n` and `\r` become `\n` (unless the
  shape declares a `footerJoin`, when text, join and footer are one run
  to cut from); or the WHOLE of the one card text the slot names, so the
  agent's `why` never fills the flight director's `whatItDoes` and no
  card shows part of a text. A card shape must show a non-empty
  `whatItDoes` and `change` in every body it allows, and allow exactly
  one body, since a tick names one message. That proves the text is in the
  body, not that a client displays it, so a signer checks that neither
  sits in a field people don't see, such as a notification fallback. A run starts and ends on
  a character, so a slot can't be part of one character's escape. Its
  `driver` is the shape's, and its `sending`, sealed, is
  `PostSentAsWebRequests` (`requests` that POST the canonical bytes of
  each body it checked, never the drawer's bytes, following no redirect,
  and `outcomeOf(sent)` reading them as `PostedMessage`s) or
  `PostBodiesToConversation` (the checked `bodies`, the pinned
  `conversation`, a `PinnedConversation`, and `postedAs(allow)`: the
  `PostedMessage` named by the allowing entry's id, null unless the post
  is one body). Its JSON holds what `of` was given, and `fromJson`
  checks it again.
- `PinName`, `TemplateName`, `EscapeTableName`: a letter or `_`, then up to
  63 letters, digits or `_`.
- `ApprovedText`, sealed, what a grant's text slots are cut from:
  `PostContent`, a post's `PostText` and an optional footer, such as a
  turn's usage, its JSON `{"text": …, "footer": …?}`; or
  `ApprovalCardContent`, a card's `why` (the agent's words), `whatItDoes`
  (the flight director's account) and `change` (the action as it will be
  granted), its JSON `{"why": …, "whatItDoes": …, "change": …}`. A card is
  made only by `showing`, which shows each hidden character as a mark such
  as `⟨U+202E⟩`, so nobody approves text they can't see; look-alike letters
  are not marked. Hebrew and Arabic words swap places on a screen, so
  `whatItDoes` and `change` hold U+200E marks around them and are drawn as
  they are stored. A signer checks that `why` sits in an element of its own:
  an app may take an element's direction from its first letter.
- `ApprovalCardSecrets`: the 32 random bytes each of a card's two buttons
  carries, a different `ApprovalCardSecret` for approve and refuse, so a
  stolen platform token alone can't forge a press and a refusal seen going
  by can't be sent back as an approval. Never printed, and never to be
  shown to the model. A relay records its `ApprovalCardSecretSha256`.
- `PostedMessage`: a message the agent posted, the `PostEndpoint` it was
  granted to and the `ServerAssignedMessageId` the service gave it, made
  only by `answering` or `decodePostedMessage`.
- `PostText`: what a post says, never only whitespace or Unicode format
  characters (such as U+200B), kept exactly as given. It has no length
  limit; a driver splits a long text. Its JSON is a plain string.
- `ServerAssignedMessageId` (1 to 256 printable ASCII characters, no
  space) and `SourceMessageId` (1 to 512 of them) are made only by
  `parse`, which returns null for anything else.
  A `ServerAssignedMessageId` is unique only within its conversation, so a
  tick matches its card by the trajectory it was admitted onto and this
  id, never by the id alone.
- `editPath(postedTo, id)`: the path that edits a posted message, the
  path the post was sent to plus `/` and its `ServerAssignedMessageId`.
  Null when the id isn't 1 to 256 of `A`-`Z`, `a`-`z`, `0`-`9`, `_` or
  `-`, or when the posted path is the bare origin, ends in `/`, has a
  query, or has a segment that, percent-decoded, holds `/`, `\`, `?` or
  `#` or is `.` or `..`, so the edit is one segment under the post's path
  at any server.

## Where

- `AddressInExternalSystem`: a platform, a colon and the rest, such as
  `teams:19:abc@thread.v2`. Its `platform` is a `PlatformName`, so code that
  decides by where an address came from compares it with a name it was
  given as data and never reads the text.
- `PlatformName`: an outside platform's name, such as `slack` or
  `whatsapp-linked`, lowercase letters and digits in words joined by single
  hyphens, at most 32 characters; `parse` returns null for anything else.
  An open set: no platform is named in this package's code (a test holds
  it), so a program built on it knows nothing about any platform when it
  is compiled.
- `missionAddress(address:, containingAddress:)`: the address of the
  mission an address belongs to.

`package:is_conversation_vocabulary/post_endpoint.dart` exports
`PostEndpoint` and its JSON, `AddressInExternalSystem` and the shape names
alone, for code that must not load a decoder of what strangers sent, such
as an enforcer or a driver: it reaches checked_json and nothing else, so
none of `UserSaid`, `Quote`, `WhatChanged` or a web response decoder.

Each post type has a JSON form that a decode reads only as it was written,
refusing a field that is missing, extra or malformed, and naming a key a
sender chose only by its position. A shape's node is an object with one
field naming its kind:

    {"body":"message","driver":"web-driver","escapeTables":{"slack":{"&":"&amp;","<":"&lt;",">":"&gt;"}},"maxRequestsPerPost":3,"platform":"slack","templates":{"message":{"object":{"channel":{"pinned":"channel"},"text":{"text":{"escape":"slack","maxLength":4000,"nonEmpty":true,"source":"post"}},"thread_ts":{"pinned":"thread_ts"},"unfurl_links":{"literal":false}}}},"webRequests":{"address":{"base":{"literal":"https://slack.com/api/"},"segments":[{"literal":"chat.postMessage"}]},"response":{…}}}
    {"body":"posted","driver":"xflow-driver","escapeTables":{"none":{}},"maxRequestsPerPost":1,"platform":"xflow","templates":{"posted":{"object":{"kind":{"literal":"posted"},"text":{"text":{"escape":"none","maxLength":100000,"nonEmpty":true,"source":"post"}}}}},"toConversation":{"pinned":"conversation"}}
    {"pinned":{"channel":"C0123ABC","thread_ts":"1700000000.000100"},"platform":"slack"}
    {"bodies":[{"channel":"C0123ABC","text":"a &amp; b","thread_ts":"1700000000.000100","unfurl_links":false}],"drawingRequest":"<entry id>","trajectory":"<trajectory id>"}

Each form is read only as this version writes it. A logbook entry records
the code that wrote it, so a logbook from an earlier version is replayed
under that version, and a breaking upgrade starts a new logbook.
