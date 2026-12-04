import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';

/// Confirms the demo build can load the bundled white-box library in release
/// mode. Dev builds carry no library and are skipped.
void main() {
  const mode = String.fromEnvironment('FLY_SDK_MODE', defaultValue: 'release');

  test('demo bundle loads the white-box signer', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    if (mode != 'release') return;
    final signer = await loadWhiteboxSigner(mode: SdkMode.release);
    expect(signer, isNotNull);
    expect(signer!.sign('FNWB2_demo'), matches(RegExp(r'^[0-9a-f]{32}$')));
  });
}
