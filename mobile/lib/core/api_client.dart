import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// A failure reported by the CloudCLI server or the network layer.
class ApiException implements Exception {
  const ApiException({
    required this.code,
    required this.message,
    this.statusCode = 0,
  });

  final String code;
  final String message;

  /// HTTP status, or `0` when the request never reached the server.
  final int statusCode;

  bool get isAuthError => statusCode == 401;

  @override
  String toString() => message;
}

/// Normalizes a user-entered server address.
///
/// Accepts `host:port`, adds a scheme when missing, and drops trailing
/// slashes so every endpoint is built from one canonical value.
String normalizeBaseUrl(String raw) {
  var value = raw.trim();
  if (value.isEmpty) {
    throw const ApiException(code: 'INVALID_SERVER_URL', message: '请输入服务器地址');
  }
  if (!value.startsWith('http://') && !value.startsWith('https://')) {
    if (value.contains('://')) {
      throw const ApiException(
        code: 'INVALID_SERVER_URL',
        message: '服务器地址必须以 http:// 或 https:// 开头',
      );
    }
    value = 'http://$value';
  }

  final uri = Uri.tryParse(value);
  if (uri == null || uri.host.isEmpty) {
    throw const ApiException(code: 'INVALID_SERVER_URL', message: '服务器地址格式不正确');
  }

  return value.replaceFirst(RegExp(r'/+$'), '');
}

/// The chat WebSocket URL for a CloudCLI server.
///
/// OSS deployments authenticate the upgrade with `?token=`; the same token
/// used for REST works here.
Uri chatSocketUri(String baseUrl, String token) {
  final base = Uri.parse(baseUrl);
  final prefix = _pathPrefix(base);
  return base.replace(
    scheme: base.scheme == 'https' ? 'wss' : 'ws',
    path: '$prefix/ws',
    queryParameters: token.isEmpty ? null : {'token': token},
  );
}

String _pathPrefix(Uri base) {
  final path = base.path;
  if (path.isEmpty || path == '/') {
    return '';
  }
  return path.endsWith('/') ? path.substring(0, path.length - 1) : path;
}

/// Thin JSON client for the CloudCLI HTTP API.
///
/// The caller owns authentication state; this class only applies it, parses
/// the API's success/error envelopes, and keeps a refreshed JWT when the
/// server rotates one on a request.
class ApiClient {
  ApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  String _baseUrl = '';
  String? _token;
  String? _apiKey;

  /// Called when the server sends `X-Refreshed-Token`.
  void Function(String token)? onTokenRefreshed;

  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get isConfigured => _baseUrl.isNotEmpty;

  void configure({required String baseUrl, String? token, String? apiKey}) {
    _baseUrl = normalizeBaseUrl(baseUrl);
    _token = token;
    _apiKey = apiKey;
  }

  void setToken(String? token) {
    _token = token;
  }

  void setApiKey(String? apiKey) {
    _apiKey = apiKey;
  }

  void clearSession() {
    _token = null;
  }

  Future<dynamic> getJson(String path, {Map<String, String>? query}) {
    return _send('GET', path, query: query);
  }

  Future<dynamic> postJson(
    String path, {
    Object? body,
    Map<String, String>? query,
  }) {
    return _send('POST', path, body: body, query: query);
  }

  Future<dynamic> deleteJson(String path, {Map<String, String>? query}) {
    return _send('DELETE', path, query: query);
  }

  Uri buildUri(String path, [Map<String, String>? query]) {
    final base = Uri.parse(_baseUrl);
    final normalizedPath = path.startsWith('/') ? path : '/$path';
    return base.replace(
      path: '${_pathPrefix(base)}$normalizedPath',
      queryParameters: (query == null || query.isEmpty) ? null : query,
    );
  }

  Map<String, String> get _headers {
    final headers = <String, String>{
      'Accept': 'application/json',
      'Content-Type': 'application/json',
    };
    final token = _token;
    if (token != null && token.isNotEmpty) {
      headers['Authorization'] = 'Bearer $token';
    }
    final apiKey = _apiKey;
    if (apiKey != null && apiKey.isNotEmpty) {
      headers['X-API-Key'] = apiKey;
    }
    return headers;
  }

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
  }) async {
    if (!isConfigured) {
      throw const ApiException(
        code: 'SERVER_NOT_CONFIGURED',
        message: '尚未配置服务器地址',
      );
    }

    try {
      final uri = buildUri(path, query);
      final headers = _headers;
      final encodedBody = body == null ? null : jsonEncode(body);

      final http.Response response;
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 30));
        case 'POST':
          response = await _client
              .post(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 30));
        case 'DELETE':
          response = await _client
              .delete(uri, headers: headers)
              .timeout(const Duration(seconds: 30));
        default:
          throw ArgumentError.value(method, 'method', 'Unsupported method');
      }

      final refreshed = response.headers['x-refreshed-token'];
      if (refreshed != null && refreshed.isNotEmpty) {
        _token = refreshed;
        onTokenRefreshed?.call(refreshed);
      }

      final decoded = _decode(response.body);

      if (response.statusCode >= 200 && response.statusCode < 300) {
        return decoded;
      }
      throw _toException(decoded, response.statusCode);
    } on ApiException {
      rethrow;
    } on TimeoutException {
      throw const ApiException(code: 'TIMEOUT', message: '连接超时，请检查服务器地址与网络');
    } on Exception catch (error) {
      throw ApiException(code: 'NETWORK_ERROR', message: '无法连接服务器：$error');
    }
  }

  dynamic _decode(String body) {
    if (body.isEmpty) {
      return null;
    }
    try {
      return jsonDecode(body);
    } on FormatException {
      return body;
    }
  }

  ApiException _toException(dynamic decoded, int statusCode) {
    var code = 'HTTP_$statusCode';
    var message = '请求失败（HTTP $statusCode）';

    if (decoded is Map) {
      final rawError = decoded['error'];
      if (rawError is Map) {
        code = rawError['code']?.toString() ?? code;
        message = rawError['message']?.toString() ?? message;
      } else if (rawError is String && rawError.isNotEmpty) {
        message = rawError;
        code = decoded['code']?.toString() ?? code;
      } else if (decoded['message'] is String) {
        message = decoded['message'] as String;
      }
    }

    if (statusCode == 401 && message.startsWith('请求失败')) {
      message = '登录状态已失效，请重新登录';
    }

    return ApiException(code: code, message: message, statusCode: statusCode);
  }
}
