/// FlyNarwhal `/api/**` endpoints.
class ServerEndpoints {
  static const version = '/api/config/version';
  static const clientActivate = '/api/client/activate';
  static const clientMe = '/api/client/me';
  static const updateStart = '/api/config/update/start';
  static const analyze = '/api/analysis/analyze';
  static const seasonStatus = '/api/analysis/season/status';
  static const analysisStatus = '/api/analysis/status';
  static const segments = '/api/analysis/segments';
  static const smartSkipConfig = '/api/analysis/smart-skip-config';
  static const hardwareAcceleration = '/api/analysis/hardware-acceleration';
  static const thumbnailsGenerate = '/api/analysis/thumbnails/generate';
  static const thumbnailsStatus = '/api/analysis/thumbnails/status';
  static const thumbnailsSprite = '/api/analysis/thumbnails/sprite';
  static const danmaku = '/api/danmu/get';

  static String thumbnailScanRun(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id';

  static String thumbnailScanRunFailures(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id/failures';
}
