import 'json_utils.dart';

/// Dandanplay relay source (`POST /api/danmu/source-config/dandan`).
class DanmuDandanConfig {
  const DanmuDandanConfig({
    this.url = '',
    this.enabled = false,
    this.priority,
  });

  final String url;
  final bool enabled;

  /// 0 = preferred, 1 = fallback; null when the server has never been told.
  final int? priority;

  factory DanmuDandanConfig.fromJson(Map<String, dynamic> json) {
    return DanmuDandanConfig(
      url: readString(json['url']).trim(),
      enabled: readBool(json['enabled']),
      priority: readNullableInt(json['priority']),
    );
  }

  Map<String, dynamic> toJson() => {
        'url': url,
        'enabled': enabled,
        if (priority != null) 'priority': priority,
      };
}

/// One third-party fallback danmu server row.
class DanmuFallbackServer {
  const DanmuFallbackServer({
    this.id,
    this.name,
    required this.url,
    this.enabled = true,
  });

  /// Null for entries that only exist client-side and have not been saved.
  final int? id;
  final String? name;
  final String url;
  final bool enabled;

  factory DanmuFallbackServer.fromJson(Map<String, dynamic> json) {
    final name = readNullableString(json['name'])?.trim();
    return DanmuFallbackServer(
      id: readNullableInt(json['id']),
      name: name == null || name.isEmpty ? null : name,
      url: readString(json['url']).trim(),
      enabled: readBool(json['enabled']),
    );
  }

  Map<String, dynamic> toJson() => {
        if (id != null) 'id': id,
        if (name != null) 'name': name,
        'url': url,
        'enabled': enabled,
      };
}

/// Dandanplay open-network application credentials.
class DanmuAccount {
  const DanmuAccount({
    this.appId = '',
    this.appSecret = '',
    this.enabled = false,
    this.priority,
  });

  final String appId;
  final String appSecret;
  final bool enabled;

  /// 0 = preferred, 1 = fallback; null when the server has never been told.
  final int? priority;

  bool get hasCredentials => appId.isNotEmpty && appSecret.isNotEmpty;
  bool get isActive => enabled && hasCredentials;

  factory DanmuAccount.fromJson(Map<String, dynamic> json) {
    return DanmuAccount(
      appId: readString(json['app_id']).trim(),
      appSecret: readString(json['app_secret']).trim(),
      enabled: readBool(json['enabled']),
      priority: readNullableInt(json['priority']),
    );
  }

  Map<String, dynamic> toJson() => {
        'app_id': appId,
        'app_secret': appSecret,
        'enabled': enabled,
        if (priority != null) 'priority': priority,
      };
}

/// Runtime-editable danmu source configuration.
class DanmuSourceConfig {
  const DanmuSourceConfig({
    this.dandan = const DanmuDandanConfig(),
    this.fallbackServers = const [],
    this.dandanAccount = const DanmuAccount(),
    required this.raw,
  });

  final DanmuDandanConfig dandan;
  final List<DanmuFallbackServer> fallbackServers;
  final DanmuAccount dandanAccount;
  final Map<String, dynamic> raw;

  factory DanmuSourceConfig.fromJson(Map<String, dynamic> json) {
    return DanmuSourceConfig(
      dandan: DanmuDandanConfig.fromJson(readMap(json['dandan']) ?? const {}),
      fallbackServers: readMapList(json['fallback_servers'])
          .map(DanmuFallbackServer.fromJson)
          .toList(growable: false),
      dandanAccount:
          DanmuAccount.fromJson(readMap(json['dandan_account']) ?? const {}),
      raw: json,
    );
  }
}

/// Probe outcome from `POST /api/danmu/source-config/dandan-account/test`.
class DanmuProbeResult {
  const DanmuProbeResult({
    required this.ok,
    required this.detail,
    required this.raw,
  });

  final bool ok;

  /// Message the settings page shows; failure reasons are appended.
  final String detail;
  final Map<String, dynamic> raw;

  factory DanmuProbeResult.fromJson(Map<String, dynamic> json) {
    return DanmuProbeResult(
      ok: readBool(json['ok']),
      detail: readString(json['detail']),
      raw: json,
    );
  }
}
