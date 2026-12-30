// Shapes like the ones Slack, WhatsApp Cloud and Teams declare, read from
// their JSON as the flight director reads a signed-off shape.
import 'package:checked_json/checked_json.dart';
import 'package:is_account_vocabulary/is_account_vocabulary.dart';
import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:is_node_vocabulary/is_node_vocabulary.dart'
    show EntryId, TrajectoryId;
import 'package:is_web_request_vocabulary/is_web_request_vocabulary.dart';

final hart = Account.parse('hart-bot')!;
final trajectory = TrajectoryId.parse('a' * 64)!;
final otherTrajectory = TrajectoryId.parse('c' * 64)!;
final drawingRequest = EntryId.parse('b' * 64)!;

JsonPath pathOf(List<Object> steps) => JsonPath([
  for (final step in steps)
    switch (step) {
      final int index => JsonIndex.of(index)!,
      final String key => JsonKey(JsonFieldName.parse(key)!),
      _ => throw ArgumentError.value(step),
    },
]);

/// Slack's: only 429 a refusal, a 2xx `"ok": false` a refusal only for
/// `channel_not_found`, the id at `ts`.
final slackReadingRule = CreationReadingRule.of(
  refusingStatuses: [RefusingStatus.parse(429)!],
  okField: OkField(
    pathOf(['ok']),
    reason: ReasonField(
      pathOf(['error']),
      refusedWhen: [SiteReason.parse('channel_not_found')!],
    ),
  ),
  createdAt: pathOf(['ts']),
)!;

/// Teams': every 4xx a refusal, the id at `id`.
final teamsReadingRule = CreationReadingRule.of(
  refusingStatuses: [
    for (var code = 400; code < 500; code++) RefusingStatus.parse(code)!,
  ],
  createdAt: pathOf(['id']),
)!;

/// How one of a card's texts is written.
Map<String, Object?> style({
  String escape = 'slack',
  int maxLength = 4000,
  int? wrapEvery,
}) => {'escape': escape, 'maxLength': maxLength, 'wrapEvery': ?wrapEvery};

/// The agent's reason, a field's label and its value, in a card.
Map<String, Object?> why([Map<String, Object?>? as]) => {'why': as ?? style()};
const label = {'fieldLabel': <String, Object?>{}};
Map<String, Object?> value([Map<String, Object?>? as]) => {
  'fieldValue': as ?? style(),
};

/// [show] for each of a card's fields in [of].
Map<String, Object?> eachField(String of, [List<Object?>? show]) => {
  'eachField': {
    'of': of,
    'show': show ?? [label, value()],
  },
};

/// The web driver, as a shape names the driver that carries its posts.
const webDriver = 'web-driver';

/// Exactly [value], in a message our side writes.
Map<String, Object?> fixed(Object? value) => {'fixed': value};

/// A place for a connector's contents.
Map<String, Object?> place(
  String name, {
  String takes = 'json',
  bool mayBeLeftOut = false,
}) => {
  'place': {'name': name, 'takes': takes, 'mayBeLeftOut': mayBeLeftOut},
};

/// [json], a post's or live text's shape, with [body] for its body.
Map<String, Object?> withBody(
  Map<String, Object?> json,
  Map<String, Object?> body,
) => {
  ...json,
  if (json.containsKey('liveText'))
    'liveText': {'body': body}
  else if (json.containsKey('notice'))
    'notice': {'body': body}
  else
    'post': {'body': body, 'maxRequestsPerPost': 3},
};

OrdinaryPostShape postShape(Map<String, Object?> json) =>
    switch (PostShape.fromJson(JsonValue.parse(json))) {
      final OrdinaryPostShape shape => shape,
      ApprovalCardShape() ||
      NoticeShape() ||
      AnsweredCardShape() ||
      LiveTextShape() => throw ArgumentError.value(json, 'json', 'not a post'),
    };

ApprovalCardShape approvalCardShape(Map<String, Object?> json) =>
    switch (PostShape.fromJson(JsonValue.parse(json))) {
      final ApprovalCardShape shape => shape,
      OrdinaryPostShape() ||
      NoticeShape() ||
      AnsweredCardShape() ||
      LiveTextShape() => throw ArgumentError.value(json, 'json', 'not a card'),
    };

LiveTextShape liveTextShape(Map<String, Object?> json) =>
    switch (PostShape.fromJson(JsonValue.parse(json))) {
      final LiveTextShape shape => shape,
      AnsweredCardShape() ||
      OrdinaryPostShape() ||
      NoticeShape() ||
      ApprovalCardShape() => throw ArgumentError.value(
        json,
        'json',
        'not live text',
      ),
    };

Map<String, Object?> object(Map<String, Object?> fields) => {'object': fields};

Map<String, Object?> slackShapeJson() => {
  'platform': 'slack',
  'driver': webDriver,
  'webRequests': {
    'address': {
      'base': {'literal': 'https://slack.com/api/'},
      'segments': [
        {'literal': 'chat.postMessage'},
      ],
    },
    'response': slackReadingRule.toJson(),
  },
  'post': {
    'body': object({
      'channel': {'pinned': 'channel'},
      'thread_ts': {'pinned': 'thread_ts'},
      'text': place('text', takes: 'text'),
      'unfurl_links': fixed(false),
    }),
    'maxRequestsPerPost': 3,
  },
};

final slackShape = postShape(slackShapeJson());

final slackEndpoint = PostEndpoint.of(PlatformName.parse('slack')!, {
  PinName.parse('channel')!: 'C123',
  PinName.parse('thread_ts')!: '1700000000.000100',
})!;

Map<String, Object?> whatsAppShapeJson() => {
  'platform': 'whatsapp',
  'driver': webDriver,
  'webRequests': {
    'address': {
      'base': {'literal': 'https://graph.facebook.com/'},
      'segments': [
        {'literal': 'v27.0'},
        {'pinned': 'phone_number_id'},
        {'literal': 'messages'},
      ],
    },
    'response': CreationReadingRule.of(
      refusingStatuses: [RefusingStatus.parse(400)!],
      createdAt: pathOf(['messages', 0, 'id']),
    )!.toJson(),
  },
  'post': {
    'body': object({
      'messaging_product': fixed('whatsapp'),
      'recipient_type': {'pinned': 'recipient_type'},
      'to': {'pinned': 'to'},
      'type': fixed('text'),
      'text': object({
        'body': place('text', takes: 'text'),
        'preview_url': fixed(false),
      }),
    }),
    'maxRequestsPerPost': 10,
  },
};

final whatsAppShape = postShape(whatsAppShapeJson());

final whatsAppEndpoint = PostEndpoint.of(PlatformName.parse('whatsapp')!, {
  PinName.parse('phone_number_id')!: '106540352242922',
  PinName.parse('recipient_type')!: 'individual',
  PinName.parse('to')!: '61400000001',
})!;

/// Teams': one card, whose blocks are the connector's, with a button that
/// closes the trajectory on the last message.
Map<String, Object?> teamsShapeJson() => {
  'platform': 'teams',
  'driver': webDriver,
  'webRequests': {
    'address': {
      'base': {
        'pinned': 'serviceUrl',
        'within': ['https://smba.trafficmanager.net/'],
      },
      'segments': [
        {'literal': 'v3'},
        {'literal': 'conversations'},
        {'pinned': 'conversation'},
        {'literal': 'activities'},
      ],
    },
    'response': teamsReadingRule.toJson(),
  },
  'post': {
    'body': object({
      'type': fixed('message'),
      'attachments': {
        'list': [
          object({
            'contentType': fixed('application/vnd.microsoft.card.adaptive'),
            'content': object({
              'type': fixed('AdaptiveCard'),
              'version': fixed('1.5'),
              'body': place('blocks'),
              'actions': {
                'onLastMessageOnly': {
                  'list': [
                    object({
                      'type': fixed('Action.Execute'),
                      'title': fixed('Close trajectory'),
                      'data': object({
                        'trajectory': {'trajectory': <String, Object?>{}},
                      }),
                    }),
                  ],
                },
              },
            }),
          }),
        ],
      },
    }),
    'maxRequestsPerPost': 10,
  },
};

final teamsShape = postShape(teamsShapeJson());

final teamsEndpoint = PostEndpoint.of(PlatformName.parse('teams')!, {
  PinName.parse('serviceUrl')!: 'https://smba.trafficmanager.net/au/',
  PinName.parse('conversation')!: '19:abc@thread.v2',
})!;

/// A Slack message whose text is [text], to the conversation on record.
JsonObject slackBody(String text) => JsonObject.of({
  'channel': 'C123',
  'thread_ts': '1700000000.000100',
  'text': text,
  'unfurl_links': false,
});

/// A Teams message whose card holds [blocks], and the close menu when it is
/// the [last].
JsonObject teamsBody(List<Object?> blocks, {required bool last}) =>
    JsonObject.of({
      'type': 'message',
      'attachments': [
        {
          'contentType': 'application/vnd.microsoft.card.adaptive',
          'content': {
            'type': 'AdaptiveCard',
            'version': '1.5',
            'body': blocks,
            if (last)
              'actions': [
                {
                  'type': 'Action.Execute',
                  'title': 'Close trajectory',
                  'data': {'trajectory': trajectory.hex},
                },
              ],
          },
        },
      ],
    });

/// What goes in each place of one message.
MessageContents contents(Map<String, Object?> places) => MessageContents({
  for (final MapEntry(:key, :value) in places.entries)
    PlaceName.parse(key)!: JsonValue.parse(value),
});

DrawnPost drawn(List<Map<String, Object?>> messages, {TrajectoryId? by}) =>
    DrawnPost.of(
      trajectory: by ?? trajectory,
      drawingRequest: drawingRequest,
      contents: messages.map(contents).toList(),
    )!;

OrdinaryPostGrant? grantPost(
  OrdinaryPostShape shape,
  PostEndpoint to,
  List<Map<String, Object?>> messages, {
  TrajectoryId? drawnBy,
}) => OrdinaryPostGrant.of(
  shape: shape,
  to: to,
  asAccount: hart,
  trajectory: trajectory,
  drawn: drawn(messages, by: drawnBy),
);

PostContent content(String text, {String? footer}) => PostContent(
  text: PostText.parse(text)!,
  footer: footer == null ? null : PostText.parse(footer),
);

final xflowEndpoint = PostEndpoint.of(PlatformName.parse('xflow')!, {
  PinName.parse('conversation')!: '7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
})!;

/// xflow's post as a body its own driver hands to the pinned conversation,
/// with no web request.
Map<String, Object?> conversationShapeJson() => {
  'platform': 'xflow',
  'driver': 'xflow-driver',
  'toConversation': {'pinned': 'conversation'},
  'post': {
    'body': object({
      'kind': fixed('posted'),
      'text': place('text', takes: 'text'),
      'footer': place('footer', takes: 'text', mayBeLeftOut: true),
    }),
    'maxRequestsPerPost': 1,
  },
};

final conversationShape = postShape(conversationShapeJson());

/// A reply while it is written, to the same conversation.
Map<String, Object?> liveShapeJson() => {
  'platform': 'xflow',
  'driver': 'xflow-driver',
  'toConversation': {'pinned': 'conversation'},
  'liveText': {
    'body': object({
      'kind': fixed('liveText'),
      'text': place('text', takes: 'text'),
    }),
  },
};

final liveShape = liveTextShape(liveShapeJson());

/// A notice that something was refused, to the same conversation: xflow is
/// told whether the turn ends.
Map<String, Object?> noticeShapeJson() => {
  'platform': 'xflow',
  'driver': 'xflow-driver',
  'toConversation': {'pinned': 'conversation'},
  'notice': {
    'body': object({
      'kind': {
        'whetherTurnEnds': {'ends': 'posted', 'goesOn': 'refusedAlongTheWay'},
      },
      'text': sentence,
    }),
  },
};

/// The place of a notice's sentence.
const sentence = {
  'sentence': {
    'escape': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
    'maxLength': 200,
  },
};

NoticeShape noticeShapeOf(Map<String, Object?> json) =>
    switch (PostShape.fromJson(JsonValue.parse(json))) {
      final NoticeShape shape => shape,
      OrdinaryPostShape() ||
      ApprovalCardShape() ||
      AnsweredCardShape() ||
      LiveTextShape() => throw ArgumentError.value(json, 'json', 'no notice'),
    };

final noticeShape = noticeShapeOf(noticeShapeJson());

/// The place a card's [button] secret goes.
Map<String, Object?> cardSecret(String button) => {'cardSecret': button};

final approveSecret = ApprovalCardSecret.parse('1' * 64)!;
final refuseSecret = ApprovalCardSecret.parse('2' * 64)!;
final cardSecrets = ApprovalCardSecrets.of(
  approve: approveSecret,
  refuse: refuseSecret,
)!;

/// A card's body: [blocks] in one list, as Slack's and Teams' are, and a
/// button for each secret.
Map<String, Object?> cardBody(List<Object?> blocks) => object({
  'channel': {'pinned': 'channel'},
  'thread_ts': {'pinned': 'thread_ts'},
  'blocks': {'list': blocks},
  'approve': cardSecret('approve'),
  'refuse': cardSecret('refuse'),
});

/// An approval card: a heading, each field of the flight director's account
/// and of the change, then the agent's reason.
Map<String, Object?> cardShapeJson({
  List<Object?>? blocks,
  Map<String, Object?>? body,
  Map<String, Object?>? escapeTables,
  int? mostBytes,
}) => {
  'platform': 'slack',
  'driver': webDriver,
  'webRequests': slackShapeJson()['webRequests'],
  'approvalCard': {
    'escapeTables':
        escapeTables ??
        {
          'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
        },
    'body':
        body ??
        cardBody(
          blocks ??
              [
                fixed('What it does'),
                eachField('whatItDoes'),
                fixed('The change'),
                eachField('change'),
                why(),
              ],
        ),
    'mostBytes': ?mostBytes,
  },
};

final cardShape = approvalCardShape(cardShapeJson());

/// Slack's answered card: a POST that names the message in its body, and no
/// thread, which the message's id makes needless.
Map<String, Object?> answeredShapeJson({
  List<Object?>? blocks,
  Map<String, Object?>? body,
  int? mostBytes,
  List<Object?>? pinsNotUsed = const ['thread_ts'],
}) => {
  'platform': 'slack',
  'driver': webDriver,
  'webRequests': {
    'address': {
      'base': {'literal': 'https://slack.com/api/'},
      'segments': [
        {'literal': 'chat.update'},
      ],
    },
    'response': slackReadingRule.toJson(),
  },
  'answeredCard': {
    'escapeTables': {
      'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
    },
    'body':
        body ??
        object({
          'channel': {'pinned': 'channel'},
          'ts': changedMessage,
          'blocks': {
            'list':
                blocks ??
                [
                  {'result': style()},
                  eachField('whatItDoes'),
                  eachField('change'),
                  why(),
                ],
          },
        }),
    'mostBytes': ?mostBytes,
    'pinsNotUsed': ?pinsNotUsed,
  },
};

/// The place of the changed message's id, in a body or an address.
const changedMessage = {'changedMessage': <String, Object?>{}};

AnsweredCardShape answeredCardShape(Map<String, Object?> json) =>
    switch (PostShape.fromJson(JsonValue.parse(json))) {
      final AnsweredCardShape shape => shape,
      OrdinaryPostShape() ||
      ApprovalCardShape() ||
      NoticeShape() ||
      LiveTextShape() => throw ArgumentError.value(json, 'json', 'no answer'),
    };

final answeredShape = answeredCardShape(answeredShapeJson());

List<CardField> fields(Map<String, String> values) => [
  for (final MapEntry(:key, :value) in values.entries)
    CardField.of(CardLabel.parse(key)!, value)!,
];

ApprovalCardContent card({
  String why = 'so I can answer the customer',
  Map<String, String> whatItDoes = const {
    'Effect': 'lets this agency post to WhatsApp',
  },
  Map<String, String> change = const {'Row': 'post-whatsapp', 'Place': 'any'},
}) => ApprovalCardContent.showing(
  why: PostText.parse(why)!,
  whatItDoes: fields(whatItDoes),
  change: fields(change),
)!;

/// What [shape] writes for [content] at Slack's conversation.
CardWriting writeCard(ApprovalCardShape shape, ApprovalCardContent content) =>
    shape.write(
      to: slackEndpoint,
      trajectory: trajectory,
      content: content,
      secrets: cardSecrets,
    );

CardGranting grantCard({
  ApprovalCardShape? shape,
  ApprovalCardContent? content,
  PostEndpoint? to,
}) => ApprovalCardGrant.of(
  shape: shape ?? cardShape,
  to: to ?? slackEndpoint,
  asAccount: hart,
  trajectory: trajectory,
  content: content ?? card(),
  cardSecrets: cardSecrets,
);

ApprovalCardGrant grantedCard({
  ApprovalCardShape? shape,
  ApprovalCardContent? content,
}) => switch (grantCard(shape: shape, content: content)) {
  CardGranted(:final grant) => grant,
  CardNotGranted(:final why) => throw StateError('not granted: $why'),
};
