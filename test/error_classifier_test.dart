import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:flynarwhal_sdk/flynarwhal_sdk.dart';
import 'package:http/http.dart' as http;

void main() {
  group('classifyFlyNarwhalError', () {
    test('maps config and white-box setup failures', () {
      expect(
        classifyFlyNarwhalError(const SdkConfigException('bad config')).kind,
        FlyNarwhalErrorKind.config,
      );
      expect(
        classifyFlyNarwhalError(
          const WhiteboxUnavailableException('missing library'),
        ).kind,
        FlyNarwhalErrorKind.config,
      );
      expect(
        classifyFlyNarwhalError(
          const WhiteboxSigningException('signing failed'),
        ).kind,
        FlyNarwhalErrorKind.config,
      );
    });

    test('maps unreachable and timeout errors as retryable network errors', () {
      for (final error in <Object>[
        const ServerUnreachableException('down', path: '/api/x'),
        TimeoutException('slow'),
        const SocketException('refused'),
        http.ClientException('connection failed'),
      ]) {
        final info = classifyFlyNarwhalError(error);
        expect(info.kind, FlyNarwhalErrorKind.network);
        expect(info.retryable, isTrue);
      }
    });

    test('maps every authorization code to authCode', () {
      for (var code = 4101; code <= 4107; code++) {
        final info = classifyFlyNarwhalError(
          AuthCodeException(code, 'auth rejected', path: '/api/x'),
        );
        expect(info.kind, FlyNarwhalErrorKind.authCode);
        expect(info.code, code);
        expect(info.retryable, isFalse);
        expect(info.message, 'auth rejected');
      }
      final unsupported = classifyFlyNarwhalError(
          const UnsupportedAuthCodeException('need FNK2'));
      expect(unsupported.kind, FlyNarwhalErrorKind.authCode);
      expect(unsupported.code, 4101);
    });

    test('maps client version, build proof, and legacy auth errors', () {
      final version = classifyFlyNarwhalError(
        const ClientVersionTooLowException('upgrade', path: '/api/x'),
      );
      expect(version.kind, FlyNarwhalErrorKind.clientVersion);
      expect(version.code, 4001);

      expect(
        classifyFlyNarwhalError(
          const BuildProofRequiredException('proof required'),
        ).kind,
        FlyNarwhalErrorKind.buildProof,
      );
      expect(
        classifyFlyNarwhalError(
          const LegacyAuthDisabledException('legacy disabled'),
        ).kind,
        FlyNarwhalErrorKind.legacyAuthDisabled,
      );
    });

    test('marks 404 on a listed feature path as unsupportedFeature', () {
      const path = '/api/analysis/thumbnails/scan/config';
      final info = classifyFlyNarwhalError(
        const FlyNarwhalHttpException(
          'HTTP 404',
          httpStatus: 404,
          path: path,
        ),
        unsupportedPaths: {path},
      );
      expect(info.kind, FlyNarwhalErrorKind.unsupportedFeature);
      expect(info.httpStatus, 404);
      expect(info.retryable, isFalse);
    });

    test('leaves an unlisted 404 as a non-retryable HTTP error', () {
      final info = classifyFlyNarwhalError(
        const FlyNarwhalHttpException(
          'HTTP 404',
          httpStatus: 404,
          path: '/api/analysis/thumbnails/status',
        ),
        unsupportedPaths: {'/api/analysis/thumbnails/scan/config'},
      );
      expect(info.kind, FlyNarwhalErrorKind.http);
      expect(info.retryable, isFalse);
    });

    test('retries 5xx and does not retry other 4xx', () {
      final serverError = classifyFlyNarwhalError(
        const FlyNarwhalHttpException(
          'HTTP 503',
          httpStatus: 503,
          path: '/api/x',
        ),
      );
      expect(serverError.kind, FlyNarwhalErrorKind.http);
      expect(serverError.retryable, isTrue);

      for (final status in <int>[400, 401, 404, 429]) {
        final info = classifyFlyNarwhalError(
          FlyNarwhalHttpException(
            'HTTP $status',
            httpStatus: status,
            path: '/api/x',
          ),
        );
        expect(info.kind, FlyNarwhalErrorKind.http);
        expect(info.retryable, isFalse, reason: 'status $status');
      }

      final baseServer = classifyFlyNarwhalError(
        const FlyNarwhalException('HTTP 502', httpStatus: 502),
      );
      expect(baseServer.kind, FlyNarwhalErrorKind.http);
      expect(baseServer.retryable, isTrue);

      final baseClient = classifyFlyNarwhalError(
        const FlyNarwhalException('HTTP 400', httpStatus: 400),
      );
      expect(baseClient.kind, FlyNarwhalErrorKind.http);
      expect(baseClient.retryable, isFalse);
    });

    test('maps business envelopes and leaves bare exceptions unknown', () {
      final business = classifyFlyNarwhalError(
        const FlyNarwhalException('business failed', code: 500),
      );
      expect(business.kind, FlyNarwhalErrorKind.business);
      expect(business.code, 500);
      expect(business.retryable, isFalse);
      expect(business.message, 'business failed');

      final bare = classifyFlyNarwhalError(
        const FlyNarwhalException('bare failure'),
      );
      expect(bare.kind, FlyNarwhalErrorKind.unknown);
      expect(bare.retryable, isFalse);

      final arbitrary = classifyFlyNarwhalError(Exception('boom'));
      expect(arbitrary.kind, FlyNarwhalErrorKind.unknown);
      expect(arbitrary.message, contains('boom'));
    });

    test('recognizes typed codes even on a base exception', () {
      expect(
        classifyFlyNarwhalError(
          const FlyNarwhalException('too low', code: 4001),
        ).kind,
        FlyNarwhalErrorKind.clientVersion,
      );
      expect(
        classifyFlyNarwhalError(
          const FlyNarwhalException('auth', code: 4107),
        ).kind,
        FlyNarwhalErrorKind.authCode,
      );
      expect(
        classifyFlyNarwhalError(
          const FlyNarwhalException('proof', code: 4108),
        ).kind,
        FlyNarwhalErrorKind.buildProof,
      );
      expect(
        classifyFlyNarwhalError(
          const FlyNarwhalException('legacy', code: 4109),
        ).kind,
        FlyNarwhalErrorKind.legacyAuthDisabled,
      );
    });
  });
}
