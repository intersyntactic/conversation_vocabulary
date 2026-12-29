# Changelog

## 0.17.1

- **A shape can limit a pinned path segment to a signed-off set** (Nick,
  29 Dec): `PinnedSegment.limitedTo(name, oneOf)`, wire
  `{"pinned": <name>, "oneOf": [<text>, ...]}`. An endpoint pinning any
  other value is not admitted, so no post is granted to it, and nothing is
  drawn for it. One WhatsApp Business token can post from every number on
  its account, and this is what holds a post to the numbers signed off. A set
  is never empty and never repeats a value. A shape without one keeps its
  JSON and its id.

## 0.17.0

On is_web_request_vocabulary ^0.15.0, is_outcome_vocabulary ^0.6.0 and
is_logbook_vocabulary ^0.12.0. A web request's body is now sealed into
text (`TextRequestBody`) or a built file (`BuiltFile`). `GrantToPost`
holds web_request's `GrantedRequest`s, so this changes the public API.

- A granted post's request bodies are `TextRequestBody`s, encoded from the
  body tree the grant checked. A post never carries a built file: nothing
  in a grant can name one.
- **`PostShape.footerJoin`**, a `FooterJoin` (optional; wire `footerJoin`):
  bytes a shape signs off, such as `"\n\n"`, that join a post's text and
  footer into one source a text slot is cut from. A platform with one
  text slot per message, such as WhatsApp, can send a footed post as one
  message; a run crosses from text to footer only through those bytes.
  With no `footerJoin`, a slot is cut from the text or the footer, never
  both, as before. A join is never empty, holds no `\r`, and is text JSON
  can carry.
- **`textSlotSources(shape, content)`**: the strings a text slot is cut
  from, the same ones `GrantToPost.of` checks against, so a drawing
  program never keeps its own copy of the rule (whatsapp_business_connector
  asked).
- **A shape names its driver** (Nick, 27 Dec 17:11): `PostShape.driver`, a
  `DriverName` from is_logbook_vocabulary, signed off with the shape, so
  the flight director addresses each grant to the driver the shape names.
- **Two ways a shape's bodies leave**, `PostShape.delivery`, sealed:
  `PostAsWebRequests` (the address and response rule, as before, now on
  the wire under `webRequests`) or `BodiesToPinnedConversation` (wire
  `toConversation: {pinned: <pin>}`): the driver hands each checked body to
  the conversation that pin names, with no web request, as xflow's driver
  does. `GrantToPost.sending` is sealed to match: `PostSentAsWebRequests`
  (`requests`, `readingRule`, `outcomeOf`, which leave `GrantToPost`) or
  `PostBodiesToConversation` (`conversation`, a `PinnedConversation`
  only the grant makes; `bodies`; and `postedAs(allow)`, the
  `PostedMessage` named by the allowing entry's id, as xflow's driver
  names the message, null unless the post is one body).
- **Text slots name their source** (Nick, 27 Dec 17:11), for approval
  cards: every `TextNode` has a `source`, a `TextSource` (`post`, `why`,
  `whatItDoes`, `change`; wire `"source"`), and a shape uses `post` or the
  card's three, never both. `GrantToPost.of` takes `ApprovedText`, sealed:
  `PostContent`, or `ApprovalCardContent {why, whatItDoes, change}`. A slot
  must hold the text its source names, so the agent's `why` can't fill the
  slot meant for the flight director's `whatItDoes`. A card slot holds its
  text WHOLE, never a run of it, since part of the account could say the
  opposite of it; and a card shape is refused unless every body it allows
  shows a non-empty `whatItDoes` and `change` (through objects, lists in order and
  templates, and through a list only when it needs an item and every item
  template shows them). A card is one message, since a tick names one: a
  card shape's `maxRequestsPerPost` is exactly 1. A card's content is
  granted only under a card shape.
  `textSlotSources(shape, content, source)` takes the source and is null
  when the content has no such text. `drawFromShape` draws no card.
- **A card shows hidden characters** (teams_connector found the hole): text
  such as "Hello" plus variation selectors, which draw as nothing, could be
  approved unseen. `ApprovalCardContent.showing(...)`, the only way to
  build one, shows every character that draws as nothing or changes how
  text reads as a mark such as `⟨U+202E⟩`, and decoding refuses a text it
  didn't. Letters, marks, digits, punctuation, symbols, a space and a line
  feed show as they are; everything else is marked. Look-alike letters
  aren't. Hebrew and Arabic words, which swap places on a screen, are kept
  in stored order in `whatItDoes` and `change` by U+200E marks around them (rule tested by slack_connector and teams_connector). A mark is longer than its character, so measure the card's texts.
- **A card's buttons carry secrets** (Nick, 27 Dec, through the
  coordinator), so a stolen platform token alone can't forge a press.
  `GrantToPost.of(cardSecrets:)` takes `ApprovalCardSecrets`, two different
  `ApprovalCardSecret`s of 32 random bytes, for a card and nothing else. A
  shape places them with `CardSecretNode` (wire `{"cardSecret":
  "approve"}` or `"refuse"`), and a card shape needs both in every body.
  Each is in a body exactly once, and nothing else in a card shape may use
  the key `cardSecret`. A drawing never sees one: it puts the node's `mark`
  there, the same JSON, and the grant sends the secret, a string, in its
  place. The grant's JSON holds them, so it must never reach the model. A
  relay records `ApprovalCardSecretSha256` instead, which
  `post_endpoint.dart` exports.
- **`ListInOrderNode`** (wire `{"listInOrder": [<template>, ...]}`): a list
  of exactly that length, each place fitting its own template in order.
  A card whose texts sit in a JSON list, as Teams' and Slack's do, needs
  it: a `ListNode` lets items repeat or go missing, so it can't promise
  that a text is shown (teams_connector asked). `drawFromShape` draws it.
- **`drawLiveTextFromShape`**: `drawFromShape` for a reply still being
  written, taking is_logbook_vocabulary's `LiveText`, which may be empty or
  blank, so a driver can show it and take it back. A `nonEmpty` slot still
  refuses empty text, and a noncharacter draws nothing, as `PostText.parse`
  refuses it. `PostText` is unchanged, so no finished post can be blank.
- **`LiveTextOutcome`** and its output, **`ReplacedLiveTexts`**: what a
  driver records for a live permission (Nick, 28 Dec): only the texts it
  showed and then replaced by one they aren't the start of, never an empty
  one, at most 128 KiB as a JSON list. `readOutcomeOfProposedAction` reads
  it as null.
- **`AnswerToPostGrant` is now `AnswerToDrawingRequest`**, and its `post`,
  and `DrawnPost`'s and `RefusedToDraw`'s, is `drawingRequest` (wire too):
  the flight director asks for a drawing before it decides, so nothing has
  been granted when a connector answers.
- Every shape's JSON changes: `driver` is required, `address` and
  `response` move under `webRequests`, and each text node needs `source`.
- **`ServerAssignedMessageId` is exported from `post_endpoint.dart`**, the
  library that reaches no decoder, from a file of its own, so the flight
  director's trusted reader can match a tick's message id to the card it
  posted.
- **`PostShape.textSlots`** (never published as 0.16.1): see below. Each
  slot now also carries its `source`.

### From the unpublished 0.16.1

- **`PostShape.textSlots`**: every text slot a body of the shape can hold,
  each once, with its escape table, `maxLength` and `nonEmpty`, reached
  through objects, lists and templates. A drawing program cuts its text
  to fit these without knowing the node kinds, so a new `BodyNode` case
  touches no connector (whatsapp_connector asked).

## 0.16.0

No platform is named in this package's code any more, so a program built
on it knows nothing about any platform when it is compiled (Nick, 22
December 16:30): adding a platform needs no release of the core.

- **`AddressSource` is gone**, replaced by **`PlatformName`**: an open,
  checked name (lowercase letters and digits in words joined by single
  hyphens, at most 32 characters), compared by equality alone.
  `AddressInExternalSystem.source` is now `.platform`, a `PlatformName`, and
  `parse` takes any well-formed platform. `PostEndpoint.platform` and
  `PostShape.platform` are `PlatformName`s; the wire forms are unchanged
  (`"platform": "slack"`). A test fails if any string in `lib` names a
  platform. A connector keeps its own platform's name as a constant in its
  own packages.
- **`StreamPositionNode`** (`{"streamPosition": {}}`) and
  **`StreamPosition`** (`{"call": <proposal id hex>, "seq": <int>}`), for
  streamed pieces (Nick, 22 December 16:04). The flight director fills the
  position in from its checked grant, never from a drawing:
  `GrantToPost.of` takes an optional `streamPosition`, and a body's
  position slot must equal it exactly. A grant's JSON carries it as
  `"streamPosition"` when there is one, and refuses an explicit null. A
  receiver orders a call's pieces by `seq`, treats a gap as missing
  preview text, and drops anything for a call once it has its whole
  answer or its end. `BodyNode` gains a case, so a `switch` naming every
  body node must handle it.
- **`drawFromShape`**: the one request body a shape with no list makes of
  a text, filled from the shape's data alone (literals, pins, each text
  slot escaped by its table, the trajectory's id, the stream position),
  or null when the shape needs a drawing program of its own, the endpoint
  doesn't fit, the text is longer than a slot, a template holds itself, or
  the body would pass checked_json's limits. What it draws,
  `GrantToPost.of` grants, so the flight director can draw a streamed
  piece with no connector program in the path.
- `EscapedText.text`: the whole escaped text.

## 0.15.1

- **`package:is_conversation_vocabulary/post_endpoint.dart` reaches no
  web response decoder again.** 0.15.0 exported `PostShape` from it,
  whose `CreationReadingRule` brought in is_web_request_vocabulary's
  response decoders and is_outcome_vocabulary, breaking the library's
  promise to code that must never decode what strangers sent. It now
  exports only `PostEndpoint` with its JSON, `AddressInExternalSystem`
  and the shape names, reaching checked_json alone. `PostShape`,
  `EscapeTable` and the rest are in the package's main library, as
  before.
- `withLineFeeds` is exported from the main library, so a drawing program
  cuts its runs from text read the way `GrantToPost.of` reads it.

## 0.15.0

Posts are drawn by a connector's own program and checked against a post
shape, data the connector declares and Nick signs off, so no core program
links a connector's code (Nick's rulings of 18 December 17:28 and 19
December 07:40 and 07:48).

- **New**: `PostShape` (with `PostAddress`, `AddressBase`, `PathSegment`,
  `BodyNode`, `EscapeTable` and `PostShapeId`), `DrawnPost`, and the names
  `PinName`, `TemplateName` and `EscapeTableName`.
- **New**: `AnswerToPostGrant`, sealed: a connector answers a granted
  post with a `DrawnPost` or a `RefusedToDraw`, whose reason is the closed
  `WhyNotDrawn` (`tooLong`, wire `too-long`; `unknownShape`, wire
  `unknown-shape`), so a post that doesn't fit its platform, or one under
  a shape the connector can't draw, is denied with a reason rather than
  left to expire.
- **`PostEndpoint` is one class**: the conversation's platform, an
  `AddressSource`, and its pinned values, made by
  `PostEndpoint.of(platform, pins)`. It names no shape: each agency's rules
  pick one of the platform's shapes (Nick, 19 December 08:48), and a shape
  declares its `platform`, so a post is granted under a shape only to an
  endpoint of the same platform. Its JSON is
  `{"platform": …, "pinned": {…}}`.
- **`GrantToPost` is one class**, made only by `GrantToPost.of(shape:, to:,
  asAccount:, trajectory:, content:, drawn:)`, which checks every body
  against the shape and every text slot as its escape table's form of a
  contiguous run of the approved text or footer. Its requests POST the
  canonical bytes of what it checked, following no redirect. Its JSON is
  `{"shape", "to", "asAccount", "content", "drawn"}`.
- **`PostedMessage` is one class**: the endpoint and the
  `ServerAssignedMessageId`. Its JSON is `{"to": …, "id": …}`.
- **Removed**: `PostsUnderWebAddress`, `PostsWithPinnedBodyFields`,
  `PinnedBodyFields`, `BodyFieldName`, `PostsThroughDriverToAddress`,
  `SendToAddress`, `GrantToPostKey`, `WebPostEndpoint`, the grant cases
  `GrantToPostUnderWebAddress`, `GrantToPostWithPinnedBody`,
  `GrantToPostThroughDriver` and `GrantToPostAsWebRequests`, the posted
  cases, `pinnedPostContentType` (now `postContentType`), and the writer
  interfaces `WritesPostRequests`, `WritesPinnedBodyPostRequests` and
  `WritesPostContentForDriver`. A linked-device post, when one is built,
  is a shape whose address is the local endpoint its session serves.
- A pinned-body message id is no longer held to Slack's `ts` alphabet:
  every id is a `ServerAssignedMessageId`, and `editPath` still refuses
  any id that could leave its segment.
- Depends on is_content_id ^0.2.1, for the shape's id.

## 0.14.0

On is_account_vocabulary ^0.2.0, which replaces is_sign_in_vocabulary, and
is_web_request_vocabulary ^0.13.0, which moved to it: "sign-in" is gone
from this package, in the Dart API and on the wire.

- `GrantToPost.asSignIn` (and the `asSignIn:` argument of each grant's
  factory) is now `asAccount`, an `Account`, and the JSON field
  `asSignIn` is now `asAccount`. A grant still writing `asSignIn` is
  refused.
- A refused account reads `` `granted.asAccount` is not an account ``.

## 0.13.1

- **`PostText.parse` returns null for text JSON can't carry**: a lone
  surrogate or a noncharacter (U+FFFE, U+FDD0 and the rest). Until now it
  accepted such text and the failure came later, when the post was
  written (`encodePostContent` threw), so a post that couldn't be written
  could be built. Text the agent sends is refused for such a character,
  never changed; a caller that would rather send the rest calls
  checked_json's `replaceNonInterchangeCharacters` first.
- **`PinnedBodyFields.pinning` returns null** when a pinned value holds
  such a character, for the same reason.
- Nothing read from JSON is newly refused: checked_json already refuses
  such text there.

## 0.13.0

Breaking: on checked_json 0.7, received text has a type, and the verdict
on a shown message moves here.

- **`ReceivedText`** holds text from something that already happened:
  `UserSaid.text`, `Edited.text`, `Quote.preview` and
  `UnknownAuthor.displayName` (all were `String`). The only way to build
  one is `ReceivedText.withBadCharactersReplaced(raw)`, which puts U+FFFD
  in place of each lone surrogate and noncharacter and keeps everything
  else, so one odd character in a person's message never stops it
  reaching the agent. Every `ReceivedText` can be written as JSON. Read
  the string back as `.text`; printing one gives its length, never the
  text. Ids and a post's text still refuse such characters: a post is
  text the agent sends, not text that happened.
- **`VerdictOnShownMessage`** (`ApprovedVerdict`, `HeldOffVerdict`,
  `ProposedCorrectionVerdict`) moves here from `is_annotation_shapes`
  0.8.1, with the same shapes and JSON. Import it from
  `is_conversation_vocabulary`. `ProposedCorrectionVerdict.inputs` is a
  `Map<InputFieldId, ReceivedText>` (was `Map<String, String>`): each
  value is what a person typed, so it is kept with U+FFFD in place of a
  bad character; each key is an `InputFieldId`, the id the card gave the
  field (1 to 255 printable ASCII characters), made only by `parse`.
  is_annotation_shapes 0.8.1 still exports the same names, so a package
  that imports both must leave is_annotation_shapes, or `hide` the
  verdict from it, in the same move.
- **checked_json ^0.7.5** (from ^0.6.0). Keys are written sorted, so the
  encoded text of every value here changes order; its meaning doesn't.
  A refusal names a field's position in sorted order.
- **is_node_vocabulary ^0.1.0** in place of `is_shapes` (renamed; only the
  import changes), **is_outcome_vocabulary ^0.5.0**,
  **is_web_address_vocabulary ^0.4.0** and
  **is_web_request_vocabulary ^0.12.0**.
- Refusal phrases are checked_json's constant `WantedPhrase`s.

## 0.12.0

Breaking: the agent's outgoing message is a post, not a reply. It need
not answer anything, and people reply to the agent too. The old names are
gone; move to `^0.12.0` and rename:

| Was | Now |
| --- | --- |
| `ReplyEndpoint`, `encodeReplyEndpoint`, `decodeReplyEndpoint` | `PostEndpoint`, `encodePostEndpoint`, `decodePostEndpoint` |
| `ReplyEndpointCase`, `WebReplyEndpoint` | `PostEndpointCase`, `WebPostEndpoint` |
| `RepliesUnderWebAddress`, `RepliesWithPinnedBodyFields`, `RepliesThroughDriverToAddress` | `PostsUnderWebAddress`, `PostsWithPinnedBodyFields`, `PostsThroughDriverToAddress` |
| `PinnedBodyFields.replyBody` | `PinnedBodyFields.postBody` |
| `ReplyText`, `encodeReplyText`, `decodeReplyText` | `PostText`, `encodePostText`, `decodePostText` |
| `ReplyContent`, `encodeReplyContent`, `decodeReplyContent` | `PostContent`, `encodePostContent`, `decodePostContent` |
| `GrantedReplyKey` | `GrantToPostKey` |
| `package:is_conversation_vocabulary/reply_endpoint.dart` | `package:is_conversation_vocabulary/post_endpoint.dart` |

No JSON key or case string named a reply, so the wire is unchanged.
Refusal messages say "post" where they said "reply".

The post requests also move here from `is_airlock_api` 0.43.0, its last
version, already under their new names: a post is a conversation action
that travels as web requests, and its endpoints already live here.

- `WritesPostRequests<E>`, `WritesPinnedBodyPostRequests` and
  `WritesPostContentForDriver` (were `WritesReplyRequests<E>`,
  `WritesPinnedBodyReplyRequests` and `WritesReplyContentForDriver`):
  what a chat module implements to draw a post for its kind of endpoint,
  and the `CreationReadingRule` its responses are read by.
- `GrantToPost` (was `GrantedReply`), sealed: `GrantToPostAsWebRequests`,
  itself sealed over `GrantToPostUnderWebAddress` and
  `GrantToPostWithPinnedBody`, and `GrantToPostThroughDriver`. Each is
  made only by its `of` from what its writer drew; a post sent as web
  requests has its `requests`, `readingRule` and `outcomeOf` for what they
  posted. Fewer outcomes than requests is a post that stopped partway,
  unless the reading rule found that nothing ran, which is returned as
  `NothingRan`; more is a fault in the driver, an `ArgumentError`.
  `pinnedPostContentType` (was `pinnedReplyContentType`) is the content
  type of every pinned-body post. A post under a web address is granted
  only as POSTs: a writer that draws a PUT, PATCH or DELETE gets no grant.
- `GrantToPost.toJson` and `GrantToPost.fromJson` write and read the
  grant as the logbook holds it, with the keys `is_airlock_api` wrote and
  `readingRule` required. `fromJson` rebuilds the grant through its
  case's `of`, so a grant `is_airlock_api` accepted and an `of` here
  refuses, such as a PUT under a web address, is refused; it refuses by
  path like every other decoder here. It reads a post through a driver
  too. `GrantToPostAsWebRequests.fromJson` reads only a post sent as web
  requests and refuses one through a driver at its `to`, so a decision
  that sends only web requests holds that type and needs no check of its
  own.
- New dependencies: `is_web_request_vocabulary` ^0.11.0,
  `is_sign_in_vocabulary` ^0.1.4 and `is_outcome_vocabulary` ^0.4.0, each
  on import admission's pure list.

## 0.11.0

Breaking: every decoder reads a checked_json value and refuses with the
path its read took, and an address's source is a closed set. Move to
`^0.11.0`.

- `decodeReplyEndpoint`, `decodePostedMessage`, `decodePinnedBodyFields`,
  `decodeReplyContent`, `decodeReplyText` and `decodeSendToAddress` take
  the `JsonValue` they read. Their `field` parameter is gone. Read your own
  field by a literal key, `r.value('replyEndpoint')` inside `strictly`,
  and hand that on; a plain value goes through `JsonValue.parse(x)`, and
  wire text through `JsonValue.decode(text)`. A refusal's path starts
  with the steps your read took, so reach the value by literal keys,
  never by a key the sender sent, as the `field` you passed before had to
  hold no sender text.
- A refusal is a `JsonFieldException` in checked_json's wording, naming
  the whole path to the fault: `` `replyEndpoint.addressPrefix.origin` is
  not an origin `` where 0.10 said `replyEndpoint.addressPrefix: not an
  address prefix`. A key the decoder doesn't read is refused by count,
  `` `replyEndpoint` is not limited to the fields its decoder reads (1
  more) ``, and a name in `mustEqual` by position, `mustEqual{2}`.
- `UserSaid.fromJson`, `Quote.fromJson`, `QuotedAuthor.fromJson` and
  `WhatChanged.fromJson` refuse the same way. Their signatures are
  unchanged.
- `AddressSource`: `teams`, `slack`, `whatsapp`, `whatsappLinked` (written
  `whatsapp-linked`) and `github`, each holding its `prefix`.
  `AddressInExternalSystem.parse` returns null for any other source, and
  `source` says which one an address has. Code that read addresses from
  config or test fixtures with another source, such as `test:chat`, now
  gets null there: at a service's startup, that is a refusal to start.
- `KnownAuthor.shapeName` and `UnknownAuthor.shapeName` name their shapes.

## 0.10.0

Breaking: `GrantedReplyKey.parse` reads only 64 lower-case hex digits,
the way the enforcer writes the proposal entry id it sets the key from.
Anything else, including upper-case hex or a `sha256:` prefix, is null,
and a `SendToAddress` carrying it is refused as `not a granted reply key`.
No package outside this one made a key when this was released.

A key can no longer hold a control character, so it prints as itself:
`GrantedReplyKey(9f86…0a08)` with all 64 digits, not its length.

## 0.9.0

Breaking only for code that reads a printed form. No wire form or refusal
message changed.

`ReplyText` and `GrantedReplyKey` print their length, never their text:
`ReplyText(code points: 16)`, `GrantedReplyKey(code points: 4)`. Either
can hold a control character, an escape sequence or a direction override,
and any log line that printed one carried it. `ReplyContent` and
`SendToAddress` print their parts the same way. Read `.value` for the text
itself; no consumer read the printed form when this was released.

`SourceMessageId.parse`'s doc names every way its id leaves the type.

## 0.8.0

Breaking only in its dependencies: on `is_web_address_vocabulary` ^0.3.0.
No type or wire form here changed.

Two refusal messages are more exact. A reply endpoint or posted message
whose `origin` is missing or not a string said `<field>.origin: not a
string`, and now says `<field>.origin: not an origin`. Any fault inside an
`addressPrefix` now says `<field>.addressPrefix: not an address prefix`,
not which part of it was wrong.

## 0.7.0

Breaking only in its dependencies: on `checked_json` ^0.6.0 and
`is_shapes` ^0.8.0. No type, wire form or refusal message here changed.

## 0.6.0

Breaking. Every pinned-body reply endpoint can be sent to, and a source
message id is printable ASCII.

Deploy together: modules and the airlock on 0.6.0 go out in one window,
on a new logbook.

- `PinnedBodyFields.pinningOnly` is removed. `textField` is a
  `BodyFieldName`, never null, and `replyBody(text)` returns a
  `JsonObject`, never null, so a reply granted to a pinned endpoint can
  always be built. A conversation whose text goes in a nested field, as
  WhatsApp Cloud's `text.body` does, has no reply endpoint: its module
  emits none. A pinned form with `"textField": null`, which 0.5.x wrote
  for a conversation pinned only, is refused.
- `SourceMessageId.parse` takes 1 to 512 printable ASCII characters other
  than space, where it took any text without whitespace. A control
  character, a bidirectional override or an escape sequence no longer gets
  in, and `toString` can't print one. A module that builds its id with
  `parse(...)!` from parts it checks only for whitespace must check them
  against this alphabet and length too.
- `PinnedBodyFields.toString` prints the pinned names and the text field,
  never a pin's value, since a value is any string.

## 0.5.1

- `editPath(postedTo, id)`: the path that edits a posted message, the
  path the post was sent to plus `/` and the server's id. Null when the
  id isn't 1 to 256 of `A`-`Z`, `a`-`z`, `0`-`9`, `_` or `-`, or the
  posted path is the bare origin, ends in `/`, has a query, or has a
  segment that, percent-decoded, holds `/`, `\`, `?` or `#` or is a dot
  segment, which a server that decodes before routing reads as
  structure. An id
  outside that alphabet is still recorded as `ServerAssignedMessageId`
  but can't be edited: nothing in the alphabet decodes into a separator,
  query or dot segment at any server, so the edit stays one segment
  under the granted post path. Additive: no wire form changes.

## 0.5.0

Breaking. A reply to a pinned-body endpoint is built from its text alone,
and every form is read only as this version writes it.

Deploy together: a module on 0.5.0 writes pinned endpoints with
`textField`, which an enforcer on an earlier version refuses. Modules on
0.5.0 and an airlock on 0.5.0 go out in one window, on a new logbook.

- `PinnedBodyFields` holds its pins and an optional `textField`, the
  one field a reply's text goes in. The pins are read with
  `pinned(BodyFieldName)` and `pins`; the `mustEqual` map is no longer
  public, since a `String` lookup on it compiled and answered null, and a
  spread of it into JSON compiled and threw. Made by `pinning(mustEqual,
  textField:)`, or `pinningOnly(mustEqual)` for a conversation this
  version can't send to (WhatsApp's, whose text goes in the nested
  `text.body`). `replyBody(text)` builds the only
  body a reply is sent with: the pins and the text, nothing else. `of`,
  `allowingOnly`, `others`, `OtherBodyFields`, `AnyOtherFieldsExcept` and
  `OnlyTheseOtherFields` are removed.
- Field names are a `BodyFieldName`: a letter or `_`, then up to 63
  letters, digits or `_`.
- `RepliesWithPinnedBodyFields.admitsBody` and
  `WebReplyEndpoint.redirectsStayUnder` are removed: no writer authors a
  pinned request, and the enforcer picks a reply's redirect rule from the
  endpoint's case. `admitsAddress` moves from `WebReplyEndpoint` to
  `RepliesUnderWebAddress`, the one case it confines.
- `PostedWithPinnedBodyFields` keeps its whole `endpoint` (origin, path
  and pins), not only the pins, so two sending numbers' messages to one
  chat are told apart. Its JSON gains `origin` and `path`.
- `ServerAssignedMessageId` is 1 to 256 printable ASCII characters with no
  space. It used to admit control characters, text direction overrides
  and any length.
- The pinned fields' JSON is `{"mustEqual": {…}, "textField": <name> or
  null}`, with `textField` always written, so no earlier form matches it.
  `onlyOtherFields`, `mustBeAbsent`, a pinned object with no `textField`
  and the `in-slack-conversation` case are refused, along with every
  earlier form: a logbook entry records the code that wrote it, so an
  earlier logbook is replayed under its own version, and the upgrade
  starts a new one.
- `UserSaid` and `Quote` read their ids with `checked_json`'s `parsed`,
  with the same refusals as before.

## 0.4.0

Breaking, though no type here changes: what decodes does.

- Depends on `is_web_address_vocabulary` ^0.2.0 (from ^0.1.2). Its `Origin`
  keeps a host in the URL Standard's form, so two spellings of one site
  are equal, and `Origin.parse` refuses more: a non-decimal port, a
  non-ASCII domain, a domain with a trailing dot. An endpoint or posted
  message whose stored origin 0.2.0 refuses no longer decodes. A minor
  release, so a dependent takes the stricter reading only by moving its
  range, not on its next `pub upgrade`.

## 0.3.3

- Depends on `is_shapes` ^0.7.0 (from ^0.6.2). This package takes only
  `ActorId` from it, which 0.7.0 leaves unchanged, so nothing this package
  exposes changes, and the JSON it reads and writes is the same.

## 0.3.2

- No refusal repeats what it refused. A `FormatException` from any decoder
  here names the field and what was wrong with it, never the value or the
  key: an unknown `shape` or `case`, a key a decoder doesn't read, and a
  `mustEqual` value that isn't a string used to be quoted, and a sender
  chooses all of them. So were the sender's keys in `checked_json`'s
  refusal of a map nested too deep or holding a non-JSON value, which the
  `decode*` functions now refuse again, naming only their field. Each
  exception's `source` is null. What was wrong is one of a closed set of
  reasons, so no message can carry other text. Messages change wording (an
  unknown key is now "carries a key not expected here", a bad id
  `endpoint.address: not an address in an external system`); the exception
  types, and the JSON read and written, do not.
- `GrantedReplyKey`'s docs say the enforcer sets it from the proposal
  entry's id. They said the grant entry's, but a decision decided again
  can be written with different content, so its id can change.
- `missionAddress`'s docs no longer name the programs that call it.

## 0.3.1

- Depends on `checked_json` ^0.5.0 (from ^0.4.0) and `is_shapes` ^0.6.2.
  `checked_json` 0.5.0 only adds to its API, so nothing this package
  exposes changes, and the JSON it reads and writes is the same.

## 0.3.0

- Breaking: `origin`, `admitsAddress` and `redirectsStayUnder` move from
  `ReplyEndpoint` to a new sealed `WebReplyEndpoint`, which
  `RepliesUnderWebAddress` and `RepliesWithPinnedBodyFields` now extend.
  Code that reads them off a bare `ReplyEndpoint` matches on
  `WebReplyEndpoint` first. A `switch` over `ReplyEndpoint` or
  `PostedMessage` needs an arm for the new case.
- `RepliesThroughDriverToAddress(address)`: replies a driver sends to an
  `AddressInExternalSystem` over its service's own protocol, with no web
  request, as a WhatsApp linked device does. JSON:
  `{"case": "through-driver-to-address", "address": <address>}`.
- `PostedThroughDriverToAddress`: the message such a reply posted, made
  by `answering` the endpoint with its `SourceMessageId`. JSON:
  `{"case": "through-driver-to-address", "address": <address>, "id": <id>}`.
- `SendToAddress`: the pieces of a reply, in order, that a driver sends to
  a `RepliesThroughDriverToAddress` endpoint's address, each as a message
  of its own, with the `GrantedReplyKey` of the granted reply it is. It is
  made only by `answering(endpoint, key, pieces)`, which returns null for
  no pieces, so its address is the endpoint's, it always has a key, and it
  is never empty. JSON: `{"address": <address>, "key": <key>,
  "pieces": [<text>, ...]}`, which the decoder refuses without a key, with
  no pieces, or with a blank one.
- `GrantedReplyKey`: equal exactly when two sends carry the same granted
  reply, including when the enforcer decides it again after a crash. The
  enforcer sets it from the proposal entry's id; a driver that
  chooses its own message ids derives each from the key and the piece's
  index, so sending the same reply again reuses them. Made only by
  `parse`: non-empty, no whitespace.
- `package:is_conversation_vocabulary/reply_endpoint.dart` now also
  exports `AddressInExternalSystem`, `missionAddress` and `SendToAddress`,
  so a driver can read its input without loading a decoder of what
  strangers sent.
- Rollout: a reader still on 0.2.x refuses a logbook entry with the new
  case. Move every reader to ^0.3.0 before any module or driver writes it.

## 0.2.1

- `AddressInExternalSystem`, an address in an external system such as a
  Teams chat or a Slack channel, moved here unchanged from
  is_docking_station_api, since flight rules, the airlock and the docking
  station all name it.
- `missionAddress(address:, containingAddress:)`: the address of the
  mission an address belongs to, the one it sits inside or else itself.

## 0.2.0

- Breaking: no case of `ReplyEndpoint` or `PostedMessage` names a chat
  service. There are two ways a reply is kept to its conversation, and one
  case for each:
  - `RepliesUnderWebAddress`, unchanged: by the web address it is sent to,
    as Teams takes replies.
  - `RepliesWithPinnedBodyFields`, replacing `RepliesInSlackConversation`:
    by fields its body must carry. It admits exactly one `path` on its
    `origin`, with no query, and `admitsBody` passes a request only when it
    is sent as `application/json` (at most `charset=utf-8`) and its body,
    read refusing a repeated key, holds every field of its
    `PinnedBodyFields.mustEqual` as exactly that string, and other fields
    only as its `OtherBodyFields` allow: `AnyOtherFieldsExcept` names
    fields that must be absent (`PinnedBodyFields.of(…, mustBeAbsent:)`),
    such as `thread_ts` for a reply at a channel's top level or a second
    field a service would also read a recipient from;
    `OnlyTheseOtherFields` allows no field it doesn't name
    (`PinnedBodyFields.allowingOnly(…, otherFields:)`), so one a service
    adds later, or one such as Slack's `reply_broadcast` that reaches past
    the pin, can't get through. Slack pins `channel` and
    `thread_ts` at `/api/chat.postMessage`; WhatsApp pins
    `messaging_product`, `recipient_type` and `to` at
    `/<version>/<number id>/messages`. A form-encoded body or a query is
    refused, since a service may read the conversation from either.
  - `PostedWithPinnedBodyFields { pinned, id }`, replacing
    `PostedInSlackConversation`. `id` is a `ServerAssignedMessageId`,
    which the sending module reads back into its own type.
- `SlackChannelId` and `SlackMessageTimestamp` are gone: a module keeps
  its service's ids on its own side.
- A logbook written before 0.2.0 still reads: each
  `"case": "in-slack-conversation"` endpoint or posted message decodes as
  the pinned case it meant (`/api/chat.postMessage`, pinning `channel`, and
  `thread_ts` when there was one or as absent when there wasn't). Only the new cases are written.
- `ReplyEndpoint.origin`: the site every case's replies are sent to, so
  code that needs only the site needn't switch over the cases.
- `ConversationKind`: what kind of conversation a message came from, in
  terms no one chat service owns: `oneToOne`, `groupChat`,
  `publicChannel`, `privateChannel`, or `notKnown` when the module can't
  tell. `notKnown` is a case, not a null, so whoever decides where an
  agent may answer has to decide it. Its JSON is `wire`, read back with
  `parse`.
- Breaking: depends on `checked_json` ^0.4.0, whose `JsonObject` is a
  class that can't be changed, not an extension type. A package that
  hands this one a `JsonObject` must be on ^0.4.0 too. Every `toJson`
  still returns a `JsonObject`, now never a `const` one, and the JSON is
  byte for byte the same.
- `package:is_conversation_vocabulary/reply_endpoint.dart` reaches
  `src/reply_endpoint_case.dart` where it reached
  `src/conversation_kind.dart`: the same internal enum of JSON cases,
  renamed `ReplyEndpointCase`. A guard that pins that library's imports by
  file needs the new name. No new package is reached.

## 0.1.1

- New library `package:is_conversation_vocabulary/reply_endpoint.dart`:
  `ReplyEndpoint` and its JSON alone, for code that must not load a
  decoder of what strangers sent. It reaches none of `UserSaid`, `Quote`
  or `WhatChanged`; a test pins exactly which files and packages it
  reaches.

## 0.1.0

- `is_conversation_shapes` and `is_conversation_reply_vocabulary` as one
  package, `is_conversation_vocabulary`. Both held one conversation's
  types, and each declared a `ReplyText`.
- From `is_conversation_shapes` 0.8.3: `UserSaid`, `SourceMessageId`,
  `Quote`, `QuotedAuthor` (`KnownAuthor`, `UnknownAuthor`) and
  `WhatChanged` (`Edited`, `Deleted`, `Restored`), with the same
  constructors, `fromJson`, `toJson`, `shapeName` and `shapeNames`, and
  byte-identical JSON.
- Not moved, since nothing built them: shapes' `ReplyText` node,
  `ReplyChunk`, `UserSaidChanged` and `AgentName`. The one `ReplyText` is
  the reply's checked text.
- From `is_conversation_reply_vocabulary` 0.1.0: everything, unchanged.
- Depends on `is_shapes` ^0.6.0, imported for `ActorId` alone; a test
  refuses any wider import or a re-export.
- Depends on `checked_json` ^0.3.0. Decode wire text with its
  `decodeJsonRefusingDuplicateKeysAndUnsafeIntegers` before any decoder
  here.

The entries below are `is_conversation_reply_vocabulary`'s.

## is_conversation_reply_vocabulary 0.1.0

- `is_reply_vocabulary` 0.2.1 under the name
  `is_conversation_reply_vocabulary`, unchanged: the same types,
  functions and JSON. "Reply" alone could be read as an HTTP
  response or a model's output; this package is about a message posted
  back into an external chat conversation. `is_reply_vocabulary` is
  discontinued at 0.2.1 and nothing re-exports it, so its types and these
  are different types: a package moves its dependency and every import in
  one change.

The entries below are `is_reply_vocabulary`'s.

## is_reply_vocabulary 0.2.1

- New: `ReplyEndpoint.admitsAddress(to, path)`, whether a request goes
  to an address the endpoint's replies are sent to, as one rule for
  every case. `RepliesUnderWebAddress` admits what its prefix covers.
  `RepliesInSlackConversation` admits exactly
  `RepliesInSlackConversation.postMessagePath` (`/api/chat.postMessage`)
  on its own origin, so no other Slack method, such as `chat.delete`, is
  reachable. It checks the address only: a Slack address is the same for
  every conversation.
- New: `ReplyEndpoint.redirectsStayUnder`, the path prefix a redirect of
  an admitted request must stay under: the prefix for a web address,
  `/api/` for Slack. It bounds redirects only, never what a reply may
  reach.
- New: `ReplyContent`, a reply's `ReplyText` and an optional footer, with
  `encodeReplyContent` / `decodeReplyContent`.
- No JSON changes.

## is_reply_vocabulary 0.2.0

- Breaking: `encodeReplyEndpoint` and `encodePostedMessage` return a
  `checked_json` `JsonObject` instead of a `Map<String, Object?>`. The
  JSON they write is unchanged, byte for byte; `jsonEncode` writes a
  `JsonObject` as it is. A caller that put the result inside another map
  or list needs no change. One that read it by key, spread it or added to
  it reads it through a reader, `raw`, `withFields` or `without` instead.

## is_reply_vocabulary 0.1.2

- `decodeReplyEndpoint` and `decodePostedMessage` read their object
  through `checked_json`'s `JsonObject` instead of a map read by key.
  They take, accept, refuse and say the same things as before.

## is_reply_vocabulary 0.1.1

- New: `ReplyText`, a reply's text, made only by `parse`, which returns
  null for text of only whitespace or Unicode format characters (Cf, such
  as U+200B) and otherwise keeps it exactly, untrimmed. It has no length limit. With `encodeReplyText` /
  `decodeReplyText`, a plain JSON string.

## is_reply_vocabulary 0.1.0

- `ReplyEndpoint`, `RepliesUnderWebAddress`, `RepliesInSlackConversation`,
  `SlackChannelId`, `encodeReplyEndpoint` and `decodeReplyEndpoint` moved
  from `is_docking_station_api` 0.5.0, so a package that needs where a
  reply goes, such as `is_effects`, doesn't depend on the docking station.
  The JSON they write is unchanged, byte for byte.
- `SlackThreadTimestamp` is now `SlackMessageTimestamp`: a Slack `ts`
  names any message, and a thread is named by its root message's. The
  field on `RepliesInSlackConversation` is still `thread`, and its JSON
  key is still `"thread"`.
- New: `PostedMessage`, the message a reply posted, with
  `PostedUnderWebAddress` (an `AddressPrefix` and a
  `ServerAssignedMessageId`) and `PostedInSlackConversation` (a
  `SlackChannelId` and a `SlackMessageTimestamp`), each made by
  `answering(endpoint, id)` so its conversation is the endpoint's, and
  `encodePostedMessage` / `decodePostedMessage`, as strict as the
  endpoint pair.
