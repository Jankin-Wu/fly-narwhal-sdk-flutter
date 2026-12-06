/// FlyNarwhal client SDK for Flutter/Dart.
///
/// ```dart
/// final client = await FlyNarwhalClient.create(
///   SdkConfig(serverBaseUrl: 'https://nas.local:5365', authCode: 'FNK2_...'),
/// );
/// print(await client.server.getVersion());
/// ```
library;

export 'src/analysis_watcher.dart';
export 'src/apis/analysis_api.dart';
export 'src/apis/danmu_api.dart';
export 'src/apis/server_api.dart';
export 'src/client.dart';
export 'src/client_code.dart';
export 'src/config.dart';
export 'src/constants.dart' show sdkVersion;
export 'src/cron.dart';
export 'src/danmaku_selection.dart';
export 'src/crypto.dart'
    show
        decodeBase64UrlNoPadding,
        decryptResponseEnvelope,
        deriveResponseKey,
        deriveSignKey,
        encodeBase64UrlNoPadding,
        hmacSha256Hex,
        md5Hex,
        randomBytes,
        randomHex,
        sha256Hex;
export 'src/endpoints.dart';
export 'src/error_classifier.dart';
export 'src/errors.dart';
export 'src/instance_id.dart'
    show
        buildInstanceId,
        generateInstanceId,
        generateInstanceIdRandomHex,
        normalizeChipModelSegment,
        normalizeInstanceIdSegment,
        parseOsReleaseId,
        readLinuxDistributionId,
        readLinuxMachineId,
        readMacChipBrandString,
        readMacModelIdentifier,
        resolveHostEnvironment,
        resolveHostProjectName,
        resolveInstanceIdDeviceSegment,
        resolveInstanceIdEnvironment,
        resolveInstanceIdPlatformSegment,
        resolveWhiteboxTarget,
        shortMachineId;
export 'src/models/models.dart';
export 'src/thumbnail_preview.dart';
export 'src/signing.dart'
    show
        FnauthSignature,
        buildDataJsonMd5,
        buildFnwbMessage,
        generateFnauth;
export 'src/transport.dart' show ApiResponse, SseEvent, Transport;
export 'src/whitebox.dart'
    show FfiWhiteboxSigner, loadWhiteboxSigner;
