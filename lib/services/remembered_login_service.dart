import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class RememberedLogin {
  final String username;
  final String password;

  const RememberedLogin({required this.username, required this.password});
}

class RememberedLoginService {
  static const _storage = FlutterSecureStorage();
  static const _usernameKey = 'remembered_username';
  static const _passwordKey = 'remembered_password';

  static Future<RememberedLogin?> load() async {
    final username = await _storage.read(key: _usernameKey);
    final password = await _storage.read(key: _passwordKey);
    if (username == null || username.isEmpty || password == null) {
      await clear();
      return null;
    }
    return RememberedLogin(username: username, password: password);
  }

  static Future<void> save(String username, String password) async {
    await _storage.write(key: _usernameKey, value: username);
    await _storage.write(key: _passwordKey, value: password);
  }

  static Future<void> clear() async {
    await _storage.delete(key: _usernameKey);
    await _storage.delete(key: _passwordKey);
  }
}
