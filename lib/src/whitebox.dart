import 'dart:convert';
import 'dart:io';

import 'config.dart';
import 'errors.dart';
import 'instance_id.dart' show resolveWhiteboxTarget, whiteboxLibraryName;
import 'whitebox_ffi.dart';

export 'whitebox_ffi.dart' show FfiWhiteboxSigner, openWhiteboxSignerFromPath;

/// Candidate locations of the white-box library bundled into a desktop app.
///
/// The native plugin copies the library for the build target into the app
/// bundle; these are the standard locations for each desktop platform.
List<String> bundledWhiteboxPaths({String? executablePath}) {
  final executable = executablePath ?? Platform.resolvedExecutable;
  final executableDirectory = File(executable).parent.path;
  final separator = Platform.pathSeparator;

  if (Platform.isMacOS) {
    final frameworks = <String>[
      executableDirectory,
      '..',
      'Frameworks',
    ].join(separator);
    return <String>[
      <String>[
        frameworks,
        'fnwb.framework',
        'Versions',
        'A',
        'fnwb',
      ].join(separator),
      <String>[frameworks, 'fnwb.framework', 'fnwb'].join(separator),
      <String>[executableDirectory, 'libfly_narwhal_wb.dylib'].join(separator),
    ];
  }
  if (Platform.isWindows) {
    return <String>[
      <String>[executableDirectory, 'fly_narwhal_wb.dll'].join(separator),
    ];
  }
  if (Platform.isLinux) {
    return <String>[
      <String>[executableDirectory, 'lib', 'libfly_narwhal_wb.so']
          .join(separator),
      <String>[executableDirectory, 'libfly_narwhal_wb.so'].join(separator),
    ];
  }
  return const <String>[];
}

/// Loads the white-box signer for release builds.
///
/// Preference order:
/// 1. explicit [path];
/// 2. the library bundled for the current desktop target;
/// 3. the package's `whitebox/<target>/` directory (available to tests and
///    command-line tools, not to a packaged app).
///
/// In dev mode this returns null and no library is opened.
Future<WhiteboxSignerLike?> loadWhiteboxSigner({
  required SdkMode mode,
  String? path,
  String? executablePath,
  String? packageRoot,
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

  for (final candidate in bundledWhiteboxPaths(
    executablePath: executablePath,
  )) {
    if (File(candidate).existsSync()) {
      return FfiWhiteboxSigner.open(candidate);
    }
  }

  final fromPackage = await _packageSourceLibrary(packageRoot: packageRoot);
  if (fromPackage != null) {
    return FfiWhiteboxSigner.open(fromPackage);
  }

  final target = _targetFromEnvironment();
  throw WhiteboxUnavailableException(
    'release build but no white-box library is bundled for $target; '
    'release supports macOS, Windows and Linux desktop. Use FLY_SDK_MODE=dev '
    'or pass SdkConfig.whiteboxPath on other platforms.',
  );
}

String _targetFromEnvironment() {
  final environment = Platform.environment;
  return resolveWhiteboxTarget(
    os: environment['FLY_SDK_WB_OS'],
    arch: environment['FLY_SDK_WB_ARCH'],
  );
}

Future<String?> _packageSourceLibrary({String? packageRoot}) async {
  final root = packageRoot ?? _packageRootFromPackageConfig();
  if (root == null || root.isEmpty) return null;

  final target = _targetFromEnvironment();
  final file = File(<String>[
    root,
    'whitebox',
    target,
    whiteboxLibraryName(target),
  ].join(Platform.pathSeparator));
  return file.existsSync() ? file.path : null;
}

/// Locates this package's source directory through the nearest
/// `.dart_tool/package_config.json`. Available to tests and command-line tools;
/// a packaged app has no package config and falls back to the bundled library.
String? _packageRootFromPackageConfig() {
  var directory = Directory.current;
  for (var depth = 0; depth < 16; depth++) {
    final config = File(<String>[
      directory.path,
      '.dart_tool',
      'package_config.json',
    ].join(Platform.pathSeparator));
    if (config.existsSync()) {
      try {
        final decoded = jsonDecode(config.readAsStringSync());
        final packages = decoded is Map ? decoded['packages'] : null;
        if (packages is List) {
          for (final entry in packages) {
            if (entry is Map && entry['name'] == 'flynarwhal_sdk') {
              final rootUri = entry['rootUri']?.toString();
              if (rootUri != null && rootUri.isNotEmpty) {
                final resolved = config.uri.resolve(rootUri);
                if (resolved.scheme == 'file') {
                  return Directory.fromUri(resolved).path;
                }
              }
            }
          }
        }
      } catch (_) {
        // Ignore malformed package configs and keep walking up.
      }
    }
    final parent = directory.parent;
    if (parent.path == directory.path) break;
    directory = parent;
  }
  return null;
}
