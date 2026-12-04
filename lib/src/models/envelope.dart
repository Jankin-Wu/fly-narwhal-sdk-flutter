import 'json_utils.dart';

/// FlyNarwhal `/api/**` response envelope.
class SmartAnalysisResult {
  const SmartAnalysisResult({
    this.code = 0,
    this.msg = '',
    this.data,
    this.success,
    this.encrypted,
  });

  final int code;
  final String msg;
  final dynamic data;
  final bool? success;
  final bool? encrypted;

  bool get isSuccess =>
      success == true || code == 0 || (code >= 200 && code <= 299);

  factory SmartAnalysisResult.fromJson(Map<String, dynamic> json) {
    return SmartAnalysisResult(
      code: readInt(json['code']),
      msg: readString(json['msg']),
      data: json['data'],
      success: json['success'] is bool ? json['success'] as bool : null,
      encrypted: json['encrypted'] is bool ? json['encrypted'] as bool : null,
    );
  }
}

/// fnOS media API envelope (`{code, msg, data}`).
class FnEnvelope {
  const FnEnvelope({this.code = 0, this.msg = '', this.data});

  final int code;
  final String msg;
  final dynamic data;

  bool get isSuccess => code == 0;

  factory FnEnvelope.fromJson(Map<String, dynamic> json) {
    return FnEnvelope(
      code: readInt(json['code']),
      msg: readString(json['msg']),
      data: json['data'],
    );
  }
}
