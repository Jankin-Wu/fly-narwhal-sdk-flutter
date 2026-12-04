#!/usr/bin/env dart

// Signs one canonical message per stdin line and prints JSON results.
// Used by scripts/cross-language-sign.mjs; requires a white-box library.
//
//   printf 'FNWB2_...' | dart run tool/sign_message.dart --path <lib>
import 'dart:convert';
import 'dart:io';

import 'package:flynarwhal_sdk/src/whitebox_ffi.dart';

String? _argument(String name, List<String> args) {
  for (var i = 0; i < args.length; i++) {
    if (args[i] == '--$name' && i + 1 < args.length) {
      return args[i + 1];
    }
    if (args[i].startsWith('--$name=')) {
      return args[i].substring(name.length + 3);
    }
  }
  return null;
}

Future<void> main(List<String> arguments) async {
  final path =
      _argument('path', arguments) ?? Platform.environment['FLYWB_LIB'];
  if (path == null || path.isEmpty) {
    stderr.writeln('missing --path <whitebox library>');
    exitCode = 2;
    return;
  }
  final signer = FfiWhiteboxSigner.open(path);
  final lines = await stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())
      .where((line) => line.isNotEmpty)
      .toList();
  for (final line in lines) {
    final message = utf8.decode(base64Decode(line));
    stdout.writeln(
      jsonEncode({'message': line, 'sig': signer.sign(message)}),
    );
  }
}
