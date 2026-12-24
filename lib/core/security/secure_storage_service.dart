import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Abstraction over hardware-backed secure storage (Android Keystore / iOS Keychain)
/// so tests can inject an in-memory vault without platform channels.
abstract interface class ApiKeyVault {
  Future<void> writeKey(String keyRef, String apiKey);
  Future<String?> readKey(String keyRef);
  Future<void> deleteKey(String keyRef);
  Future<bool> hasKey(String keyRef);
}

class SecureStorageVault implements ApiKeyVault {
  SecureStorageVault({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              iOptions: IOSOptions(
                accessibility: KeychainAccessibility.first_unlock_this_device,
              ),
              aOptions: AndroidOptions(),
            );

  static const _prefix = 'plugai_apikey_';
  final FlutterSecureStorage _storage;

  @override
  Future<void> writeKey(String keyRef, String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      await deleteKey(keyRef);
      return;
    }
    await _storage.write(key: '$_prefix$keyRef', value: trimmed);
  }

  @override
  Future<String?> readKey(String keyRef) async {
    return _storage.read(key: '$_prefix$keyRef');
  }

  @override
  Future<void> deleteKey(String keyRef) async {
    await _storage.delete(key: '$_prefix$keyRef');
  }

  @override
  Future<bool> hasKey(String keyRef) async {
    final value = await readKey(keyRef);
    return value != null && value.isNotEmpty;
  }
}

class InMemoryApiKeyVault implements ApiKeyVault {
  final Map<String, String> _keys = {};

  @override
  Future<void> writeKey(String keyRef, String apiKey) async {
    final trimmed = apiKey.trim();
    if (trimmed.isEmpty) {
      _keys.remove(keyRef);
    } else {
      _keys[keyRef] = trimmed;
    }
  }

  @override
  Future<String?> readKey(String keyRef) async => _keys[keyRef];

  @override
  Future<void> deleteKey(String keyRef) async => _keys.remove(keyRef);

  @override
  Future<bool> hasKey(String keyRef) async {
    final v = _keys[keyRef];
    return v != null && v.isNotEmpty;
  }
}

final apiKeyVaultProvider = Provider<ApiKeyVault>((ref) {
  return SecureStorageVault();
});
