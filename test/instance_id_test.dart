import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  group('normalizeChipModelSegment', () {
    test('compresses Apple silicon names', () {
      expect(normalizeChipModelSegment('Apple M4 Pro'), 'm4pro');
      expect(normalizeChipModelSegment('Apple M2 Ultra'), 'm2ultra');
      expect(normalizeChipModelSegment('Apple M3 Max'), 'm3max');
      expect(normalizeChipModelSegment('Apple M1'), 'm1');
    });

    test('compresses Intel Core names', () {
      expect(
        normalizeChipModelSegment('Intel(R) Core(TM) i9-9880H CPU @ 2.30GHz'),
        'i99880h',
      );
      expect(
        normalizeChipModelSegment('Intel(R) Core(TM) i7 9750H CPU @ 2.60GHz'),
        'i79750h',
      );
      expect(normalizeChipModelSegment('Intel(R) Xeon(R) W-2145 CPU'), 'xeon');
    });

    test('returns null when nothing recognizable is present', () {
      expect(normalizeChipModelSegment(''), isNull);
      expect(normalizeChipModelSegment('Virtual CPU'), isNull);
    });
  });

  group('resolveInstanceIdEnvironment', () {
    test('uses the hardware model and the chip model on macOS', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'macos',
        arch: 'arm64',
        chipBrand: 'Apple M4 Pro',
        modelIdentifier: 'Mac16,8',
      );

      expect(environment.arch, 'arm64');
      expect(environment.deviceSegment, 'mac');
      expect(environment.platformSegment, 'm4pro');
      expect(environment.machineSegment, isNull);
    });

    test(
      'falls back to the OS name and arch when macOS values are missing',
      () {
        final environment = resolveInstanceIdEnvironment(
          os: 'macos',
          arch: 'arm64',
          chipBrand: 'Virtual CPU',
          modelIdentifier: '',
        );

        expect(environment.deviceSegment, 'macos');
        expect(environment.platformSegment, 'arm64');
      },
    );

    test('uses the normalized device name on Windows', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'windows',
        arch: 'x64',
        localHostname: 'VA6J500',
      );

      expect(environment.arch, 'x64');
      expect(environment.deviceSegment, 'windows');
      expect(environment.platformSegment, 'va6j500');
    });

    test('Windows falls back to the arch when the device name is blank', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'windows',
        arch: 'x64',
        localHostname: '   ',
      );

      expect(environment.platformSegment, 'x64');
    });

    test('uses the distribution id and machine id on Linux', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'linux',
        arch: 'arm64',
        chipBrand: 'Apple M4 Pro',
        localHostname: 'VA6J500',
        modelIdentifier: 'Mac16,8',
        distribution: 'Ubuntu',
        machineId: 'A1B2C3D4E5F6A7B8C9D0E1F2A3B4C5D6',
      );

      expect(environment.deviceSegment, 'ubuntu');
      expect(environment.platformSegment, isNull);
      expect(environment.machineSegment, 'a1b2c3d4');
    });

    test('Linux falls back to the OS name without a distribution', () {
      final environment = resolveInstanceIdEnvironment(
        os: 'linux',
        arch: 'x64',
        distribution: '   ',
        machineId: '',
      );

      expect(environment.deviceSegment, 'linux');
      expect(environment.platformSegment, isNull);
      expect(environment.machineSegment, isNull);
    });
  });

  group('resolveInstanceIdDeviceSegment', () {
    test('keeps only the macOS model family', () {
      expect(
        resolveInstanceIdDeviceSegment(os: 'macos', modelIdentifier: 'Mac16,8'),
        'mac',
      );
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'macos',
          modelIdentifier: 'MacBookPro18,3',
        ),
        'macbookpro',
      );
    });

    test('uses the Linux distribution id', () {
      expect(
        resolveInstanceIdDeviceSegment(os: 'linux', distribution: 'Ubuntu'),
        'ubuntu',
      );
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'linux',
          distribution: 'opensuse-tumbleweed',
        ),
        'opensusetumbleweed',
      );
    });

    test('falls back to the OS name', () {
      expect(
        resolveInstanceIdDeviceSegment(os: 'macos', modelIdentifier: null),
        'macos',
      );
      expect(
        resolveInstanceIdDeviceSegment(
          os: 'windows',
          modelIdentifier: 'Mac16,8',
        ),
        'windows',
      );
      expect(
        resolveInstanceIdDeviceSegment(os: 'linux', distribution: null),
        'linux',
      );
    });
  });

  group('buildInstanceId', () {
    test('carries the device, platform and machine segments', () {
      final id = buildInstanceId(
        deviceSegment: 'ubuntu',
        platformSegment: 'x64',
        machineSegment: '1a2b3c4d',
        randomHex: 'f883ab',
        client: 'hostapp',
      );

      expect(id, 'ubuntu-x64-1a2b3c4d-hostapp-f883ab');
    });

    test('omits the platform segment when it is empty', () {
      expect(
        buildInstanceId(
          deviceSegment: 'ubuntu',
          machineSegment: '1a2b3c4d',
          randomHex: 'f883ab',
          client: 'hostapp',
        ),
        'ubuntu-1a2b3c4d-hostapp-f883ab',
      );
      expect(
        buildInstanceId(
          deviceSegment: 'ubuntu',
          randomHex: 'f883ab',
          client: 'hostapp',
        ),
        'ubuntu-hostapp-f883ab',
      );
    });

    test('accepts a custom client segment and normalizes it', () {
      expect(
        buildInstanceId(
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
          randomHex: 'f883ab',
          client: 'My App',
        ),
        'mac-m4pro-myapp-f883ab',
      );
      expect(
        buildInstanceId(
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
          randomHex: 'f883ab',
          client: 'fn',
        ),
        'mac-m4pro-fn-f883ab',
      );
    });

    test('normalizes a blank client segment to unknown', () {
      expect(
        buildInstanceId(
          deviceSegment: 'mac',
          platformSegment: 'm4pro',
          randomHex: 'f883ab',
          client: '   ',
        ),
        'mac-m4pro-unknown-f883ab',
      );
    });
  });

  test('generateInstanceId produces six lowercase hex characters', () {
    final id = generateInstanceId(
      deviceSegment: 'mac',
      platformSegment: 'm4pro',
      random: Random(42),
      client: 'hostapp',
    );

    expect(id, matches(RegExp(r'^mac-m4pro-hostapp-[0-9a-f]{6}$')));
    expect(generateInstanceIdRandomHex(Random(42)), hasLength(6));
  });

  group('resolveHostProjectName', () {
    test('uses and normalizes the host application name', () async {
      final result = await resolveHostProjectName(
        packageInfo: PackageInfo(
          appName: 'My Host App',
          packageName: 'com.example.fallback',
          version: '1.0.0',
          buildNumber: '1',
        ),
      );

      expect(result, 'myhostapp');
    });

    test('falls back to the package name suffix', () async {
      final result = await resolveHostProjectName(
        packageInfo: PackageInfo(
          appName: '飞鲸影视',
          packageName: 'com.example.host_project',
          version: '1.0.0',
          buildNumber: '1',
        ),
      );

      expect(result, 'hostproject');
    });
  });

  test('client uses the host project name when instanceIdClient is blank', () async {
    PackageInfo.setMockInitialValues(
      appName: 'My Host App',
      packageName: 'com.example.fallback',
      version: '1.0.0',
      buildNumber: '1',
      buildSignature: '',
    );

    final client = await FlyNarwhalClient.create(
      SdkConfig(
        serverBaseUrl: 'http://localhost:5365',
        mode: SdkMode.dev,
        instanceIdClient: '   ',
      ),
    );
    addTearDown(client.close);

    expect(client.instanceId, matches(RegExp(r'-myhostapp-[0-9a-f]{6}$')));
  });

  test('parseOsReleaseId reads ID, ID_LIKE and NAME in that order', () {
    expect(parseOsReleaseId('ID=ubuntu\nNAME="Ubuntu"'), 'ubuntu');
    expect(
      parseOsReleaseId('ID_LIKE="arch fedora"\nNAME="Arch Linux"'),
      'arch',
    );
    expect(parseOsReleaseId('NAME="Arch Linux"'), 'Arch Linux');
    expect(parseOsReleaseId('# comment\n'), isNull);
  });

  test('shortMachineId keeps eight lowercase alphanumerics', () {
    expect(shortMachineId('A1B2-C3D4E5F6A7B8'), 'a1b2c3d4');
    expect(shortMachineId('abc'), 'abc');
    expect(shortMachineId('---'), isNull);
    expect(shortMachineId(null), isNull);
  });
}
