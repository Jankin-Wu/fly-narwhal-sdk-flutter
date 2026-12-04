import 'json_utils.dart';

class Danmaku {
  const Danmaku({
    required this.text,
    required this.time,
    required this.color,
    required this.border,
    required this.mode,
  });

  final String text;
  final double time;
  final String color;
  final bool border;
  final int mode;

  factory Danmaku.fromJson(Map<String, dynamic> json) {
    return Danmaku(
      text: readString(json['text']),
      time: readDouble(json['time']),
      color: readString(json['color'], '#FFFFFF'),
      border: readBool(json['border']),
      mode: readInt(json['mode']),
    );
  }
}

class DanmakuQuery {
  const DanmakuQuery({
    required this.doubanId,
    required this.episodeNumber,
    required this.episodeTitle,
    required this.title,
    required this.seasonNumber,
    required this.season,
    required this.guid,
    required this.parentGuid,
  });

  final String doubanId;
  final int episodeNumber;
  final String episodeTitle;
  final String title;
  final int seasonNumber;
  final bool season;
  final String guid;
  final String parentGuid;

  Map<String, dynamic> toQueryParameters() => {
        'douban_id': doubanId,
        'episode_number': episodeNumber,
        'episode_title': episodeTitle,
        'title': title,
        'season_number': seasonNumber,
        'season': season,
        'guid': guid,
        'parent_guid': parentGuid,
      };
}
