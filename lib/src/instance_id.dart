import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math';

import 'package:ffi/ffi.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as path;

/// Length of the random tail appended to every instance id.
const int instanceIdRandomHexLength = 6;

/// Number of machine-id characters kept in the Linux instance id.
const int instanceIdMachineIdLength = 8;

/// Builds `<device>[-<platform>][-<machine>]-<client>-<randomHex>`.
///
/// Segments are lowercase alphanumerics only. Empty optional segments are
/// omitted, so the id always ends in `<client>-<randomHex>`.
String buildInstanceId({
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
  required String randomHex,
  required String client,
}) {
  final segments = <String>[normalizeInstanceIdSegment(deviceSegment)];
  final platform = platformSegment?.trim();
  if (platform != null && platform.isNotEmpty) {
    segments.add(normalizeInstanceIdSegment(platform));
  }
  final machine = machineSegment?.trim();
  if (machine != null && machine.isNotEmpty) {
    segments.add(normalizeInstanceIdSegment(machine));
  }
  segments.addAll([_normalizeClientSegment(client), randomHex]);
  return segments.join('-');
}

/// Generates an id with a fresh random tail.
String generateInstanceId({
  required String deviceSegment,
  String? platformSegment,
  String? machineSegment,
  Random? random,
  required String client,
}) {
  return buildInstanceId(
    deviceSegment: deviceSegment,
    platformSegment: platformSegment,
    machineSegment: machineSegment,
    randomHex: generateInstanceIdRandomHex(random),
    client: client,
  );
}

/// Random tail of an instance id: [instanceIdRandomHexLength] lowercase hex
/// characters.
String generateInstanceIdRandomHex([Random? random]) {
  final source = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < instanceIdRandomHexLength; i++) {
    buffer.write(source.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

/// Lowercase alphanumerics only, so segments never carry whatever separators
/// the OS/arch sources use.
String normalizeInstanceIdSegment(String value) {
  return _normalizeOptionalInstanceIdSegment(value) ?? 'unknown';
}

String _normalizeClientSegment(String value) =>
    normalizeInstanceIdSegment(value.trim());

String? _normalizeOptionalInstanceIdSegment(String? value) {
  final normalized = value?.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return normalized == null || normalized.isEmpty ? null : normalized;
}

/// Resolves the host application's project name for the instance-id client
/// segment.
///
/// [PackageInfo.appName] is the host target's product/application name on every
/// Flutter platform. When it is empty or has no ASCII alphanumerics, this falls
/// back to the last component of [PackageInfo.packageName], then the current
/// executable name. The returned value is already normalized for use as a
/// segment.
Future<String> resolveHostProjectName({PackageInfo? packageInfo}) async {
  PackageInfo? info = packageInfo;
  if (info == null) {
    try {
      info = await PackageInfo.fromPlatform();
    } catch (_) {
      // Fall through to the executable name when platform metadata is absent.
    }
  }

  final appName = _normalizeOptionalInstanceIdSegment(info?.appName);
  if (appName != null) return appName;

  final rawPackageName = info?.packageName.trim();
  if (rawPackageName != null && rawPackageName.isNotEmpty) {
    final packageName = rawPackageName.split('.').last.split('/').last;
    final normalized = _normalizeOptionalInstanceIdSegment(packageName);
    if (normalized != null) return normalized;
  }

  return normalizeInstanceIdSegment(
    path.basenameWithoutExtension(Platform.resolvedExecutable),
  );
}

/// Derives the instance id segments from the current process.
///
/// The device segment is the hardware model family on macOS (`Mac16,8` ->
/// `mac`), the distribution id on Linux (`ubuntu`, `arch`) and the OS name on
/// Windows. The platform segment is the normalized chip model on macOS
/// (`Apple M4 Pro` -> `m4pro`) and the normalized device name on Windows
/// (`VA6J500` -> `va6j500`); Linux has no platform segment. The machine segment
/// exists only on Linux and carries the short `/etc/machine-id`.
///
/// [os], [arch], [chipBrand], [localHostname], [modelIdentifier],
/// [distribution] and [machineId] are injection points for tests; each falls
/// back to the live system value when omitted.
({
  String os,
  String arch,
  String deviceSegment,
  String? platformSegment,
  String? machineSegment,
})
resolveInstanceIdEnvironment({
  String? os,
  String? arch,
  String? chipBrand,
  String? localHostname,
  String? modelIdentifier,
  String? distribution,
  String? machineId,
}) {
  final host = resolveHostEnvironment();
  final operatingSystem = os ?? host.os;
  final resolvedArch = arch ?? host.arch;
  final isMac = operatingSystem == 'macos';
  final isLinux = operatingSystem == 'linux';
  return (
    os: operatingSystem,
    arch: resolvedArch,
    deviceSegment: resolveInstanceIdDeviceSegment(
      os: operatingSystem,
      modelIdentifier: isMac
          ? (modelIdentifier ?? readMacModelIdentifier())
          : modelIdentifier,
      distribution: isLinux
          ? (distribution ?? readLinuxDistributionId())
          : distribution,
    ),
    platformSegment: resolveInstanceIdPlatformSegment(
      os: operatingSystem,
      arch: resolvedArch,
      chipBrand: isMac ? (chipBrand ?? readMacChipBrandString()) : chipBrand,
      hostName: localHostname ?? Platform.localHostname,
    ),
    machineSegment: isLinux
        ? shortMachineId(machineId ?? readLinuxMachineId())
        : null,
  );
}

/// Picks the first segment: the hardware model family on macOS, the
/// distribution id on Linux, the OS name elsewhere or when unavailable.
///
/// On macOS only the model family is kept: Apple's comma variant and the model
/// number are dropped (`MacBookPro18,3` -> `macbookpro`, `Mac16,8` -> `mac`).
String resolveInstanceIdDeviceSegment({
  required String os,
  String? modelIdentifier,
  String? distribution,
}) {
  if (os == 'linux') {
    final id = distribution?.trim();
    return id == null || id.isEmpty ? os : normalizeInstanceIdSegment(id);
  }
  if (os != 'macos') return os;
  final model = modelIdentifier?.trim();
  if (model == null || model.isEmpty) return os;
  final base = model
      .split(',')
      .first
      .trim()
      .replaceFirst(RegExp(r'\d+$'), '')
      .trim();
  if (base.isEmpty) return os;
  return normalizeInstanceIdSegment(base);
}

/// Picks the platform segment: the normalized chip model on macOS, the
/// normalized device name on Windows, and the CPU architecture on the other
/// systems or when the preferred value is unavailable. Linux returns null: its
/// id carries the distribution and machine segments instead of an architecture.
String? resolveInstanceIdPlatformSegment({
  required String os,
  required String arch,
  String? chipBrand,
  String? hostName,
}) {
  if (os == 'linux') return null;
  if (os == 'windows') {
    final name = hostName?.trim();
    if (name != null && name.isNotEmpty) {
      return normalizeInstanceIdSegment(name);
    }
  }
  if (os != 'macos' || chipBrand == null) return arch;
  final chip = normalizeChipModelSegment(chipBrand);
  return chip == null || chip.isEmpty ? arch : chip;
}

/// Compresses a chip brand string into an instance-id segment:
/// `Apple M4 Pro` -> `m4pro`, `Intel(R) Core(TM) i9-9880H CPU @ 2.30GHz` ->
/// `i99880h`. Returns null when nothing recognizable can be extracted.
String? normalizeChipModelSegment(String brand) {
  final lower = brand.toLowerCase();

  // Apple silicon: `apple m4 pro` / `apple m2 ultra` / `apple m1`.
  final apple = RegExp(r'apple\s+m(\d{1,2})\s*(pro|max|ultra)?')
      .firstMatch(lower);
  if (apple != null) {
    return 'm${apple.group(1)}${apple.group(2) ?? ''}';
  }

  // Intel Core: `i9-9880h`, `i7 9750h`, `i5-8257u`.
  final core = RegExp(r'\bi([3579])[-\s]?([a-z0-9]{3,6})\b').firstMatch(lower);
  if (core != null) {
    return 'i${core.group(1)}${core.group(2)}';
  }

  for (final family in const ['xeon', 'pentium', 'celeron', 'intel']) {
    if (lower.contains(family)) return family;
  }
  return null;
}

/// Reads the Linux distribution id from os-release (`ID=ubuntu`, `ID=arch`,
/// ...), falling back to the first `ID_LIKE` value and then `NAME`.
///
/// Returns null when neither file can be read or none of the keys is present.
String? readLinuxDistributionId() {
  for (final path in const ['/etc/os-release', '/usr/lib/os-release']) {
    try {
      final id = parseOsReleaseId(File(path).readAsStringSync());
      if (id != null) return id;
    } catch (_) {
      // Missing or unreadable file: try the next path.
    }
  }
  return null;
}

/// Picks the distribution id out of os-release content: `ID`, then the first
/// `ID_LIKE` value, then `NAME`. Returns null when none is present.
String? parseOsReleaseId(String content) {
  final values = _parseOsRelease(content);
  final id =
      values['ID'] ??
      values['ID_LIKE']?.trim().split(RegExp(r'\s+')).first ??
      values['NAME'];
  if (id == null || id.trim().isEmpty) return null;
  return id.trim();
}

Map<String, String> _parseOsRelease(String content) {
  final values = <String, String>{};
  for (final line in content.split('\n')) {
    final trimmed = line.trim();
    if (trimmed.isEmpty || trimmed.startsWith('#')) continue;
    final separator = trimmed.indexOf('=');
    if (separator <= 0) continue;
    var value = trimmed.substring(separator + 1).trim();
    if (value.length >= 2) {
      final quotedWith = value[0];
      if ((quotedWith == '"' || quotedWith == "'") &&
          value.endsWith(quotedWith)) {
        value = value.substring(1, value.length - 1);
      }
    }
    values[trimmed.substring(0, separator).trim()] = value;
  }
  return values;
}

/// Reads the system machine id (`/etc/machine-id`, then the legacy
/// `/var/lib/dbus/machine-id`).
///
/// Returns null when neither file exists or is readable, which is the case on
/// distributions without systemd/dbus.
String? readLinuxMachineId() {
  for (final path in const ['/etc/machine-id', '/var/lib/dbus/machine-id']) {
    try {
      final value = File(path).readAsStringSync().trim();
      if (value.isNotEmpty) return value;
    } catch (_) {
      // Missing or unreadable file: try the next path.
    }
  }
  return null;
}

/// Shortens a machine id to [instanceIdMachineIdLength] lowercase
/// alphanumerics. Returns null when nothing usable is left.
String? shortMachineId(String? machineId) {
  if (machineId == null) return null;
  final normalized = machineId.toLowerCase().replaceAll(
    RegExp('[^a-z0-9]'),
    '',
  );
  if (normalized.isEmpty) return null;
  return normalized.length <= instanceIdMachineIdLength
      ? normalized
      : normalized.substring(0, instanceIdMachineIdLength);
}

/// Reads the Mac chip model (`machdep.cpu.brand_string`), e.g. `Apple M4 Pro`.
///
/// Returns null when unavailable: not macOS, the sysctl is missing or denied,
/// or the call fails for any other reason.
String? readMacChipBrandString() =>
    _readSysctlString('machdep.cpu.brand_string');

/// Reads the Mac hardware model identifier (`hw.model`), e.g. `Mac16,8`.
///
/// Returns null under the same conditions as [readMacChipBrandString].
String? readMacModelIdentifier() => _readSysctlString('hw.model');

String? _readSysctlString(String key) {
  try {
    final sysctlbyname = DynamicLibrary.process()
        .lookupFunction<
          Int32 Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<UintPtr>,
            Pointer<Void>,
            Size,
          ),
          int Function(
            Pointer<Utf8>,
            Pointer<Void>,
            Pointer<UintPtr>,
            Pointer<Void>,
            int,
          )
        >('sysctlbyname');
    final name = key.toNativeUtf8();
    final size = calloc<UintPtr>();
    try {
      if (sysctlbyname(name, nullptr, size, nullptr, 0) != 0) return null;
      final buffer = calloc<Uint8>(size.value);
      try {
        if (sysctlbyname(name, buffer.cast<Void>(), size, nullptr, 0) != 0) {
          return null;
        }
        final bytes = buffer.asTypedList(size.value);
        final end = bytes.indexOf(0);
        final text = utf8.decode(
          bytes.sublist(0, end == -1 ? bytes.length : end),
        );
        return text.trim().isEmpty ? null : text.trim();
      } finally {
        calloc.free(buffer);
      }
    } finally {
      calloc.free(name);
      calloc.free(size);
    }
  } catch (_) {
    return null;
  }
}

/// The current OS and CPU architecture, with no hardware queries.
({String os, String arch}) resolveHostEnvironment() => (
      os: Platform.operatingSystem,
      arch: _resolveArchFromAbi(),
    );

String _resolveArchFromAbi() {
  final current = Abi.current();
  return switch (current) {
    Abi.macosArm64 ||
    Abi.linuxArm64 ||
    Abi.windowsArm64 ||
    Abi.androidArm64 => 'arm64',
    Abi.macosX64 || Abi.linuxX64 || Abi.windowsX64 || Abi.androidX64 => 'x64',
    Abi.androidArm => 'arm',
    Abi.androidIA32 => 'ia32',
    _ => current.toString().split('.').last,
  };
}

/// Maps the runtime to the white-box package key (`darwin-arm64`,
/// `windows-x64`, `linux-arm64`, ...).
String resolveWhiteboxTarget({String? os, String? arch}) {
  final environment = resolveHostEnvironment();
  final resolvedOs = (os ?? environment.os).toLowerCase();
  final normalizedOs = switch (resolvedOs) {
    'macos' || 'darwin' => 'darwin',
    'windows' || 'win32' => 'windows',
    'linux' => 'linux',
    _ => resolvedOs,
  };
  final resolvedArch = (arch ?? environment.arch).toLowerCase();
  final normalizedArch = switch (resolvedArch) {
    'arm64' || 'aarch64' => 'arm64',
    'x64' || 'amd64' || 'x86_64' => 'x64',
    _ => resolvedArch,
  };
  return '$normalizedOs-$normalizedArch';
}

/// Library file name for a target key.
String whiteboxLibraryName(String target) {
  if (target.startsWith('darwin-')) return 'libfly_narwhal_wb.dylib';
  if (target.startsWith('windows-')) return 'fly_narwhal_wb.dll';
  return 'libfly_narwhal_wb.so';
}
