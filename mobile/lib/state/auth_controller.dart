import 'dart:async';

import 'package:cloudcli_mobile/core/api_client.dart';
import 'package:cloudcli_mobile/core/secure_store.dart';
import 'package:flutter/foundation.dart';

enum AuthPhase { booting, loggedOut, loggedIn }

class AuthUser {
  const AuthUser({required this.id, required this.username});

  factory AuthUser.fromJson(Map<String, dynamic> json) {
    return AuthUser(
      id: json['id']?.toString() ?? '',
      username: json['username']?.toString() ?? '用户',
    );
  }

  final String id;
  final String username;
}

/// Owns connection settings and the authenticated session.
class AuthController extends ChangeNotifier {
  AuthController(this._api, this._store) {
    _api.onTokenRefreshed = (token) {
      _token = token;
      unawaited(_store.saveToken(token));
      _notify();
    };
  }

  final ApiClient _api;
  final SecureStore _store;

  AuthPhase _phase = AuthPhase.booting;
  AuthUser? _user;
  String? _token;
  String _serverUrl = '';
  String _apiKey = '';
  String? _error;
  bool _busy = false;
  bool _needsSetup = false;
  bool _serverChecked = false;

  AuthPhase get phase => _phase;
  AuthUser? get user => _user;
  String? get token => _token;
  String get serverUrl => _serverUrl;
  String get apiKey => _apiKey;
  String? get error => _error;
  bool get busy => _busy;
  bool get needsSetup => _needsSetup;
  bool get serverChecked => _serverChecked;
  bool get isLoggedIn => _phase == AuthPhase.loggedIn;

  Future<void> bootstrap() async {
    _serverUrl = _store.serverUrl ?? '';
    _apiKey = await _store.readApiKey() ?? '';
    _token = await _store.readToken();

    if (_serverUrl.isEmpty) {
      _phase = AuthPhase.loggedOut;
      _notify();
      return;
    }

    try {
      _api.configure(
        baseUrl: _serverUrl,
        token: _token,
        apiKey: _apiKey.isEmpty ? null : _apiKey,
      );
    } on ApiException catch (error) {
      _error = error.message;
      _phase = AuthPhase.loggedOut;
      _notify();
      return;
    }

    if (_token == null || _token!.isEmpty) {
      _phase = AuthPhase.loggedOut;
      _notify();
      return;
    }

    try {
      final response = await _api.getJson('/api/auth/user');
      final user = response is Map ? response['user'] : null;
      if (user is Map) {
        _user = AuthUser.fromJson(Map<String, dynamic>.from(user));
      } else {
        _user = const AuthUser(id: '', username: '用户');
      }
      _phase = AuthPhase.loggedIn;
    } on ApiException catch (error) {
      if (error.isAuthError) {
        await _store.saveToken(null);
        _api.clearSession();
        _token = null;
        _error = null;
      } else {
        _error = error.message;
      }
      _phase = AuthPhase.loggedOut;
    }

    _notify();
  }

  /// Checks a server address without signing in.
  Future<bool> checkServer({
    required String serverUrl,
    String apiKey = '',
  }) async {
    if (_busy) {
      return false;
    }
    _busy = true;
    _error = null;
    _serverChecked = false;
    _notify();

    try {
      final normalized = normalizeBaseUrl(serverUrl);
      final key = apiKey.trim();
      _api.configure(baseUrl: normalized, apiKey: key.isEmpty ? null : key);
      final status = await _api.getJson('/api/auth/status');
      _needsSetup = status is Map && status['needsSetup'] == true;
      _serverChecked = true;
      _serverUrl = normalized;
      _apiKey = key;
      return true;
    } on ApiException catch (error) {
      _error = error.message;
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  /// Signs in, or creates the single admin account on a fresh server.
  Future<bool> submit({
    required String serverUrl,
    required String username,
    required String password,
    String apiKey = '',
  }) async {
    if (_busy) {
      return false;
    }

    final normalizedUsername = username.trim();
    if (normalizedUsername.isEmpty || password.isEmpty) {
      _error = '请输入用户名和密码';
      _notify();
      return false;
    }

    _busy = true;
    _error = null;
    _notify();

    try {
      final normalizedUrl = normalizeBaseUrl(serverUrl);
      final key = apiKey.trim();
      _api.configure(baseUrl: normalizedUrl, apiKey: key.isEmpty ? null : key);

      final status = await _api.getJson('/api/auth/status');
      var needsSetup = status is Map && status['needsSetup'] == true;

      Map<String, dynamic> result;
      try {
        result = await _authenticate(
          needsSetup ? '/api/auth/register' : '/api/auth/login',
          normalizedUsername,
          password,
        );
      } on ApiException catch (error) {
        // Another tab may have completed setup between status and register.
        if (needsSetup && error.code == 'AUTH_USER_ALREADY_CONFIGURED') {
          needsSetup = false;
          result = await _authenticate(
            '/api/auth/login',
            normalizedUsername,
            password,
          );
        } else {
          rethrow;
        }
      }

      final token = result['token']?.toString() ?? '';
      if (token.isEmpty) {
        throw const ApiException(code: 'AUTH_NO_TOKEN', message: '服务器未返回登录令牌');
      }

      final rawUser = result['user'];
      _user = rawUser is Map
          ? AuthUser.fromJson(Map<String, dynamic>.from(rawUser))
          : AuthUser(id: '', username: normalizedUsername);
      _token = token;
      _serverUrl = normalizedUrl;
      _apiKey = key;
      _needsSetup = false;
      _serverChecked = true;

      _api.configure(
        baseUrl: normalizedUrl,
        token: token,
        apiKey: key.isEmpty ? null : key,
      );
      _phase = AuthPhase.loggedIn;

      await Future.wait<void>([
        _store.saveServerUrl(normalizedUrl),
        _store.saveToken(token),
        _store.saveApiKey(key),
      ]);

      return true;
    } on ApiException catch (error) {
      _error = error.message;
      _phase = AuthPhase.loggedOut;
      return false;
    } on Exception catch (error) {
      _error = '登录失败：$error';
      _phase = AuthPhase.loggedOut;
      return false;
    } finally {
      _busy = false;
      _notify();
    }
  }

  Future<Map<String, dynamic>> _authenticate(
    String path,
    String username,
    String password,
  ) async {
    final response = await _api.postJson(
      path,
      body: {'username': username, 'password': password},
    );
    if (response is! Map) {
      throw const ApiException(
        code: 'INVALID_AUTH_RESPONSE',
        message: '服务器返回了无法识别的登录响应',
      );
    }
    return Map<String, dynamic>.from(response);
  }

  Future<void> logout() async {
    await _store.saveToken(null);
    _api.clearSession();
    _token = null;
    _user = null;
    _error = null;
    _needsSetup = false;
    _serverChecked = false;
    _phase = AuthPhase.loggedOut;
    _notify();
  }

  void clearError() {
    if (_error == null) {
      return;
    }
    _error = null;
    _notify();
  }

  void _notify() {
    notifyListeners();
  }
}
