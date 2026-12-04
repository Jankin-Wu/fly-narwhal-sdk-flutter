import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

import 'vectors_test.dart' show loadVectors;

/// Runs only when FLYWB_TEST_LIB points at a white-box library. CI has no
/// native binary, so this stays a no-op there; scripts/cross-language-sign.mjs
/// performs the full signing comparison.
void main() {
  final lib = Platform.environment['FLYWB_TEST_LIB'];
  test('white-box signer produces a 32-char lowercase hex signature', () {
    if (lib == null || lib.isEmpty || !File(lib).existsSync()) return;
    final signer = FfiWhiteboxSigner.open(lib);
    final signature = signer.sign(loadVectors()['fnwbMessage'] as String);
    expect(signature, matches(RegExp(r'^[0-9a-f]{32}$')));
  });
}
