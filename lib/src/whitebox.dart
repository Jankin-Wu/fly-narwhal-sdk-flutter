import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart' show AssetBundle, rootBundle;

import 'config.dart';
import 'errors.dart';
import 'instance_id.dart' show resolveWhiteboxTarget, whiteboxLibraryName;
import 'whitebox_ffi.dart';

export 'whitebox_ffi.dart' show FfiWhiteboxSigner, openWhiteboxSignerFromPath;

/// Entry for one platform in the bundled white-box manifest.
class WhiteboxLibraryEntry {
  const WhiteboxLibraryEntry({
    required this.file,
    this.sha256,
    this.size,
  });

  final String file;
  final String? sha256;
  final int? size;

  factory WhiteboxLibraryEntry.fromJson(Map<String, dynamic> json) {
    return WhiteboxLibraryEntry(
      file: json['file']?.toString() ?? '',
      sha256: json['sha256']?.toString(),
      size: json['size'] is num ? (json['size'] as num).toInt() : null,
    );
  }
}

/// Manifest shipped with the package: one library per supported target.
class WhiteboxManifest {
  const WhiteboxManifest({
    required this.abiVersion,
    required this.libraries,
  });

  final int abiVersion;
  final Map<String, WhiteboxLibraryEntry> libraries;

  WhiteboxLibraryEntry? entryFor(String target) => libraries[target];

  factory WhiteboxManifest.fromJson(Map<String, dynamic> json) {
    final raw = json['libraries'];
    final libraries = <String, WhiteboxLibraryEntry>{};
    if (raw is Map) {
      for (final entry in raw.entries) {
        final value = entry.value;
        if (value is Map) {
          libraries[entry.key.toString()] = WhiteboxLibraryEntry.fromJson(
            Map<String, dynamic>.from(value),
          );
        }
      }
    }
    return WhiteboxManifest(
      abiVersion: json['abiVersion'] is num
          ? (json['abiVersion'] as num).toInt()
          : FfiWhiteboxSigner.abiVersion,
      libraries: libraries,
    );
  }

  static Future<WhiteboxManifest?> tryLoad(
    AssetBundle bundle, {
    String packageName = 'flynarwhal_sdk',
  }) async {
    for (final key in <String>[
      'packages/$packageName/assets/whitebox/manifest.json',
      'assets/whitebox/manifest.json',
    ]) {
      try {
        final data = await bundle.load(key);
        final decoded = jsonDecode(utf8.decode(data.buffer.asUint8List()));
        if (decoded is Map) {
          return WhiteboxManifest.fromJson(Map<String, dynamic>.from(decoded));
        }
      } catch (_) {
        // Try the next asset key.
      }
    }
    return null;
  }
}

/// Loads the white-box signer for release builds.
///
/// Preference order:
/// 1. explicit [path] (desktop bundle / tests);
/// 2. the bundled library matching the current process target.
///
/// In dev mode this returns null and no library is opened.
Future<WhiteboxSignerLike?> loadWhiteboxSigner({
  required SdkMode mode,
  String? path,
  AssetBundle? bundle,
  String packageName = 'flynarwhal_sdk',
}) async {
  if (mode == SdkMode.dev) return null;

  if (path != null && path.isNotEmpty) {
    final file = File(path);
    if (!file.existsSync()) {
      throw WhiteboxUnavailableException(
        'white-box library not found at $path (release mode requires it)',
      );
    }
    return FfiWhiteboxSigner.open(file.path);
  }

  final assetBundle = bundle ?? rootBundle;
  final manifest = await WhiteboxManifest.tryLoad(
    assetBundle,
    packageName: packageName,
  );
  if (manifest == null) {
    throw const WhiteboxUnavailableException(
      'release build but the bundled white-box manifest is missing; '
      'use FLY_SDK_MODE=dev or pass SdkConfig.whiteboxPath',
    );
  }
  if (manifest.abiVersion != FfiWhiteboxSigner.abiVersion) {
    throw WhiteboxUnavailableException(
      'bundled white-box ABI ${manifest.abiVersion} does not match '
      '${FfiWhiteboxSigner.abiVersion}',
    );
  }

  final target = resolveWhiteboxTarget();
  final entry = manifest.entryFor(target);
  if (entry == null || entry.file.isEmpty) {
    throw WhiteboxUnavailableException(
      'release build but no white-box library is bundled for $target; '
      'release supports macOS, Windows and Linux desktop. Use FLY_SDK_MODE=dev '
      'or pass SdkConfig.whiteboxPath on other platforms.',
    );
  }

  final libName = whiteboxLibraryName(target);
  Uint8List? bytes;
  for (final key in <String>[
    'packages/$packageName/assets/whitebox/${entry.file}',
    'assets/whitebox/${entry.file}',
  ]) {
    try {
      final data = await assetBundle.load(key);
      bytes = data.buffer.asUint8List();
      break;
    } catch (_) {
      // Try the next asset key.
    }
  }
  if (bytes == null) {
    throw WhiteboxUnavailableException(
      'bundled white-box asset ${entry.file} could not be loaded',
    );
  }

  final directory = Directory.systemTemp.createTempSync('flynarwhal_wb_');
  final file = File('${directory.path}${Platform.pathSeparator}$libName');
  await file.writeAsBytes(bytes, flush: true);
  return FfiWhiteboxSigner.open(file.path);
}
