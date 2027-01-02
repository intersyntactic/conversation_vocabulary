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
`PostContent` to be drawn, which decides nothing. The platform's connector, a
program of its own, answers with a `DrawnPost`: for each message, what goes in
each place the platform's signed-off `OrdinaryPostShape` names. The flight
director grants it as an `OrdinaryPostGrant`, for which our side writes each
message, and the shape's driver sends what was granted. No core program links
a connector's code, and the connector sends nothing and holds no credentials.

**One thing holds a post to its conversation: a connector never hands back a
message.** The address, the conversation's fields, the fixed settings and
whatever says what kind of message it is come from the shape and the relay's
vouched pins. A connector's contents go in as the value of a key the shape
names, so they can't add, replace or remove another.

**Nothing checks an ordinary post's wording or layout**, not even one that
needs someone's okay. So these are possible, in the conversation the post was
going to:
- a connector's fault, or a tampered one, can change, drop or add words, ping
  a channel or add a button, or draw something that looks like an approval
  card, whose buttons then carry no secret;
- a place that takes `json` can hold an image, whose address the platform or a
  reader's app fetches, so a fault there can carry the reply's text to any
  address.

What guards against both is each connector: it never makes an image or an
outside address from the agent's text, other than a link in the text, and has
a test for it. A shape uses a place that takes `text` where the platform lets
a post be one, and leaves out every field that says who sees a message or who
it is from. A platform may match field names in any letter case or ignore
one it doesn't know, so what a message holds is listed, never what it
mustn't.

An **approval card** is all our side's too: its `ApprovalCardShape` has no
places, by type, and no connector draws it. Our side fills in what the card
says, an `ApprovalCardContent`, and an `ApprovalCardGrant` holds the result.
**Nothing checks a finished card.** What keeps it honest is the shape, which
must show every field of the action, and this package's own tests. What a phone
does with one (a date, a symbol, a line too long) only a test on a real device
finds, and each connector has those, on cards `ApprovalCardShape.write` gives.
A card that doesn't fit is refused whole, never cut short.

An **answered card** replaces the one that was posted, for everyone: the same
words, how it ended and no buttons. Its `AnsweredCardShape` can hold no secret,
by type. An `AnsweredCardGrant` is made only from the card's own grant, so it
can name no other conversation, account or words. **Which message changes is the
caller's to get right**: it is read from the card's own recorded outcome, since
nothing here can tell it from another message in the same conversation. The
result needs a look of its own in the shape: an agent's reason can say
"Approved by Nick" too.

A **notice** that something was refused is all our side's: its
`NoticeShape` has no places, by type, no connector draws it, and its sentence
is the flight director's. So an agent's post can't be drawn as a notice. It
can still say the same words, from the same account, so where people must be
able to tell, whoever signs a notice's shape gives it a look no post on that
platform can have.

**Live text**, a reply shown while the model is still writing it, is not a
post and has no grant. What bounds it is its `LiveTextShape`, the pinned
values, and the live permission the flight director writes, which names the
driver, the place and the shape. A driver that shows live text must hold one.

- `PostShape`, sealed: how one platform's messages of one kind look, as data,
  made by each kind's `of` or read by `PostShape.fromJson`. Its `id`, a
  `PostShapeId`, is the sha256 of its canonical JSON, by which a rules row
  names it. Every kind has:
  - `platform`: the `PlatformName` whose conversations it posts to.
  - `driver`: the `DriverName` (`is_logbook_vocabulary`) of the driver
    that carries its messages, signed off with the shape.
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
  - at least one pin, since a shape that pins nothing would send every
    conversation's messages to one place. No headers: the content type is
    `postContentType`, and the web driver adds the account's credential.
- `OrdinaryPostShape`: a `body`, always an object, of these parts, and
  `maxRequestsPerPost`. It has at least one place, and no place twice.
  - `FixedPart` (exactly this JSON), `PinnedPart` (the conversation's
    value), `TrajectoryPart` (the posting trajectory's id in hex),
    `ObjectPart` (these keys and no others), `ListPart` (these items). Any
    message has these; each is a `MessagePart` of one `MessageKind`, so a
    part only one kind has can't be put in another.
  - `PlacePart`: a place the connector fills in every message. It
    `takes` `json`, or `text`, which is a string and nothing else.
  - `PlaceThatMayBeLeftOut`: one it may leave empty, key and all.
  - `OnLastMessageOnly`: a part only a post's last message has, such as
    Teams' menu that closes the trajectory.
- `LiveTextShape`: the same parts, with exactly one place, which takes text,
  and nothing sometimes left out; only to a pinned conversation, where each
  message replaces the last. `message(to:, trajectory:, live:)` writes the
  one that shows is_logbook_vocabulary's `LiveText`, which may be empty (take
  back what was shown) or blank. Null for a text holding a noncharacter, which
  `PostText.parse` refuses.
- `NoticeShape`: the parts any message has, `SentencePart` exactly once (the
  flight director's sentence, whole, escaped by the part's own table, and at
  most its `maxLength` once escaped) and `WhetherTurnEndsPart` at most once,
  for an app that must know whether a reply is still coming: the shape gives
  the value for each, in the platform's own words. One shape serves both.
- `ApprovalCardShape`: `escapeTables`, a `body` and, if the platform has a
  limit, `mostBytes` for the whole card. Its parts are the ones any message
  has, and:
  - `EachField`, a list entry, once for `whatItDoes` and once for `change`:
    what it shows is repeated for every field, a `FieldLabelPart` and the value
    once each, so a long value can't wrap into something that reads as another
    line. The value is a `FieldValuePart`, whole, or `ValueInBlocks`, over as
    many blocks as it takes, a cut line going on after `⟨line continues⟩`.
  - `WhyPart`, the agent's reason, at most once, in a place of its own.
  - `CardSecretPart`, each button's secret, exactly once.
  - `ListPart.ofAtMost`, a list with a most, such as Slack's 50 blocks.
  - Each text has a `CardTextStyle`: its escape table, its `maxLength` in
    UTF-16 code units once written, and `wrapEvery`, after how many characters
    a run with no space gets an invisible place to wrap, since an app may
    otherwise cut it off at a card's edge.

  `write(…)` gives a `CardWriting`: `CardWritten`, `CardTooLong` with what is
  too long, or `CardNotForThisConversation`. A signer checks that nothing a
  person must see sits in a field they don't, such as a notification fallback.
- `AnsweredCardShape`: a card's parts but for the secrets, and:
  - `CardResultPart`, once: `Approved by <name>`, `Refused by <name>` or
    `Timed out`. It never says whether the action then worked.
    It has room for a name of `longestPersonNameOnACard` (64) characters once
    escaped and wrapped, so no card goes out that can't say who answered it.
  - `ChangedMessagePart` in the body, or `ChangedMessageSegment` in the
    address: the id of the message being changed, which the grant fills in.
  - Its web request may be a `PUT` or a `PATCH` (`MethodOfRequest`). No other
    kind of shape may use another method than `POST`, or name a message.
  - `pinsNotUsed` lists the conversation's pins it has no use for, such as
    Slack's thread, so one that is forgotten is refused.
- `PostEndpoint`: where posts into a conversation go, its `platform` (a
  `PlatformName`) and the values the conversation pins (`pinned(name)`,
  `pins`), never which shape: a platform may have several, such as Slack's
  with link previews and without, and each agency's rules name the one it
  signed. Made by `of(platform, pins)`, never with no pins or one JSON
  can't carry. The values come from the relay's vouched admission, never
  from a drawing. A grant goes only to an endpoint of the shape's platform
  whose pins the shape admits (`admits`): exactly its `pinNames`, a pinned
  base within its prefixes, a pinned segment in its `oneOf` when it has one.
- `AnswerToDrawingRequest`, sealed, what a connector answers to a request to
  draw, which itself grants nothing. Each names its `drawingRequest` and
  `trajectory`; the flight director takes the first answer to a request, either
  kind, and refuses one whose trajectory isn't the request's.
  - `DrawnPost`: the `MessageContents` of each message, by `PlaceName`.
  - `RefusedToDraw`, with a `WhyNotDrawn` from a closed set:
    `TooManyMessages` (how many the post would take), `TooLong` (the length
    and the most the platform takes, in the connector's units),
    `DrawingTookTooLong` (our program ran past its time limit) or
    `UnknownShape`. The flight director turns it into a deny.
- `LiveTextOutcome`: the outcome a driver writes for a live permission it
  took, `{"liveTextPermission": …, "result": …}`. The result's output is
  `ReplacedLiveTexts`, each text shown and then replaced by one it isn't
  the start of: `{"replaced": […]}`, or `{}` for none. At most 128 KiB as a
  JSON list, so a longer record can't be built; a driver that can't fit
  them all answers `StoppedPartway` and says so.
- `GrantToPost`, sealed: what the flight director allows, whose `driver` is
  the shape's. Its JSON holds what its `of` was given, and
  `GrantToPost.fromJson` builds it again the same way.
  - `OrdinaryPostGrant.of(shape:, to:, asAccount:, trajectory:, drawn:)`:
    null unless the shape admits the endpoint and each message's contents
    fill exactly the places it has. It doesn't hold the agent's text, since
    nothing is checked against it.
  - `ApprovalCardGrant.of(shape:, to:, asAccount:, trajectory:, content:,
    cardSecrets:)`: a `CardGranting`, either `CardGranted` or `CardNotGranted`
    with why. There is no drawing and no request for one.
  - `AnsweredCardGrant.of(shape:, card:, posted:, result:)`: an
    `AnsweredCardGranting`. `card` is the `ApprovalCardGrant`, `posted` the
    `PostedMessage` it became and `result` a `CardResult`: `CardApproved`,
    `CardRefused`, each with a `CardPersonName` from the agency's own list of
    people, or `CardTimedOut`.
  - `NoticeGrant.of(shape:, to:, asAccount:, trajectory:, notice:)`, whose
    `RefusalNotice` is a `sentence` and the `turn` after it: `goesOn` or
    `ends`. There is no drawing and no request for one.
  - `sending`, sealed: `PostSentAsWebRequests` (`requests` that POST each
    message, following no redirect, and `outcomeOf(sent)` reading them as
    `PostedMessage`s) or `PostBodiesToConversation` (the `bodies`, the pinned
    `conversation`, a `PinnedConversation`, and `postedAs(allow)`: the
    `PostedMessage` named by the allowing entry's id, null unless the post is
    one body).
- `PinName`, `PlaceName`, `EscapeTableName`: a letter or `_`, then up to 63 letters, digits or `_`.
- `PostContent`, what a request to draw a post asks to have shown: its
  `PostText` and an optional footer, such as a turn's usage, its JSON
  `{"text": …, "footer": …?}`.
- `ApprovalCardContent`, made by `showing`: a card's `why` (the agent's words)
  and its `whatItDoes` (the flight director's account) and `change` (the action
  as it will be granted), each one or more `CardField`s. A field is a
  `CardLabel`, 1 to 24 Latin letters and single spaces, and a value.
  Each hidden character is shown as a mark such as `⟨U+202E⟩`, so nobody
  approves text they can't see; look-alike letters are not marked. A value that
  would show nothing starts with `⟨blank⟩`. Hebrew and Arabic words swap places
  on a screen, so values hold U+200E marks around them and are drawn as they
  are stored. A signer checks that `why` sits in an element of its own: an app
  may take an element's direction from its first letter.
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
sender chose only by its position. A shape's part is an object with one
field naming its kind:

    {"driver":"web-driver","platform":"slack","post":{"body":{"object":{"channel":{"pinned":"channel"},"text":{"place":{"mayBeLeftOut":false,"name":"text","takes":"text"}},"thread_ts":{"pinned":"thread_ts"},"unfurl_links":{"fixed":false}}},"maxRequestsPerPost":3},"webRequests":{"address":{"base":{"literal":"https://slack.com/api/"},"segments":[{"literal":"chat.postMessage"}]},"response":{…}}}
    {"driver":"xflow-driver","liveText":{"body":{"object":{"kind":{"fixed":"liveText"},"text":{"place":{"mayBeLeftOut":false,"name":"text","takes":"text"}}}}},"platform":"xflow","toConversation":{"pinned":"conversation"}}
    {"driver":"xflow-driver","notice":{"body":{"object":{"kind":{"whetherTurnEnds":{"ends":"posted","goesOn":"refusedAlongTheWay"}},"text":{"sentence":{"escape":{},"maxLength":100000}}}}},"platform":"xflow","toConversation":{"pinned":"conversation"}}
    {"pinned":{"channel":"C0123ABC","thread_ts":"1700000000.000100"},"platform":"slack"}
    {"contents":[{"text":"a &amp; b"}],"drawingRequest":"<entry id>","trajectory":"<trajectory id>"}
    {"drawingRequest":"<entry id>","refused":{"tooManyMessages":140},"trajectory":"<trajectory id>"}

Each form is read only as this version writes it. A logbook entry records
the code that wrote it, so a logbook from an earlier version is replayed
under that version, and a breaking upgrade starts a new logbook.
