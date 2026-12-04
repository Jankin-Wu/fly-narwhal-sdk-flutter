import 'json_utils.dart';

class MediaDb {
  const MediaDb({
    required this.guid,
    required this.title,
    required this.posters,
    required this.category,
    required this.viewType,
    required this.raw,
  });

  final String guid;
  final String title;
  final List<String> posters;
  final String category;
  final int viewType;
  final Map<String, dynamic> raw;

  factory MediaDb.fromJson(Map<String, dynamic> json) {
    return MediaDb(
      guid: readString(json['guid']),
      title: readString(json['title']),
      posters: readStringList(json['posters']),
      category: readString(json['category']),
      viewType: readInt(json['view_type']),
      raw: json,
    );
  }
}

class MediaStreamInfo {
  const MediaStreamInfo({
    required this.resolutions,
    required this.audioType,
    required this.colorRangeType,
    required this.raw,
  });

  final List<String> resolutions;
  final String? audioType;
  final String? colorRangeType;
  final Map<String, dynamic> raw;

  factory MediaStreamInfo.fromJson(Map<String, dynamic> json) {
    final rawRange = json['color_range_type'];
    return MediaStreamInfo(
      resolutions: readStringList(json['resolutions']),
      audioType: readNullableString(json['audio_type']),
      colorRangeType: rawRange is List
          ? (rawRange.isEmpty ? null : rawRange.first?.toString())
          : readNullableString(rawRange),
      raw: json,
    );
  }
}

class MediaItem {
  const MediaItem({
    required this.guid,
    required this.title,
    required this.type,
    required this.poster,
    required this.posterList,
    required this.isFavorite,
    required this.watched,
    required this.voteAverage,
    required this.mediaStream,
    required this.releaseDate,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.firstAirDate,
    required this.lastAirDate,
    required this.numberOfSeasons,
    required this.numberOfEpisodes,
    required this.status,
    required this.overview,
    required this.ancestorGuid,
    required this.ancestorName,
    required this.ancestorCategory,
    required this.duration,
    required this.genres,
    required this.raw,
  });

  final String guid;
  final String title;
  final String? type;
  final String? poster;
  final List<String> posterList;
  final int isFavorite;
  final int? watched;
  final String? voteAverage;
  final MediaStreamInfo? mediaStream;
  final String? releaseDate;
  final int seasonNumber;
  final int episodeNumber;
  final String? firstAirDate;
  final String? lastAirDate;
  final int? numberOfSeasons;
  final int? numberOfEpisodes;
  final String? status;
  final String? overview;
  final String? ancestorGuid;
  final String? ancestorName;
  final String? ancestorCategory;
  final int? duration;
  final List<String> genres;
  final Map<String, dynamic> raw;

  factory MediaItem.fromJson(Map<String, dynamic> json) {
    final rawStream = readMap(json['media_stream']);
    return MediaItem(
      guid: readString(json['guid']),
      title: readString(json['title']),
      type: readNullableString(json['type']),
      poster: readNullableString(json['poster']),
      posterList: readStringList(json['poster_list']),
      isFavorite: readInt(json['is_favorite']),
      watched: json['watched'] == null ? null : readInt(json['watched']),
      voteAverage: readNullableString(json['vote_average']),
      mediaStream:
          rawStream == null ? null : MediaStreamInfo.fromJson(rawStream),
      releaseDate: readNullableString(json['release_date']),
      seasonNumber: readInt(json['season_number']),
      episodeNumber: readInt(json['episode_number']),
      firstAirDate: readNullableString(json['first_air_date']),
      lastAirDate: readNullableString(json['last_air_date']),
      numberOfSeasons: json['number_of_seasons'] == null
          ? null
          : readInt(json['number_of_seasons']),
      numberOfEpisodes: json['number_of_episodes'] == null
          ? null
          : readInt(json['number_of_episodes']),
      status: readNullableString(json['status']),
      overview: readNullableString(json['overview']),
      ancestorGuid: readNullableString(json['ancestor_guid']),
      ancestorName: readNullableString(json['ancestor_name']),
      ancestorCategory: readNullableString(json['ancestor_category']),
      duration: json['duration'] == null ? null : readInt(json['duration']),
      genres: readStringList(json['genres']),
      raw: json,
    );
  }
}

class JumpItem {
  const JumpItem(
      {required this.fvGuid, required this.baseName, required this.raw});

  final String fvGuid;
  final String baseName;
  final Map<String, dynamic> raw;

  factory JumpItem.fromJson(Map<String, dynamic> json) {
    return JumpItem(
      fvGuid: readString(json['fv_guid']),
      baseName: readString(json['base_name']),
      raw: json,
    );
  }
}

class ItemListPage {
  const ItemListPage({
    required this.list,
    required this.total,
    required this.mediaDbName,
    required this.jumpList,
    required this.raw,
  });

  final List<MediaItem> list;
  final int total;
  final String? mediaDbName;
  final List<JumpItem> jumpList;
  final Map<String, dynamic> raw;

  factory ItemListPage.fromJson(Map<String, dynamic> json) {
    return ItemListPage(
      list: readMapList(json['list'])
          .map(MediaItem.fromJson)
          .toList(growable: false),
      total: readInt(json['total']),
      mediaDbName: readNullableString(json['mdb_name']),
      jumpList: readMapList(json['jump_list'])
          .map(JumpItem.fromJson)
          .toList(growable: false),
      raw: json,
    );
  }
}

class ItemListQuery {
  const ItemListQuery({
    this.ancestorGuid,
    this.parentGuid,
    this.excludeGroupedVideo = 1,
    this.page = 1,
    this.pageSize = 50,
    this.sortColumn = 'create_time',
    this.sortType = 'DESC',
    this.tags,
  });

  final String? ancestorGuid;
  final String? parentGuid;
  final int excludeGroupedVideo;
  final int page;
  final int pageSize;
  final String sortColumn;
  final String sortType;
  final Map<String, dynamic>? tags;

  Map<String, dynamic> toJson() => {
        if (ancestorGuid != null && ancestorGuid!.isNotEmpty)
          'ancestor_guid': ancestorGuid,
        if (parentGuid != null && parentGuid!.isNotEmpty)
          'parent_guid': parentGuid,
        'exclude_grouped_video': excludeGroupedVideo,
        'page': page,
        'page_size': pageSize,
        'sort_column': sortColumn,
        'sort_type': sortType,
        if (tags != null) 'tags': tags,
      };
}

class PlayDetail {
  const PlayDetail({
    required this.guid,
    required this.title,
    required this.type,
    required this.poster,
    required this.isFavorite,
    required this.watched,
    required this.voteAverage,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.tvTitle,
    required this.duration,
    required this.ts,
    required this.status,
    required this.parentGuid,
    required this.raw,
  });

  final String guid;
  final String title;
  final String? type;
  final String? poster;
  final int isFavorite;
  final int watched;
  final String? voteAverage;
  final int seasonNumber;
  final int episodeNumber;
  final String? tvTitle;
  final int? duration;
  final int? ts;
  final String? status;
  final String? parentGuid;
  final Map<String, dynamic> raw;

  factory PlayDetail.fromJson(Map<String, dynamic> json) {
    return PlayDetail(
      guid: readString(json['guid']),
      title: readString(json['title']),
      type: readNullableString(json['type']),
      poster: readNullableString(json['poster']),
      isFavorite: readInt(json['is_favorite']),
      watched: readInt(json['watched']),
      voteAverage: readNullableString(json['vote_average']),
      seasonNumber: readInt(json['season_number']),
      episodeNumber: readInt(json['episode_number']),
      tvTitle: readNullableString(json['tv_title']),
      duration: json['duration'] == null ? null : readInt(json['duration']),
      ts: json['ts'] == null ? null : readInt(json['ts']),
      status: readNullableString(json['status']),
      parentGuid: readNullableString(json['parent_guid']),
      raw: json,
    );
  }
}

class FileInfo {
  const FileInfo({
    required this.guid,
    required this.path,
    required this.fileName,
    required this.size,
    required this.timestamp,
    required this.type,
    required this.canPlay,
    required this.playError,
    required this.raw,
  });

  final String guid;
  final String path;
  final String fileName;
  final int size;
  final int timestamp;
  final int type;
  final int canPlay;
  final String playError;
  final Map<String, dynamic> raw;

  factory FileInfo.fromJson(Map<String, dynamic> json) {
    return FileInfo(
      guid: readString(json['guid']),
      path: readString(json['path']),
      fileName: readString(json['file_name']),
      size: readInt(json['size']),
      timestamp: readInt(json['timestamp']),
      type: readInt(json['type']),
      canPlay: readInt(json['can_play']),
      playError: readString(json['play_error']),
      raw: json,
    );
  }
}

class VideoStream {
  const VideoStream({
    required this.mediaGuid,
    required this.title,
    required this.guid,
    required this.resolutionType,
    required this.colorRangeType,
    required this.codecName,
    required this.codecType,
    required this.index,
    required this.width,
    required this.height,
    required this.duration,
    required this.bps,
    required this.progressive,
    required this.ext1,
    required this.isBluray,
    required this.raw,
  });

  final String mediaGuid;
  final String title;
  final String guid;
  final String resolutionType;
  final String colorRangeType;
  final String codecName;
  final String codecType;
  final int index;
  final int width;
  final int height;
  final int duration;
  final int bps;
  final int progressive;
  final int ext1;
  final bool isBluray;
  final Map<String, dynamic> raw;

  static const int ext1NotExist = -1;

  bool get isNotExist => ext1 == ext1NotExist;

  factory VideoStream.fromJson(Map<String, dynamic> json) {
    return VideoStream(
      mediaGuid: readString(json['media_guid']),
      title: readString(json['title']),
      guid: readString(json['guid']),
      resolutionType: readString(json['resolution_type']),
      colorRangeType: readString(json['color_range_type']),
      codecName: readString(json['codec_name']),
      codecType: readString(json['codec_type']),
      index: readInt(json['index']),
      width: readInt(json['width']),
      height: readInt(json['height']),
      duration: readInt(json['duration']),
      bps: readInt(json['bps']),
      progressive: readInt(json['progressive']),
      ext1: readInt(json['ext1']),
      isBluray: readBool(json['is_bluray']),
      raw: json,
    );
  }
}

class AudioStream {
  const AudioStream({
    required this.mediaGuid,
    required this.title,
    required this.guid,
    required this.audioType,
    required this.codecName,
    required this.codecType,
    required this.language,
    required this.channels,
    required this.sampleRate,
    required this.isDefault,
    required this.channelLayout,
    required this.index,
    required this.isFake,
    required this.raw,
  });

  final String mediaGuid;
  final String title;
  final String guid;
  final String audioType;
  final String codecName;
  final String codecType;
  final String language;
  final int channels;
  final String sampleRate;
  final int isDefault;
  final String channelLayout;
  final int index;
  final bool isFake;
  final Map<String, dynamic> raw;

  factory AudioStream.fromJson(Map<String, dynamic> json) {
    return AudioStream(
      mediaGuid: readString(json['media_guid']),
      title: readString(json['title']),
      guid: readString(json['guid']),
      audioType: readString(json['audio_type']),
      codecName: readString(json['codec_name']),
      codecType: readString(json['codec_type']),
      language: readString(json['language']),
      channels: readInt(json['channels']),
      sampleRate: readString(json['sample_rate']),
      isDefault: readInt(json['is_default']),
      channelLayout: readString(json['channel_layout']),
      index: readInt(json['index']),
      isFake: readBool(json['is_fake']),
      raw: json,
    );
  }
}

class SubtitleStream {
  const SubtitleStream({
    required this.mediaGuid,
    required this.title,
    required this.guid,
    required this.codecName,
    required this.language,
    required this.forced,
    required this.index,
    required this.isDefault,
    required this.isExternal,
    required this.format,
    required this.isBitmap,
    required this.raw,
  });

  final String mediaGuid;
  final String title;
  final String guid;
  final String codecName;
  final String language;
  final int forced;
  final int index;
  final int isDefault;
  final int isExternal;
  final String format;
  final int isBitmap;
  final Map<String, dynamic> raw;

  factory SubtitleStream.fromJson(Map<String, dynamic> json) {
    return SubtitleStream(
      mediaGuid: readString(json['media_guid']),
      title: readString(json['title']),
      guid: readString(json['guid']),
      codecName: readString(json['codec_name']),
      language: readString(json['language']),
      forced: readInt(json['forced']),
      index: readInt(json['index']),
      isDefault: readInt(json['is_default']),
      isExternal: readInt(json['is_external']),
      format: readString(json['format']),
      isBitmap: readInt(json['is_bitmap']),
      raw: json,
    );
  }
}

class StreamList {
  const StreamList({
    required this.files,
    required this.videoStreams,
    required this.audioStreams,
    required this.subtitleStreams,
    required this.raw,
  });

  final List<FileInfo> files;
  final List<VideoStream> videoStreams;
  final List<AudioStream> audioStreams;
  final List<SubtitleStream> subtitleStreams;
  final Map<String, dynamic> raw;

  factory StreamList.fromJson(Map<String, dynamic> json) {
    return StreamList(
      files: readMapList(json['files']).map(FileInfo.fromJson).toList(),
      videoStreams:
          readMapList(json['video_streams']).map(VideoStream.fromJson).toList(),
      audioStreams:
          readMapList(json['audio_streams']).map(AudioStream.fromJson).toList(),
      subtitleStreams: readMapList(json['subtitle_streams'])
          .map(SubtitleStream.fromJson)
          .toList(),
      raw: json,
    );
  }
}

class Quality {
  const Quality({
    required this.bitrate,
    required this.resolution,
    required this.progressive,
    required this.isM3u8,
    required this.raw,
  });

  final int bitrate;
  final String resolution;
  final bool progressive;
  final bool isM3u8;
  final Map<String, dynamic> raw;

  factory Quality.fromJson(Map<String, dynamic> json) {
    return Quality(
      bitrate: readInt(json['bitrate']),
      resolution: readString(json['resolution']),
      progressive: readBool(json['progressive']),
      isM3u8: readBool(json['is_m3u8']),
      raw: json,
    );
  }
}

class DirectLinkQuality {
  const DirectLinkQuality({
    required this.bitrate,
    required this.resolution,
    required this.progressive,
    required this.url,
    required this.isM3u8,
    required this.expiredAt,
    required this.raw,
  });

  final int bitrate;
  final String resolution;
  final bool progressive;
  final String url;
  final bool isM3u8;
  final int expiredAt;
  final Map<String, dynamic> raw;

  factory DirectLinkQuality.fromJson(Map<String, dynamic> json) {
    return DirectLinkQuality(
      bitrate: readInt(json['bitrate']),
      resolution: readString(json['resolution']),
      progressive: readBool(json['progressive']),
      url: readString(json['url']),
      isM3u8: readBool(json['is_m3u8']),
      expiredAt: readInt(json['expiredAt']),
      raw: json,
    );
  }
}

class CloudStorageInfo {
  const CloudStorageInfo({
    required this.cloudStorageType,
    required this.cloudNickName,
    required this.valid,
    required this.disabled,
    required this.isVip,
    required this.raw,
  });

  final int? cloudStorageType;
  final String? cloudNickName;
  final bool? valid;
  final bool? disabled;
  final bool? isVip;
  final Map<String, dynamic> raw;

  factory CloudStorageInfo.fromJson(Map<String, dynamic> json) {
    return CloudStorageInfo(
      cloudStorageType: json['cloud_storage_type'] == null
          ? null
          : readInt(json['cloud_storage_type']),
      cloudNickName: readNullableString(json['cloud_nick_name']),
      valid: json['valid'] is bool ? json['valid'] as bool : null,
      disabled: json['disabled'] is bool ? json['disabled'] as bool : null,
      isVip: json['is_vip'] is bool ? json['is_vip'] as bool : null,
      raw: json,
    );
  }
}

class StreamInfo {
  const StreamInfo({
    required this.videoStream,
    required this.audioStreams,
    required this.subtitleStreams,
    required this.fileStream,
    required this.qualities,
    required this.cloudStorageInfo,
    required this.directLinkQualities,
    required this.directLinkAudioStreams,
    required this.headers,
    required this.raw,
  });

  final VideoStream? videoStream;
  final List<AudioStream> audioStreams;
  final List<SubtitleStream> subtitleStreams;
  final FileInfo? fileStream;
  final List<Quality> qualities;
  final CloudStorageInfo? cloudStorageInfo;
  final List<DirectLinkQuality> directLinkQualities;
  final List<AudioStream> directLinkAudioStreams;
  final Map<String, dynamic>? headers;
  final Map<String, dynamic> raw;

  factory StreamInfo.fromJson(Map<String, dynamic> json) {
    final rawFile = readMap(json['file_stream']);
    final rawCloud = readMap(json['cloud_storage_info']);
    return StreamInfo(
      videoStream: readMap(json['video_stream']) == null
          ? null
          : VideoStream.fromJson(readMap(json['video_stream'])!),
      audioStreams:
          readMapList(json['audio_streams']).map(AudioStream.fromJson).toList(),
      subtitleStreams: readMapList(json['subtitle_streams'])
          .map(SubtitleStream.fromJson)
          .toList(),
      fileStream: rawFile == null ? null : FileInfo.fromJson(rawFile),
      qualities: readMapList(json['qualities']).map(Quality.fromJson).toList(),
      cloudStorageInfo:
          rawCloud == null ? null : CloudStorageInfo.fromJson(rawCloud),
      directLinkQualities: readMapList(json['direct_link_qualities'])
          .map(DirectLinkQuality.fromJson)
          .toList(),
      directLinkAudioStreams: readMapList(json['direct_link_audio_streams'])
          .map(AudioStream.fromJson)
          .toList(),
      headers: readMap(json['header']),
      raw: json,
    );
  }
}

class PlayConfig {
  const PlayConfig({
    required this.guid,
    required this.skipOpening,
    required this.skipEnding,
    required this.raw,
  });

  final String? guid;
  final int? skipOpening;
  final int? skipEnding;
  final Map<String, dynamic> raw;

  factory PlayConfig.fromJson(Map<String, dynamic> json) {
    return PlayConfig(
      guid: readNullableString(json['guid']),
      skipOpening:
          json['skip_opening'] == null ? null : readInt(json['skip_opening']),
      skipEnding:
          json['skip_ending'] == null ? null : readInt(json['skip_ending']),
      raw: json,
    );
  }
}

class ItemDetail {
  const ItemDetail({
    required this.guid,
    required this.title,
    required this.tvTitle,
    required this.parentTitle,
    required this.type,
    required this.poster,
    required this.backdrops,
    required this.overview,
    required this.voteAverage,
    required this.releaseDate,
    required this.isFavorite,
    required this.isWatched,
    required this.seasonNumber,
    required this.episodeNumber,
    required this.numberOfSeasons,
    required this.numberOfEpisodes,
    required this.duration,
    required this.canPlay,
    required this.playError,
    required this.parentGuid,
    required this.ancestorName,
    required this.ancestorCategory,
    required this.raw,
  });

  final String guid;
  final String title;
  final String tvTitle;
  final String parentTitle;
  final String type;
  final String? poster;
  final String? backdrops;
  final String? overview;
  final String voteAverage;
  final String? releaseDate;
  final int isFavorite;
  final int isWatched;
  final int seasonNumber;
  final int episodeNumber;
  final int numberOfSeasons;
  final int numberOfEpisodes;
  final int duration;
  final int canPlay;
  final String playError;
  final String parentGuid;
  final String ancestorName;
  final String? ancestorCategory;
  final Map<String, dynamic> raw;

  factory ItemDetail.fromJson(Map<String, dynamic> json) {
    return ItemDetail(
      guid: readString(json['guid']),
      title: readString(json['title']),
      tvTitle: readString(json['tv_title']),
      parentTitle: readString(json['parent_title']),
      type: readString(json['type']),
      poster: readNullableString(json['posters']) ??
          readNullableString(json['poster']),
      backdrops: readNullableString(json['backdrops']),
      overview: readNullableString(json['overview']),
      voteAverage: readString(json['vote_average']),
      releaseDate: readNullableString(json['release_date']),
      isFavorite: readInt(json['is_favorite']),
      isWatched: readInt(json['is_watched']),
      seasonNumber: readInt(json['season_number']),
      episodeNumber: readInt(json['episode_number']),
      numberOfSeasons: readInt(json['number_of_seasons']),
      numberOfEpisodes: readInt(json['number_of_episodes']),
      duration: readInt(json['duration']),
      canPlay: readInt(json['can_play']),
      playError: readString(json['play_error']),
      parentGuid: readString(json['parent_guid']),
      ancestorName: readString(json['ancestor_name']),
      ancestorCategory: readNullableString(json['ancestor_category']),
      raw: json,
    );
  }
}

class PlayInfo {
  const PlayInfo({
    required this.grandGuid,
    required this.guid,
    required this.parentGuid,
    required this.playConfig,
    required this.ts,
    required this.type,
    required this.videoGuid,
    required this.audioGuid,
    required this.subtitleGuid,
    required this.mediaGuid,
    required this.item,
    required this.directLinkAudioIndex,
    required this.raw,
  });

  final String grandGuid;
  final String guid;
  final String parentGuid;
  final PlayConfig? playConfig;
  final int ts;
  final String type;
  final String videoGuid;
  final String audioGuid;
  final String subtitleGuid;
  final String mediaGuid;
  final ItemDetail? item;
  final int directLinkAudioIndex;
  final Map<String, dynamic> raw;

  factory PlayInfo.fromJson(Map<String, dynamic> json) {
    final rawPlayConfig = readMap(json['play_config']);
    final rawItem = readMap(json['item']);
    return PlayInfo(
      grandGuid: readString(json['grand_guid']),
      guid: readString(json['guid']),
      parentGuid: readString(json['parent_guid']),
      playConfig:
          rawPlayConfig == null ? null : PlayConfig.fromJson(rawPlayConfig),
      ts: readInt(json['ts']),
      type: readString(json['type']),
      videoGuid: readString(json['video_guid']),
      audioGuid: readString(json['audio_guid']),
      subtitleGuid: readString(json['subtitle_guid']),
      mediaGuid: readString(json['media_guid']),
      item: rawItem == null ? null : ItemDetail.fromJson(rawItem),
      directLinkAudioIndex: readInt(json['direct_link_audio_index']),
      raw: json,
    );
  }
}

class PlayVideoResponse {
  const PlayVideoResponse({required this.playLink, required this.raw});

  final String playLink;
  final Map<String, dynamic> raw;

  factory PlayVideoResponse.fromJson(Map<String, dynamic> json) {
    return PlayVideoResponse(
      playLink: readString(json['play_link']),
      raw: json,
    );
  }
}

class StreamRequest {
  const StreamRequest({
    required this.mediaGuid,
    this.ip,
    this.level = 0,
    this.header,
  });

  final String mediaGuid;
  final String? ip;
  final int level;
  final Map<String, dynamic>? header;

  Map<String, dynamic> toJson() => {
        'media_guid': mediaGuid,
        if (ip != null) 'ip': ip,
        'level': level,
        if (header != null) 'header': header,
      };
}

/// Body of `POST /v/api/v1/play/play`.
///
/// `video_encoder` / `audio_encoder` must be concrete encoders (`h264`/`hevc`,
/// `aac`/...), never the source codec name: the server answers 8192
/// ParameterError when the encoder is missing or unsupported.
class PlayPlayRequest {
  const PlayPlayRequest({
    required this.mediaGuid,
    required this.videoGuid,
    required this.videoEncoder,
    required this.resolution,
    required this.bitrate,
    required this.audioGuid,
    this.startTimestamp = 0,
    this.audioEncoder = 'aac',
    this.subtitleGuid = '',
    this.channels = 2,
    this.forcedSdr = 0,
  });

  final String mediaGuid;
  final String videoGuid;
  final String videoEncoder;
  final String resolution;
  final int bitrate;
  final int startTimestamp;
  final String audioEncoder;
  final String audioGuid;
  final String subtitleGuid;
  final int channels;
  final int forcedSdr;

  Map<String, dynamic> toJson() => {
        'media_guid': mediaGuid,
        'video_guid': videoGuid,
        'video_encoder': videoEncoder,
        'resolution': resolution,
        'bitrate': bitrate,
        'startTimestamp': startTimestamp,
        'audio_encoder': audioEncoder,
        'audio_guid': audioGuid,
        'subtitle_guid': subtitleGuid,
        'channels': channels,
        'forced_sdr': forcedSdr,
      };
}

class PlayRecordRequest {
  const PlayRecordRequest({
    required this.itemGuid,
    required this.mediaGuid,
    required this.videoGuid,
    required this.audioGuid,
    this.subtitleGuid,
    this.resolution = '',
    this.bitrate = 0,
    this.ts = 0,
    this.duration = 0,
    this.playLink,
    required this.instanceId,
    this.directLinkAudioIndex = 0,
    this.lan = '',
    this.instanceName = '',
  });

  final String itemGuid;
  final String mediaGuid;
  final String videoGuid;
  final String audioGuid;
  final String? subtitleGuid;
  final String resolution;
  final int bitrate;
  final int ts;
  final int duration;
  final String? playLink;
  final String instanceId;
  final int directLinkAudioIndex;
  final String lan;
  final String instanceName;

  Map<String, dynamic> toJson() => {
        'item_guid': itemGuid,
        'media_guid': mediaGuid,
        'video_guid': videoGuid,
        'audio_guid': audioGuid,
        if (subtitleGuid != null) 'subtitle_guid': subtitleGuid,
        'resolution': resolution,
        'bitrate': bitrate,
        'ts': ts,
        'duration': duration,
        if (playLink != null) 'play_link': playLink,
        'instance_id': instanceId,
        'direct_link_audio_index': directLinkAudioIndex,
        'lan': lan,
        'instance_name': instanceName,
      };
}
