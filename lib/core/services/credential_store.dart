import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// 登录会话的持久化接口。
abstract class CredentialStore {
  Future<String?> read();
  Future<void> write(String value);
  Future<void> clear();
}

/// 使用系统凭据存储保存 PHPSESSID：Windows 上由系统加密，Android 上使用
/// KeyStore 加密，不会以明文写进偏好设置。
class SecureCredentialStore implements CredentialStore {
  SecureCredentialStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'tr_pixiv_phpsessid_v1';
  final FlutterSecureStorage _storage;

  @override
  Future<String?> read() => _storage.read(key: _key);

  @override
  Future<void> write(String value) => _storage.write(key: _key, value: value);

  @override
  Future<void> clear() => _storage.delete(key: _key);
}

class MemoryCredentialStore implements CredentialStore {
  MemoryCredentialStore([this.value]);

  String? value;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String value) async {
    this.value = value;
  }

  @override
  Future<void> clear() async {
    value = null;
  }
}

final _sessionPattern = RegExp(
  r'PHPSESSID\s*=\s*([^;\s]+)',
  caseSensitive: false,
);
final _validSession = RegExp(r'^[A-Za-z0-9_\-%.]+$');

/// 接受纯 PHPSESSID，也接受从浏览器复制的一小段 Cookie 文本。
String? normalizeSessionId(String raw) {
  var value = raw.trim();
  if (value.isEmpty) return null;
  final match = _sessionPattern.firstMatch(value);
  if (match != null) value = match.group(1) ?? '';
  value = value.replaceAll(RegExp(r'''^["']|["']$'''), '').trim();
  if (value.length < 8 ||
      value.length > 512 ||
      !_validSession.hasMatch(value)) {
    return null;
  }
  return value;
}
