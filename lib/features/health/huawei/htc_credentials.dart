/// 华为运动健康训练营（HTC）网页请求头凭证。
/// 仅包含短期会话请求头与页面 URL，绝不保存账号密码。
class HtcCredentials {
  final Map<String, String> headers;
  final String? pageUrl;
  final DateTime capturedAt;

  const HtcCredentials({
    required this.headers,
    this.pageUrl,
    required this.capturedAt,
  });

  /// 读取大小写无关的请求头值。
  String? header(String name) {
    final target = name.toLowerCase();
    for (final entry in headers.entries) {
      if (entry.key.toLowerCase() == target) {
        final v = entry.value.trim();
        return v.isEmpty ? null : v;
      }
    }
    return null;
  }

  /// 只要包含非空的 `authorization` 和 `x-client-id` 即视为有效凭证。
  bool get isValid =>
      header('authorization') != null && header('x-client-id') != null;

  factory HtcCredentials.fromJson(Map<String, dynamic> json) {
    final rawHeaders = json['headers'];
    final headers = <String, String>{};
    if (rawHeaders is Map) {
      for (final entry in rawHeaders.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) {
          headers[k] = v;
        }
      }
    }
    final rawUrl = json['page_url']?.toString().trim();
    final capturedMs = json['captured_at_ms'];
    DateTime capturedAt;
    if (capturedMs is num) {
      capturedAt = DateTime.fromMillisecondsSinceEpoch(capturedMs.toInt());
    } else if (json['captured_at'] is String) {
      capturedAt =
          DateTime.tryParse(json['captured_at'] as String) ?? DateTime.now();
    } else {
      capturedAt = DateTime.now();
    }
    return HtcCredentials(
      headers: headers,
      pageUrl: (rawUrl != null && rawUrl.isNotEmpty) ? rawUrl : null,
      capturedAt: capturedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'headers': headers,
    if (pageUrl != null && pageUrl!.isNotEmpty) 'page_url': pageUrl,
    'captured_at_ms': capturedAt.millisecondsSinceEpoch,
    'captured_at': capturedAt.toUtc().toIso8601String(),
  };
}
