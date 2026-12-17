import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:webcrypto/webcrypto.dart';

import 'api_service.dart';
import 'error_messages.dart';

/// Holds the member's health data key and encrypts health data on the device
/// (docs/HEALTH_DATA_ENCRYPTION.md, option B).
///
/// A random AES-256 data key encrypts the health record with AES-256-GCM. The
/// server stores the data key only inside a key envelope, wrapped by a key
/// derived from the password with PBKDF2-HMAC-SHA256. The plain data key stays
/// on the device for the session and is erased with it.
class HealthKeyService {
  static final HealthKeyService _instance = HealthKeyService._internal();
  factory HealthKeyService() => _instance;
  HealthKeyService._internal();

  /// PBKDF2 work factor for new envelopes (OWASP Password Storage Cheat Sheet).
  /// Unwrapping uses the value stored in the envelope.
  @visibleForTesting
  static int iterations = 600000;

  static const String _envelopePath = '/users/me/key-envelope';
  static const String _storageKey = 'health_data_key';
  static const Duration _storageTimeout = Duration(seconds: 2);
  static const int _nonceLength = 12;

  final FlutterSecureStorage _storage = const FlutterSecureStorage();
  Uint8List? _key;

  /// Opens the member's key envelope with [password] after sign-in, or creates
  /// one when none exists. An envelope the password cannot open (the password
  /// was reset) is replaced, and the health record it protected is deleted.
  /// Only call it with a password the server has just accepted.
  Future<void> unlock(String password) async {
    // A previous account's key must never encrypt this account's data.
    await erase();
    if (ApiService.mockMode) return;
    final envelope = await _fetchEnvelope();
    if (envelope != null) {
      try {
        await _setKey(await _unwrap(envelope, password));
        return;
      } catch (_) {
        // The password was reset: nobody can open the old record any more.
        await ApiService().delete('/health');
        await _storeNewKey(password, replace: true);
        return;
      }
    }
    // First sign-in. If another device stored the first envelope meanwhile,
    // the server refuses this one, and this device opens that one instead of
    // keeping a key the stored record was not encrypted with.
    if (!await _storeNewKey(password, replace: false)) {
      final stored = await _fetchEnvelope();
      if (stored == null) throw Exception('Could not load the health data key');
      await _setKey(await _unwrap(stored, password));
    }
  }

  /// Creates a data key and stores it wrapped with [password]: with POST, which
  /// never replaces an envelope, or with PUT when [replace] is true. Returns
  /// false when POST found an envelope already stored (409).
  Future<bool> _storeNewKey(String password, {required bool replace}) async {
    final key = _randomBytes(32);
    final body = {'key_envelope': await _wrap(key, password)};
    final api = ApiService();
    final response = replace
        ? await api.put(_envelopePath, body)
        : await api.post(_envelopePath, body);
    if (!replace && response.statusCode == 409) return false;
    if (response.statusCode != (replace ? 200 : 201)) {
      throw Exception('Could not store the health data key');
    }
    await _setKey(key);
    return true;
  }

  /// The key of demo and mock sessions, whose data never reaches a server:
  /// never stored and never sent anywhere. It lasts as long as the app, like
  /// the mock data it protects.
  static final Uint8List _demoKey = _randomBytes(32);

  @visibleForTesting
  void useDemoKey() => _key = _demoKey;

  /// The envelope of the current data key wrapped with [newPassword], for
  /// Change Password. Opens the stored envelope with [currentPassword] if the
  /// key is not on this device. Changes nothing, so a mistyped current
  /// password only throws. Null in mock mode, which keeps no envelope.
  Future<String?> rewrap(String currentPassword, String newPassword) async {
    if (ApiService.mockMode) return null;
    var key = await _loadKey();
    if (key == null) {
      final envelope = await _fetchEnvelope();
      if (envelope == null) throw StateError('No health data key');
      key = await _unwrap(envelope, currentPassword);
    }
    return _wrap(key, newPassword);
  }

  /// The stored envelope, or null when the member has none yet.
  Future<String?> _fetchEnvelope() async {
    final response = await ApiService().get(_envelopePath);
    if (response.statusCode == 404) return null;
    if (response.statusCode != 200) {
      throw Exception('Could not load the health data key');
    }
    return json.decode(response.body)['key_envelope'] as String;
  }

  /// Encrypts [plaintext] as Base64 of the nonce followed by the ciphertext.
  Future<String> encrypt(String plaintext) async {
    final key = await _aesKey(await _requireKey());
    final nonce = _randomBytes(_nonceLength);
    final sealed = await key.encryptBytes(utf8.encode(plaintext), nonce);
    return base64.encode([...nonce, ...sealed]);
  }

  /// Decrypts a value from [encrypt]. Throws when the key does not match.
  Future<String> decrypt(String encoded) async {
    final key = await _aesKey(await _requireKey());
    final bytes = base64.decode(encoded);
    final plain = await key.decryptBytes(
      bytes.sublist(_nonceLength),
      bytes.sublist(0, _nonceLength),
    );
    return utf8.decode(plain);
  }

  /// Forgets the data key on this device. Called whenever the session ends.
  Future<void> erase() async {
    _key = null;
    try {
      await _storage.delete(key: _storageKey).timeout(_storageTimeout);
    } catch (_) {
      // Ignore secure storage platform errors when unavailable
    }
  }

  Future<Uint8List> _requireKey() async {
    final key = await _loadKey();
    if (key == null) {
      throw const UserFacingException(
        'Sign out and sign in again to unlock your health data.',
      );
    }
    return key;
  }

  Future<Uint8List?> _loadKey() async {
    if (_key != null) return _key;
    if (ApiService.mockMode) return _key = _demoKey;
    try {
      final stored = await _storage
          .read(key: _storageKey)
          .timeout(_storageTimeout);
      if (stored != null) _key = base64.decode(stored);
    } catch (_) {
      // Ignore secure storage platform errors when unavailable
    }
    return _key;
  }

  Future<void> _setKey(Uint8List key) async {
    _key = key;
    try {
      await _storage
          .write(key: _storageKey, value: base64.encode(key))
          .timeout(_storageTimeout);
    } catch (_) {
      // The key stays in memory for this session.
    }
  }

  Future<String> _wrap(Uint8List key, String password) async {
    final salt = _randomBytes(16);
    final wrappingKey = await _aesKey(
      await _derive(password, salt, iterations),
    );
    final nonce = _randomBytes(_nonceLength);
    return json.encode({
      'v': 1,
      'kdf': 'pbkdf2-sha256',
      'iterations': iterations,
      'salt': base64.encode(salt),
      'nonce': base64.encode(nonce),
      'wrapped_key': base64.encode(await wrappingKey.encryptBytes(key, nonce)),
    });
  }

  Future<Uint8List> _unwrap(String envelope, String password) async {
    final fields = json.decode(envelope) as Map<String, dynamic>;
    final wrappingKey = await _aesKey(
      await _derive(
        password,
        base64.decode(fields['salt'] as String),
        fields['iterations'] as int,
      ),
    );
    return wrappingKey.decryptBytes(
      base64.decode(fields['wrapped_key'] as String),
      base64.decode(fields['nonce'] as String),
    );
  }

  static Future<Uint8List> _derive(
    String password,
    List<int> salt,
    int rounds,
  ) async {
    final secret = await Pbkdf2SecretKey.importRawKey(utf8.encode(password));
    return secret.deriveBits(256, Hash.sha256, salt, rounds);
  }

  static Future<AesGcmSecretKey> _aesKey(List<int> raw) =>
      AesGcmSecretKey.importRawKey(raw);

  static Uint8List _randomBytes(int length) {
    final bytes = Uint8List(length);
    fillRandomBytes(bytes);
    return bytes;
  }
}
