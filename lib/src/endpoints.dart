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
  static const fnBaseUrl = '/api/config/fn-base-url';
  static const danmaku = '/api/danmu/get';

  static String thumbnailScanRun(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id';

  static String thumbnailScanRunFailures(int id) =>
      '/api/analysis/thumbnails/scan/runs/$id/failures';
}

/// fnOS media `/v/api/v1/**` endpoints.
class MediaEndpoints {
  static const login = '/v/api/v1/login';
  static const logout = '/v/api/v1/user/logout';
  static const userInfo = '/v/api/v1/user/info';
  static const mediaDbList = '/v/api/v1/mediadb/list';
  static const mediaDbSum = '/v/api/v1/mediadb/sum';
  static const playList = '/v/api/v1/play/list';
  static const playInfo = '/v/api/v1/play/info';
  static const playPlay = '/v/api/v1/play/play';
  static const playRecord = '/v/api/v1/play/record';
  static const itemList = '/v/api/v1/item/list';
  static const favoriteList = '/v/api/v1/favorite/list';
  static const searchList = '/v/api/v1/search/list';
  static const stream = '/v/api/v1/stream';
  static const favorite = '/v/api/v1/item/favorite';
  static const watched = '/v/api/v1/item/watched';
  static const subtitleSearch = '/v/api/v1/subtitle/search';
  static const subtitleMark = '/v/api/v1/subtitle/mark';

  static String itemDetail(String guid) => '/v/api/v1/item/$guid';
  static String streamList(String guid) => '/v/api/v1/stream/list/$guid';
  static String seasonList(String guid) => '/v/api/v1/season/list/$guid';
  static String episodeList(String guid) => '/v/api/v1/episode/list/$guid';
  static String subtitleDownload(String guid) => '/v/api/v1/subtitle/dl/$guid';
}
