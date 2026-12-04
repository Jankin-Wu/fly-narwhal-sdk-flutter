import 'dart:ffi';
import 'dart:io';
import 'dart:math';

/// Generate the random tail of an instance id (16 lowercase hex chars).
String generateInstanceIdRandomHex([Random? random]) {
  final source = random ?? Random.secure();
  final buffer = StringBuffer();
  for (var i = 0; i < 16; i++) {
    buffer.write(source.nextInt(16).toRadixString(16));
  }
  return buffer.toString();
}

String normalizeInstanceIdSegment(String value) {
  final normalized = value.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  return normalized.isEmpty ? 'unknown' : normalized;
}

/// `<os>-<arch>-fn-<16hex>`.
String buildInstanceId({
  required String os,
  required String arch,
  required String randomHex,
  String client = 'fn',
}) {
  return '${normalizeInstanceIdSegment(os)}-'
      '${normalizeInstanceIdSegment(arch)}-'
      '$client-$randomHex';
}

String generateInstanceId({
  required String os,
  required String arch,
  Random? random,
  String client = 'fn',
}) {
  return buildInstanceId(
    os: os,
    arch: arch,
    randomHex: generateInstanceIdRandomHex(random),
    client: client,
  );
}

/// Derives the OS/arch segments from the current Dart process.
///
/// `Abi.current()` is authoritative for architecture (it distinguishes
/// macOS/Windows/Linux arm64 from x64 even under emulation).
({String os, String arch}) resolveInstanceIdEnvironment() {
  final String os = switch (Platform.operatingSystem) {
    'macos' => 'macos',
    'windows' => 'windows',
    'linux' => 'linux',
    final other => other,
  };
  final String arch = switch (Abi.current()) {
    Abi.macosArm64 || Abi.linuxArm64 || Abi.windowsArm64 => 'arm64',
    Abi.macosX64 || Abi.linuxX64 || Abi.windowsX64 => 'x64',
    Abi.androidArm64 => 'arm64',
    Abi.androidX64 => 'x64',
    Abi.androidArm => 'arm',
    Abi.androidIA32 => 'ia32',
    final other => other.toString().split('.').last,
  };
  return (os: os, arch: arch);
}

/// Maps the runtime to the white-box package key (`darwin-arm64`,
/// `windows-x64`, `linux-arm64`, ...).
String resolveWhiteboxTarget({String? os, String? arch}) {
  final environment = resolveInstanceIdEnvironment();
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
