/// FlyNarwhal `/api/**` endpoints.
class ServerEndpoints {
  static const version = '/api/config/version';
  static const clientActivate = '/api/client/activate';
  static const clientMe = '/api/client/me';
  static const analyze = '/api/analysis/analyze';
  static const seasonStatus = '/api/analysis/season/status';
  static const analysisStatus = '/api/analysis/status';
  static const segments = '/api/analysis/segments';
  static const smartSkipConfig = '/api/analysis/smart-skip-config';
  static const hardwareAcceleration = '/api/analysis/hardware-acceleration';
  static const gpuDecodeConfig = '/api/analysis/gpu-config';
  static const thumbnailsGenerate = '/api/analysis/thumbnails/generate';
  static const thumbnailsStatus = '/api/analysis/thumbnails/status';
  static const thumbnailsSprite = '/api/analysis/thumbnails/sprite';
  static const thumbnailScanConfig = '/api/analysis/thumbnails/scan/config';
  static const thumbnailScanTrigger = '/api/analysis/thumbnails/scan/trigger';
  static const thumbnailScanCronPreview =
      '/api/analysis/thumbnails/scan/cron/preview';
  static const danmaku = '/api/danmu/get';
  static const danmuSourceConfig = '/api/danmu/source-config';
  static const danmuSourceConfigDandan = '/api/danmu/source-config/dandan';
  static const danmuSourceConfigFallback = '/api/danmu/source-config/fallback';
  static const danmuSourceConfigDandanAccount =
      '/api/danmu/source-config/dandan-account';
  static const danmuSourceConfigDandanPreferred =
      '/api/danmu/source-config/dandan-preferred';
  static const danmuSourceConfigDandanAccountTest =
      '/api/danmu/source-config/dandan-account/test';

  static String thumbnailScanRun(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id';

  static String thumbnailScanRunFailures(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id/failures';
}
