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

Map<String, Object?> text(
  String table, {
  int maxLength = 4000,
  String source = 'post',
  bool nonEmpty = true,
}) => {
  'text': {
    'escape': table,
    'maxLength': maxLength,
    'nonEmpty': nonEmpty,
    'source': source,
  },
};

/// The web driver, as a shape names the driver that carries its posts.
const webDriver = 'web-driver';

Map<String, Object?> literal(Object? value) => {'literal': value};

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
  'escapeTables': {
    'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
  },
  'templates': {
    'message': object({
      'channel': {'pinned': 'channel'},
      'thread_ts': {'pinned': 'thread_ts'},
      'text': text('slack'),
      'unfurl_links': literal(false),
    }),
  },
  'body': 'message',
  'maxRequestsPerPost': 3,
};

final slackShape = PostShape.fromJson(JsonValue.parse(slackShapeJson()));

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
  'escapeTables': {'none': <String, Object?>{}},
  'templates': {
    'message': object({
      'messaging_product': literal('whatsapp'),
      'recipient_type': {'pinned': 'recipient_type'},
      'to': {'pinned': 'to'},
      'type': literal('text'),
      'text': object({
        'body': text('none', maxLength: 4096),
        'preview_url': literal(false),
      }),
    }),
  },
  'body': 'message',
  'maxRequestsPerPost': 10,
};

final whatsAppShape = PostShape.fromJson(JsonValue.parse(whatsAppShapeJson()));

final whatsAppEndpoint = PostEndpoint.of(PlatformName.parse('whatsapp')!, {
  PinName.parse('phone_number_id')!: '106540352242922',
  PinName.parse('recipient_type')!: 'individual',
  PinName.parse('to')!: '61400000001',
})!;

Map<String, Object?> textBlock({Map<String, Object?> also = const {}}) =>
    object({
      'type': literal('TextBlock'),
      'text': text('teams'),
      'wrap': literal(true),
      ...also,
    });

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
  'escapeTables': {'teams': <String, Object?>{}},
  'templates': {
    'activity': object({
      'type': literal('message'),
      'attachments': {
        'list': {
          'of': ['card'],
          'min': 1,
          'max': 1,
        },
      },
    }),
    'card': object({
      'contentType': literal('application/vnd.microsoft.card.adaptive'),
      'content': object({
        'type': literal('AdaptiveCard'),
        'version': literal('1.5'),
        'body': {
          'list': {
            'of': ['prose', 'heading'],
            'min': 1,
            'max': 5,
          },
        },
        'actions': {
          'list': {
            'of': ['close'],
            'min': 0,
            'max': 1,
          },
        },
      }),
    }),
    'prose': textBlock(),
    'heading': textBlock(also: {'weight': literal('Bolder')}),
    'close': object({
      'type': literal('Action.Execute'),
      'title': literal('Close trajectory'),
      'data': object({
        'trajectory': {'trajectory': <String, Object?>{}},
      }),
    }),
  },
  'body': 'activity',
  'maxRequestsPerPost': 10,
};

final teamsShape = PostShape.fromJson(JsonValue.parse(teamsShapeJson()));

final teamsEndpoint = PostEndpoint.of(PlatformName.parse('teams')!, {
  PinName.parse('serviceUrl')!: 'https://smba.trafficmanager.net/au/',
  PinName.parse('conversation')!: '19:abc@thread.v2',
})!;

/// A Slack message body for [text], to the conversation on record.
JsonObject slackBody(String text) => JsonObject.of({
  'channel': 'C123',
  'thread_ts': '1700000000.000100',
  'text': text,
  'unfurl_links': false,
});

/// A Teams activity whose card holds [blocks], each `(text, heading?)`,
/// and the close menu when [closes].
JsonObject teamsBody(
  List<(String, {bool heading})> blocks, {
  bool closes = false,
  TrajectoryId? closing,
}) => JsonObject.of({
  'type': 'message',
  'attachments': [
    {
      'contentType': 'application/vnd.microsoft.card.adaptive',
      'content': {
        'type': 'AdaptiveCard',
        'version': '1.5',
        'body': [
          for (final (text, :heading) in blocks)
            {
              'type': 'TextBlock',
              'text': text,
              'wrap': true,
              if (heading) 'weight': 'Bolder',
            },
        ],
        'actions': [
          if (closes)
            {
              'type': 'Action.Execute',
              'title': 'Close trajectory',
              'data': {'trajectory': (closing ?? trajectory).hex},
            },
        ],
      },
    },
  ],
});

DrawnPost drawn(List<JsonObject> bodies, {TrajectoryId? by}) => DrawnPost.of(
  trajectory: by ?? trajectory,
  drawingRequest: drawingRequest,
  bodies: bodies,
)!;

PostContent content(String text, {String? footer}) => PostContent(
  text: PostText.parse(text)!,
  footer: footer == null ? null : PostText.parse(footer),
);

/// A streamed piece to an xflow-like server: the piece's text and its
/// position, under the conversation.
Map<String, Object?> pieceShapeJson() => {
  'platform': 'xflow',
  'driver': webDriver,
  'webRequests': {
    'address': {
      'base': {'literal': 'https://xflow.example/'},
      'segments': [
        {'literal': 'conversations'},
        {'pinned': 'conversation'},
        {'literal': 'pieces'},
      ],
    },
    'response': CreationReadingRule.of(
      refusingStatuses: [RefusingStatus.parse(400)!],
      createdAt: pathOf(['id']),
    )!.toJson(),
  },
  'escapeTables': {'none': <String, Object?>{}},
  'templates': {
    'piece': object({
      'kind': literal('piece'),
      'text': text('none', maxLength: 20),
      'position': {'streamPosition': <String, Object?>{}},
    }),
  },
  'body': 'piece',
  'maxRequestsPerPost': 1,
};

final pieceShape = PostShape.fromJson(JsonValue.parse(pieceShapeJson()));

final xflowEndpoint = PostEndpoint.of(PlatformName.parse('xflow')!, {
  PinName.parse('conversation')!: '7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
})!;

/// xflow's post as a body its own driver hands to the pinned conversation,
/// with no web request.
Map<String, Object?> conversationShapeJson() => {
  'platform': 'xflow',
  'driver': 'xflow-driver',
  'toConversation': {'pinned': 'conversation'},
  'escapeTables': {'none': <String, Object?>{}},
  'templates': {
    'posted': object({'kind': literal('posted'), 'text': text('none')}),
  },
  'body': 'posted',
  'maxRequestsPerPost': 1,
};

final conversationShape = PostShape.fromJson(
  JsonValue.parse(conversationShapeJson()),
);

/// The place a card's [button] secret goes, in a shape and, as the mark a
/// drawing leaves, in a body: the two are written the same.
Map<String, Object?> cardSecret(String button) => {'cardSecret': button};

final approveSecret = ApprovalCardSecret.parse('1' * 64)!;
final refuseSecret = ApprovalCardSecret.parse('2' * 64)!;
final cardSecrets = ApprovalCardSecrets.of(
  approve: approveSecret,
  refuse: refuseSecret,
)!;

/// An approval card: the agent's reason, the flight director's account
/// and the change, each in its own slot, with Approve and Refuse buttons.
Map<String, Object?> cardShapeJson() => {
  'platform': 'slack',
  'driver': webDriver,
  'webRequests': slackShapeJson()['webRequests'],
  'escapeTables': {
    'slack': {'&': '&amp;', '<': '&lt;', '>': '&gt;'},
  },
  'templates': {
    'card': object({
      'channel': {'pinned': 'channel'},
      'thread_ts': {'pinned': 'thread_ts'},
      'why': text('slack', source: 'why'),
      'whatItDoes': text('slack', source: 'whatItDoes'),
      'change': text('slack', source: 'change'),
      'approve': cardSecret('approve'),
      'refuse': cardSecret('refuse'),
    }),
  },
  'body': 'card',
  'maxRequestsPerPost': 1,
};

final cardShape = PostShape.fromJson(JsonValue.parse(cardShapeJson()));

/// A card's three texts.
ApprovalCardContent card({
  String why = 'so I can answer the customer',
  String whatItDoes = 'lets this agency post to WhatsApp',
  String change = '{"row": "post-whatsapp"}',
}) => ApprovalCardContent.showing(
  why: PostText.parse(why)!,
  whatItDoes: PostText.parse(whatItDoes)!,
  change: PostText.parse(change)!,
);
