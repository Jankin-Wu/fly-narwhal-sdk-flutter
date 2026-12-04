import 'json_utils.dart';

class ClientCodeInfo {
  const ClientCodeInfo({
    required this.name,
    required this.expireTime,
    required this.permanent,
    required this.status,
    required this.scope,
    required this.boundInstanceId,
    required this.boundInstanceLabel,
    required this.serverTime,
    required this.raw,
  });

  final String name;
  final int? expireTime;
  final bool permanent;
  final String status;
  final String scope;
  final String? boundInstanceId;
  final String? boundInstanceLabel;
  final int serverTime;
  final Map<String, dynamic> raw;

  bool get isReadOnly => scope == 'READ_ONLY';

  bool get isExpired =>
      !permanent &&
      expireTime != null &&
      expireTime! < DateTime.now().millisecondsSinceEpoch;

  factory ClientCodeInfo.fromJson(Map<String, dynamic> json) {
    return ClientCodeInfo(
      name: readString(json['name']),
      expireTime:
          json['expireTime'] == null ? null : readInt(json['expireTime']),
      permanent: readBool(json['permanent']),
      status: readString(json['status'], 'ACTIVE'),
      scope: readString(json['scope'], 'READ_WRITE'),
      boundInstanceId: readNullableString(json['boundInstanceId']),
      boundInstanceLabel: readNullableString(json['boundInstanceLabel']),
      serverTime: readInt(json['serverTime']),
      raw: json,
    );
  }
}

class LoginResponse {
  const LoginResponse({required this.token, required this.raw});

  final String token;
  final Map<String, dynamic> raw;

  factory LoginResponse.fromJson(Map<String, dynamic> json) {
    return LoginResponse(token: readString(json['token']), raw: json);
  }
}

class UserInfo {
  const UserInfo({
    required this.guid,
    required this.username,
    required this.isAdmin,
    required this.raw,
  });

  final String guid;
  final String username;
  final int isAdmin;
  final Map<String, dynamic> raw;

  factory UserInfo.fromJson(Map<String, dynamic> json) {
    return UserInfo(
      guid: readString(json['guid']),
      username: readString(json['username']),
      isAdmin: readInt(json['is_admin']),
      raw: json,
    );
  }
}
