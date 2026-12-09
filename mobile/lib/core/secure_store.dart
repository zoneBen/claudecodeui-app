import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists non-secret app settings and keeps credentials in the platform
/// keystore (Keychain on iOS, EncryptedSharedPreferences on Android).
class SecureStore {
  SecureStore._(this._preferences, this._secureStorage);

  static const _tokenKey = 'cloudcli.auth_token';
  static const _apiKeyKey = 'cloudcli.api_key';
  static const _serverUrlKey = 'cloudcli.server_url';

  final SharedPreferences _preferences;
  final FlutterSecureStorage _secureStorage;

  static Future<SecureStore> create() async {
    return SecureStore._(
      await SharedPreferences.getInstance(),
      const FlutterSecureStorage(),
    );
  }

  String? get serverUrl => _preferences.getString(_serverUrlKey);

  Future<void> saveServerUrl(String serverUrl) {
    return _preferences.setString(_serverUrlKey, serverUrl);
  }

  Future<String?> readToken() async {
    try {
      return await _secureStorage.read(key: _tokenKey);
    } on Exception {
      return null;
    }
  }

  Future<void> saveToken(String? token) async {
    try {
      if (token == null || token.isEmpty) {
        await _secureStorage.delete(key: _tokenKey);
        return;
      }
      await _secureStorage.write(key: _tokenKey, value: token);
    } on Exception {
      // A keystore failure must not crash sign-in; the in-memory token still
      // works until the app restarts.
    }
  }

  Future<String?> readApiKey() async {
    try {
      return await _secureStorage.read(key: _apiKeyKey);
    } on Exception {
      return null;
    }
  }

  Future<void> saveApiKey(String? apiKey) async {
    try {
      if (apiKey == null || apiKey.isEmpty) {
        await _secureStorage.delete(key: _apiKeyKey);
        return;
      }
      await _secureStorage.write(key: _apiKeyKey, value: apiKey);
    } on Exception {
      // Same as above: optional API-key auth degrades to no key.
    }
  }
}
