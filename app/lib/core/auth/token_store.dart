import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class TokenStore {
  Future<String?> readRefreshToken();
  Future<void> writeRefreshToken(String? token);
  Future<String?> readUserJson();
  Future<void> writeUserJson(String? json);
}

class SecureTokenStore implements TokenStore {
  SecureTokenStore([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  static const _refreshKey = 'busard.refresh_token';
  static const _userKey = 'busard.user';

  final FlutterSecureStorage _storage;

  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } catch (_) {
      return null;
    }
  }

  Future<void> _write(String key, String? value) async {
    try {
      if (value == null) {
        await _storage.delete(key: key);
      } else {
        await _storage.write(key: key, value: value);
      }
    } catch (_) {}
  }

  @override
  Future<String?> readRefreshToken() => _read(_refreshKey);

  @override
  Future<void> writeRefreshToken(String? token) => _write(_refreshKey, token);

  @override
  Future<String?> readUserJson() => _read(_userKey);

  @override
  Future<void> writeUserJson(String? json) => _write(_userKey, json);
}

class MemoryTokenStore implements TokenStore {
  String? _refresh;
  String? _user;

  @override
  Future<String?> readRefreshToken() async => _refresh;

  @override
  Future<void> writeRefreshToken(String? token) async => _refresh = token;

  @override
  Future<String?> readUserJson() async => _user;

  @override
  Future<void> writeUserJson(String? json) async => _user = json;
}
