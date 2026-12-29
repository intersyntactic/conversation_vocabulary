/// The parts of an approval card's JSON body, and their JSON.
library;

import 'package:checked_json/checked_json.dart';

import 'approval_card_secret.dart';
import 'escape_table.dart';
import 'refused.dart';
import 'shape_names.dart';

/// What a part of an approval card's JSON body may be. None of them is a
/// place for a connector's contents, so every part of a card is one a person
/// signed off, or one of the card's own texts, whole.
sealed class BodyNode {
  const BodyNode();
}

/// Exactly [value], such as a card's heading.
final class LiteralNode extends BodyNode {
  const LiteralNode(this.value);

  final JsonValue value;
}

/// An object with exactly [fields]' keys, each fitting its node.
final class ObjectNode extends BodyNode {
  ObjectNode(Map<String, BodyNode> fields) : fields = Map.unmodifiable(fields);

  final Map<String, BodyNode> fields;
}

/// A list of exactly [items]' length, each place fitting its own template in
/// order, such as a Teams approval card's heading, account, heading,
/// change. Every item is always there, so what a card shows, and in what
/// order, is signed off.
final class ListInOrderNode extends BodyNode {
  ListInOrderNode._(Iterable<TemplateName> items)
    : items = List.unmodifiable(items);

  /// Null when [items] is empty.
  static ListInOrderNode? of(List<TemplateName> items) =>
      items.isEmpty ? null : ListInOrderNode._(items);

  /// The template each place fits, first to last.
  final List<TemplateName> items;
}

/// The string the conversation pins at [name].
final class PinnedNode extends BodyNode {
  const PinnedNode(this.name);

  final PinName name;
}

/// Which of a card's texts a [TextNode] holds.
enum TextSource {
  /// An approval card's reason: the agent's own words.
  why('why'),

  /// An approval card's account of the action, made by the flight director.
  whatItDoes('whatItDoes'),

  /// An approval card's action, exactly as it will be granted.
  change('change');

  const TextSource(this.wire);

  /// The source as a shape's JSON writes it.
  final String wire;

  /// The source whose [wire] is [s]; null unless one is.
  static TextSource? parse(String s) {
    for (final source in values) {
      if (source.wire == s) return source;
    }
    return null;
  }
}

/// The whole of the card text [source] names, escaped by [escape], at most
/// [maxLength] UTF-16 code units, and not empty when [nonEmpty].
final class TextNode extends BodyNode {
  const TextNode._(this.escape, this.maxLength, this.nonEmpty, this.source);

  /// Null when [maxLength] is below 1.
  static TextNode? of(
    EscapeTableName escape, {
    required int maxLength,
    required bool nonEmpty,
    required TextSource source,
  }) => maxLength < 1 ? null : TextNode._(escape, maxLength, nonEmpty, source);

  final EscapeTableName escape;
  final int maxLength;
  final bool nonEmpty;
  final TextSource source;
}

/// The posting trajectory's id in hex.
final class TrajectoryNode extends BodyNode {
  const TrajectoryNode();
}

/// The secret an approval card's [button] carries. A drawing never sees it:
/// it puts [mark] here, and nothing else fits, and the grant sends the
/// secret in its place, a string.
///
/// A body holds each button's secret exactly once. This package can't tell
/// what a button is, so whoever signs a shape checks that each secret sits
/// in its own button's data and nowhere else: in data both buttons send, or
/// anywhere a person sees, a refusal would carry the secret that approves.
final class CardSecretNode extends BodyNode {
  const CardSecretNode(this.button);

  final CardButton button;

  /// What a drawing puts here: `{"cardSecret": "approve"}` or
  /// `{"cardSecret": "refuse"}`. An object, so no text, pin or id, each a
  /// string, can ever stand for one.
  JsonObject get mark => JsonObject.of({'cardSecret': button.wire});
}

/// Whatever template [name] allows.
final class TemplateNode extends BodyNode {
  const TemplateNode(this.name);

  final TemplateName name;
}

/// A text slot as `ApprovalCardShape.textSlots` lists it.
typedef TextSlot = ({
  EscapeTable escape,
  int maxLength,
  bool nonEmpty,
  TextSource source,
});

/// The text slots a card whose body is [body] holds, each node once.
List<TextSlot> textSlotsFrom(
  TemplateName body,
  Map<TemplateName, BodyNode> templates,
  Map<EscapeTableName, EscapeTable> escapeTables,
) {
  final slots = <TextSlot>[];
  final seenSlots = Set<TextNode>.identity();
  final seenTemplates = <TemplateName>{};
  void walk(BodyNode node) {
    switch (node) {
      case TextNode(
        :final escape,
        :final maxLength,
        :final nonEmpty,
        :final source,
      ):
        if (seenSlots.add(node)) {
          slots.add((
            escape: escapeTables[escape]!, // ApprovalCardShape.of resolves it
            maxLength: maxLength,
            nonEmpty: nonEmpty,
            source: source,
          ));
        }
      case ObjectNode(:final fields):
        fields.values.forEach(walk);
      case ListInOrderNode(:final items):
        for (final name in items) {
          walk(TemplateNode(name));
        }
      case TemplateNode(:final name):
        if (seenTemplates.add(name)) walk(templates[name]!);
      case LiteralNode() ||
          PinnedNode() ||
          TrajectoryNode() ||
          CardSecretNode():
        break;
    }
  }

  walk(TemplateNode(body));
  return slots;
}

/// Every pinned name [node] uses, not following templates.
Iterable<PinName> pinsInCard(BodyNode node) sync* {
  switch (node) {
    case PinnedNode(:final name):
      yield name;
    case ObjectNode(:final fields):
      for (final field in fields.values) {
        yield* pinsInCard(field);
      }
    case LiteralNode() ||
        ListInOrderNode() ||
        TextNode() ||
        TrajectoryNode() ||
        CardSecretNode() ||
        TemplateNode():
      break;
  }
}

int _fewer(int a, int b) => a < b ? a : b;

/// How many times, at the least, a finite value fitting [node] holds each
/// thing: a non-empty text slot of each [TextSource], and the secret of each
/// [CardButton]. Counted up to two, which stands for two or more: through
/// objects, lists in order and templates. It says a text is in the body, not
/// that a client displays it: a signer checks that no required text sits in
/// a field people don't see.
///
/// Templates may refer to each other round a loop, so their counts are
/// worked out together: every one starts at two of everything, and each
/// shrinks to what its node holds given the others, until none changes. A
/// finite value bottoms out in a template with no loop, so it holds at least
/// what this keeps; and the answer is the same whatever the order of
/// templates or fields. Templates are worked out after the ones they use,
/// so with no loop each is worked out once; one is worked out again only
/// when one it uses shrinks, which each count does at most twice.
Map<Enum, int> leastInEveryBody(
  BodyNode node,
  Map<TemplateName, BodyNode> templates,
) {
  const things = <Enum>[...TextSource.values, ...CardButton.values];
  Map<Enum, int> counts(int Function(Enum thing) count) => {
    for (final thing in things) thing: _fewer(2, count(thing)),
  };
  final least = {for (final name in templates.keys) name: counts((_) => 2)};
  Map<Enum, int> holds(BodyNode node) {
    switch (node) {
      case TextNode(:final nonEmpty, :final source):
        return counts((thing) => nonEmpty && thing == source ? 1 : 0);
      case CardSecretNode(:final button):
        return counts((thing) => thing == button ? 1 : 0);
      case ObjectNode(:final fields):
        final held = [for (final field in fields.values) holds(field)];
        return counts((thing) => held.fold(0, (sum, h) => sum + h[thing]!));
      case ListInOrderNode(:final items):
        return counts(
          (thing) => items.fold(0, (sum, name) => sum + least[name]![thing]!),
        );
      case TemplateNode(:final name):
        return least[name]!; // of resolves every name
      case LiteralNode() || PinnedNode() || TrajectoryNode():
        return counts((_) => 0);
    }
  }

  final uses = {
    for (final MapEntry(:key, :value) in templates.entries)
      key: _templatesUsedBy(value).where(templates.containsKey).toSet(),
  };
  final usedBy = {for (final name in templates.keys) name: <TemplateName>{}};
  for (final MapEntry(key: user, value: used) in uses.entries) {
    for (final name in used) {
      usedBy[name]!.add(user);
    }
  }
  final pending = _usedFirst(uses);
  final queued = pending.toSet();
  for (var next = 0; next < pending.length; next++) {
    final name = pending[next];
    queued.remove(name);
    final now = holds(templates[name]!);
    final before = least[name]!;
    if (things.every((thing) => now[thing] == before[thing])) continue;
    least[name] = now;
    for (final user in usedBy[name]!) {
      if (queued.add(user)) pending.add(user);
    }
  }
  return holds(node);
}

/// Whether [node] could put an object with a mark's key in a body without
/// being a [CardSecretNode], not following templates: the grant fills in a
/// secret wherever it finds a mark, so only that node may leave one.
bool spellsCardSecretMark(BodyNode node) {
  bool inLiteral(JsonValue json) => switch (json) {
    final JsonObject object =>
      object.has('cardSecret') ||
          object.decodedFields(inLiteral).any((field) => field.value),
    final JsonList list => list.any(inLiteral),
    JsonString() || JsonNumber() || JsonBoolean() || JsonNull() => false,
  };
  return switch (node) {
    LiteralNode(:final value) => inLiteral(value),
    ObjectNode(:final fields) =>
      fields.containsKey('cardSecret') ||
          fields.values.any(spellsCardSecretMark),
    CardSecretNode() ||
    ListInOrderNode() ||
    PinnedNode() ||
    TextNode() ||
    TrajectoryNode() ||
    TemplateNode() => false,
  };
}

/// The names of the templates [node] uses directly, through its objects.
Iterable<TemplateName> _templatesUsedBy(BodyNode node) sync* {
  switch (node) {
    case TemplateNode(:final name):
      yield name;
    case ListInOrderNode(:final items):
      yield* items;
    case ObjectNode(:final fields):
      for (final field in fields.values) {
        yield* _templatesUsedBy(field);
      }
    case LiteralNode() ||
        PinnedNode() ||
        TextNode() ||
        TrajectoryNode() ||
        CardSecretNode():
      break;
  }
}

/// Every name in [uses], each after the names it uses unless they loop
/// back to it, without recursion, so a long chain can't run out of stack.
List<TemplateName> _usedFirst(Map<TemplateName, Set<TemplateName>> uses) {
  final order = <TemplateName>[];
  final seen = <TemplateName>{};
  for (final start in uses.keys) {
    if (!seen.add(start)) continue;
    final stack = [(start, uses[start]!.iterator)];
    while (stack.isNotEmpty) {
      final (name, next) = stack.last;
      if (next.moveNext()) {
        final used = next.current;
        if (seen.add(used)) stack.add((used, uses[used]!.iterator));
      } else {
        stack.removeLast();
        order.add(name);
      }
    }
  }
  return order;
}

EscapeTable decodeEscapeTable(JsonValue json) {
  final table = json.asObject();
  return EscapeTable.of({
        for (final (:key, :value, where: _) in table.decodedFields(
          (v) => v.asString(),
        ))
          key: value,
      }) ??
      refused(json.path, WantedValue.escapeTable);
}

BodyNode decodeCardNode(JsonValue json) {
  final node = json.asObject();
  if (node.length != 1) refused(json.path, WantedValue.bodyNode);
  return node.strictly((r) {
    if (r.has('literal')) return LiteralNode(r.value('literal'));
    if (r.has('object')) {
      return ObjectNode({
        for (final (:key, :value, where: _)
            in r.object('object').decodedFields(decodeCardNode))
          key: value,
      });
    }
    if (r.has('listInOrder')) {
      final items = r.value('listInOrder');
      return ListInOrderNode.of([
            for (final name in items.asList())
              parsedOrRefused(
                name,
                TemplateName.parse,
                WantedValue.templateName,
              ),
          ]) ??
          refused(items.path, WantedValue.listInOrderNode);
    }
    if (r.has('pinned')) {
      return PinnedNode(
        parsedOrRefused(r.value('pinned'), PinName.parse, WantedValue.pinName),
      );
    }
    if (r.has('text')) {
      final text = r.value('text');
      return text.asObject().strictly(
        (t) =>
            TextNode.of(
              parsedOrRefused(
                t.value('escape'),
                EscapeTableName.parse,
                WantedValue.escapeTableName,
              ),
              maxLength: t.integer('maxLength'),
              nonEmpty: t.boolean('nonEmpty'),
              source: parsedOrRefused(
                t.value('source'),
                TextSource.parse,
                WantedValue.textSource,
              ),
            ) ??
            refused(text.path, WantedValue.textNode),
      );
    }
    if (r.has('trajectory')) {
      final trajectory = r.object('trajectory');
      if (trajectory.isNotEmpty) refused(trajectory.path, WantedValue.bodyNode);
      return const TrajectoryNode();
    }
    if (r.has('cardSecret')) {
      return CardSecretNode(
        parsedOrRefused(
          r.value('cardSecret'),
          CardButton.parse,
          WantedValue.cardButton,
        ),
      );
    }
    if (r.has('template')) {
      return TemplateNode(
        parsedOrRefused(
          r.value('template'),
          TemplateName.parse,
          WantedValue.templateName,
        ),
      );
    }
    refused(json.path, WantedValue.bodyNode);
  });
}

Map<String, Object?> encodeCardNode(BodyNode node) => switch (node) {
  LiteralNode(:final value) => {'literal': value.toJson()},
  ObjectNode(:final fields) => {
    'object': {
      for (final MapEntry(:key, :value) in fields.entries)
        key: encodeCardNode(value),
    },
  },
  ListInOrderNode(:final items) => {
    'listInOrder': [for (final name in items) name.value],
  },
  PinnedNode(:final name) => {'pinned': name.value},
  TextNode(:final escape, :final maxLength, :final nonEmpty, :final source) => {
    'text': {
      'escape': escape.value,
      'maxLength': maxLength,
      'nonEmpty': nonEmpty,
      'source': source.wire,
    },
  },
  TrajectoryNode() => {'trajectory': <String, Object?>{}},
  CardSecretNode(:final button) => {'cardSecret': button.wire},
  TemplateNode(:final name) => {'template': name.value},
};
