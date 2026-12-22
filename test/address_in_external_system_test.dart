import 'package:is_conversation_vocabulary/is_conversation_vocabulary.dart';
import 'package:test/test.dart';

AddressInExternalSystem _address(String s) => AddressInExternalSystem.parse(s)!;

void main() {
  group('AddressInExternalSystem.parse', () {
    for (final (valid, source) in [
      ('teams:19:abc@thread.v2', PlatformName.parse('teams')!),
      ('slack:C123/1700000000.000100', PlatformName.parse('slack')!),
      ('whatsapp:chat:123:61400000000', PlatformName.parse('whatsapp')!),
      (
        'whatsapp-linked:61400000000@s.whatsapp.net',
        PlatformName.parse('whatsapp-linked')!,
      ),
      ('github:enspyrco/repo#12', PlatformName.parse('github')!),
      (
        'xflow:7d9f2c4e-1b3a-4c5d-9e8f-0a1b2c3d4e5f',
        PlatformName.parse('xflow')!,
      ),
    ]) {
      test('reads $valid as from ${source.value}', () {
        final address = AddressInExternalSystem.parse(valid);
        expect(address?.value, valid);
        expect(address?.platform, source);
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
      'whats--app:x',
      'whatsapp-:x',
    ]) {
      test('refuses ${Uri.encodeComponent(invalid)}', () {
        expect(AddressInExternalSystem.parse(invalid), isNull);
      });
    }
  });

  test('any well-formed platform is read, with no platform named in code', () {
    for (final platform in [
      'test',
      'whats-app2',
      'whatsapp-linked-2',
      'teamsx',
    ]) {
      expect(
        AddressInExternalSystem.parse('$platform:x')?.platform,
        PlatformName.parse(platform),
      );
    }
  });

  group('a platform name', () {
    test('is lowercase letters and digits in words joined by single '
        'hyphens, at most 32 characters', () {
      for (final valid in ['slack', 'whatsapp-linked', 'x1', 'a' * 32]) {
        expect(PlatformName.parse(valid)?.value, valid, reason: valid);
      }
      for (final invalid in [
        '',
        'Slack',
        '1slack',
        'whats--app',
        'whatsapp-',
        '-slack',
        'sl_ack',
        'a' * 33,
      ]) {
        expect(PlatformName.parse(invalid), isNull, reason: invalid);
      }
    });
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
