import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Thrown when the OS secure store (Linux keyring, macOS/iOS Keychain,
/// Android Keystore, Windows Credential Manager) can't be read or written.
///
/// The app never falls back to plain-text storage when this happens.
class SecureStorageException implements Exception {
  final String message;
  final Object? cause;

  const SecureStorageException(this.message, [this.cause]);

  @override
  String toString() => message;
}

/// Minimal key/value interface over the OS secure store, so tests can mock it.
abstract class SecureKeyValueBackend {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);

  /// Every key/value this app has stored in the OS secure store.
  Future<Map<String, String>> readAll();
}

/// Minimal interface over the old plain-text shared_preferences store.
abstract class LegacyKeyValueBackend {
  Future<List<String>?> getStringList(String key);
  Future<String?> getString(String key);
  Future<void> remove(String key);

  /// Whether the old store still holds [key] (any type).
  Future<bool> containsKey(String key);
}

class _FlutterSecureBackend implements SecureKeyValueBackend {
  const _FlutterSecureBackend();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    // Android: default RSA-OAEP + AES-GCM with a key held in the Keystore.
    aOptions: AndroidOptions(),
    // iOS: readable once the device has been unlocked after a reboot.
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    // macOS: use the login (file-based) keychain. The default
    // data-protection keychain needs the keychain-access-groups entitlement,
    // which requires a provisioning profile; this project is ad-hoc signed.
    mOptions: MacOsOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
      usesDataProtectionKeychain: false,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<Map<String, String>> readAll() => _storage.readAll();
}

class _SharedPreferencesBackend implements LegacyKeyValueBackend {
  const _SharedPreferencesBackend();

  @override
  Future<List<String>?> getStringList(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(key);
    if (value is List) return value.map((e) => e.toString()).toList();
    return null;
  }

  @override
  Future<String?> getString(String key) async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.get(key);
    return value is String ? value : null;
  }

  @override
  Future<void> remove(String key) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(key);
  }
}

/// Private app data stored in the OS secure store, with a one-time migration
/// from the old plain-text shared_preferences keys.
class SecureLocalStore {
  /// Every secure-storage key this app writes. Used by [hasAnyData] to also
  /// notice data that is still waiting in the old plain-text store.
  static const List<String> knownKeys = [
    'saved_tasks',
    'voice_profiles',
    'selected_voice_id',
    'monitor_phone',
  ];

  SecureLocalStore({
    SecureKeyValueBackend secure = const _FlutterSecureBackend(),
    LegacyKeyValueBackend legacy = const _SharedPreferencesBackend(),
  })  : _secure = secure,
        _legacy = legacy;

  static final SecureLocalStore instance = SecureLocalStore();

  final SecureKeyValueBackend _secure;
  final LegacyKeyValueBackend _legacy;

  static String friendlyError(String action, Object error) {
    final detail = error.toString();
    final locked = detail.contains('KeyringLocked') ||
        detail.toLowerCase().contains('locked');
    final hint = locked
        ? 'Your system keyring appears to be locked. Unlock it (e.g. with '
            'Passwords and Keys / Seahorse) and try again.'
        : 'The secure system storage is unavailable. On Linux, make sure a '
            'keyring service (gnome-keyring) is running and unlocked.';
    return "Couldn't $action your private data in secure storage. $hint "
        'Nothing was saved as plain text.';
  }

  Future<String?> _secureRead(String key, String action) async {
    try {
      return await _secure.read(key);
    } catch (e) {
      debugPrint('Secure storage read failed for "$key": $e');
      throw SecureStorageException(friendlyError(action, e), e);
    }
  }

  /// Reads a JSON list. If secure storage has no value yet but the old
  /// plain-text key exists, copies it into secure storage, verifies the copy,
  /// and only then deletes the plain-text key.
  Future<List<String>> readStringList(String key) async {
    final secureValue = await _secureRead(key, 'load');
    if (secureValue != null) {
      await _removeLegacyIfPresent(key, isList: true);
      try {
        return (jsonDecode(secureValue) as List<dynamic>)
            .map((e) => e.toString())
            .toList();
      } catch (e) {
        debugPrint('Secure storage value for "$key" is corrupted: $e');
        return [];
      }
    }

    List<String>? legacyValue;
    try {
      legacyValue = await _legacy.getStringList(key);
    } catch (e) {
      debugPrint('Could not read legacy preferences for "$key": $e');
    }
    if (legacyValue == null) return [];

    // Migrate. If secure storage fails, keep the old key so nothing is lost
    // and surface the error.
    await writeStringList(key, legacyValue);
    await _legacy.remove(key);
    debugPrint('Migrated "$key" from plain-text storage to secure storage.');
    return legacyValue;
  }

  Future<void> writeStringList(String key, List<String> values) async {
    final encoded = jsonEncode(values);
    try {
      await _secure.write(key, encoded);
      // Read back so a silently-failing backend can't lose data.
      final readBack = await _secure.read(key);
      if (readBack != encoded) {
        throw StateError('secure storage did not keep the written value');
      }
    } catch (e) {
      debugPrint('Secure storage write failed for "$key": $e');
      throw SecureStorageException(friendlyError('save', e), e);
    }
  }

  /// Same as [readStringList] for a single string value.
  Future<String?> readString(String key) async {
    final secureValue = await _secureRead(key, 'load');
    if (secureValue != null) {
      await _removeLegacyIfPresent(key, isList: false);
      return secureValue;
    }

    String? legacyValue;
    try {
      legacyValue = await _legacy.getString(key);
    } catch (e) {
      debugPrint('Could not read legacy preferences for "$key": $e');
    }
    if (legacyValue == null) return null;

    await writeString(key, legacyValue);
    await _legacy.remove(key);
    debugPrint('Migrated "$key" from plain-text storage to secure storage.');
    return legacyValue;
  }

  Future<void> writeString(String key, String value) async {
    try {
      await _secure.write(key, value);
      final readBack = await _secure.read(key);
      if (readBack != value) {
        throw StateError('secure storage did not keep the written value');
      }
    } catch (e) {
      debugPrint('Secure storage write failed for "$key": $e');
      throw SecureStorageException(friendlyError('save', e), e);
    }
  }

  /// Whether this app has any saved private data.
  ///
  /// Checks every entry in this app's OS secure store (on each platform the
  /// store is scoped to this app: Linux keyring account
  /// "<application id>.secureStorage", iOS/macOS Keychain service, etc.), so
  /// keys added later are picked up automatically. Also checks the old
  /// plain-text [knownKeys], which are migrated into secure storage on load,
  /// so data saved before the secure-storage switch still counts.
  ///
  /// Throws [SecureStorageException] if secure storage can't be read.
  Future<bool> hasAnyData() async {
    Map<String, String> all;
    try {
      all = await _secure.readAll();
    } catch (e) {
      debugPrint('Secure storage readAll failed: $e');
      throw SecureStorageException(friendlyError('load', e), e);
    }
    if (all.values.any(_hasContent)) return true;

    for (final key in knownKeys) {
      try {
        if (await _legacy.containsKey(key)) {
          final list = await _legacy.getStringList(key);
          if (list != null) {
            if (list.isNotEmpty) return true;
            continue;
          }
          final str = await _legacy.getString(key);
          if (str != null && _hasContent(str)) return true;
        }
      } catch (e) {
        debugPrint('Could not read legacy preferences for "$key": $e');
      }
    }
    return false;
  }

  /// Empty strings and empty JSON lists ("[]") don't count as saved data.
  static bool _hasContent(String value) {
    final v = value.trim();
    if (v.isEmpty) return false;
    if (v.startsWith('[')) {
      try {
        final decoded = jsonDecode(v);
        if (decoded is List && decoded.isEmpty) return false;
      } catch (_) {}
    }
    return true;
  }

  Future<void> delete(String key) async {
    try {
      await _secure.delete(key);
    } catch (e) {
      debugPrint('Secure storage delete failed for "$key": $e');
      throw SecureStorageException(friendlyError('update', e), e);
    }
    try {
      await _legacy.remove(key);
    } catch (_) {}
  }

  /// Secure storage already holds this key: remove any leftover plain-text
  /// copy (e.g. if the app was closed between copying and deleting).
  Future<void> _removeLegacyIfPresent(String key,
      {required bool isList}) async {
    try {
      final legacy = isList
          ? await _legacy.getStringList(key)
          : await _legacy.getString(key);
      if (legacy != null) {
        await _legacy.remove(key);
        debugPrint('Removed leftover plain-text copy of "$key".');
      }
    } catch (e) {
      debugPrint('Could not clean up legacy preferences for "$key": $e');
    }
  }
}
