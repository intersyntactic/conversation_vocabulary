import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

AddressInExternalSystem _address(String s) => AddressInExternalSystem.parse(s)!;

void main() {
  group('AddressInExternalSystem.parse', () {
    for (final (valid, source) in [
      ('teams:19:abc@thread.v2', AddressSource.teams),
      ('slack:C123/1700000000.000100', AddressSource.slack),
      ('whatsapp:chat:123:61400000000', AddressSource.whatsapp),
      (
        'whatsapp-linked:61400000000@s.whatsapp.net',
        AddressSource.whatsappLinked,
      ),
      ('github:enspyrco/repo#12', AddressSource.github),
      ('xflow:7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f', AddressSource.xflow),
    ]) {
      test('reads $valid as from ${source.name}', () {
        final address = AddressInExternalSystem.parse(valid);
        expect(address?.value, valid);
        expect(address?.source, source);
      });
    }

    for (final invalid in [
      '',
      'slack',
      'slack:',
      ':C123',
      'Slack:C123',
      '1slack:C123',
      'sl_ack:C123',
      'slack:C 123',
      'slack:C123\n',
      'slack:Ç123',
      // Well formed, but from no source this knows.
      'test:chat',
      'whats-app2:+61400000000',
      'whatsapp-linked-2:x',
      'teamsx:19:abc',
    ]) {
      test('refuses ${Uri.encodeComponent(invalid)}', () {
        expect(AddressInExternalSystem.parse(invalid), isNull);
      });
    }
  });

  test('every source parses back from its own prefix', () {
    for (final source in AddressSource.values) {
      expect(AddressSource.parse(source.prefix), source);
      expect(
        AddressInExternalSystem.parse('${source.prefix}:x')?.source,
        source,
      );
    }
  });

  test('equal by value, and prints as its value', () {
    expect(_address('slack:C1'), _address('slack:C1'));
    expect(_address('slack:C1').hashCode, _address('slack:C1').hashCode);
    expect(_address('slack:C1'), isNot(_address('slack:C2')));
    expect('${_address('slack:C1')}', 'slack:C1');
  });

  group('missionAddress', () {
    test('is the containing address when there is one', () {
      expect(
        missionAddress(
          address: _address('slack:C1/1700000000.000100'),
          containingAddress: _address('slack:C1'),
        ),
        _address('slack:C1'),
      );
    });

    test('is the address itself when it sits inside none', () {
      expect(
        missionAddress(
          address: _address('teams:19:a@chat'),
          containingAddress: null,
        ),
        _address('teams:19:a@chat'),
      );
    });
  });
}
