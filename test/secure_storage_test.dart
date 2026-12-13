import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:not_waiting/models/saved_task.dart';
import 'package:not_waiting/services/secure_local_store.dart';
import 'package:not_waiting/services/storage_service.dart';

class FakeSecure implements SecureKeyValueBackend {
  final Map<String, String> data = {};
  bool failReads = false;
  bool failWrites = false;
  bool silentlyDropWrites = false;

  @override
  Future<String?> read(String key) async {
    if (failReads) throw Exception('KeyringLocked');
    return data[key];
  }

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw Exception('KeyringLocked');
    if (silentlyDropWrites) return;
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async {
    if (failWrites) throw Exception('KeyringLocked');
    data.remove(key);
  }

  @override
  Future<Map<String, String>> readAll() async {
    if (failReads) throw Exception('KeyringLocked');
    return Map.of(data);
  }
}

class FakeLegacy implements LegacyKeyValueBackend {
  final Map<String, Object> data = {};

  @override
  Future<List<String>?> getStringList(String key) async {
    final v = data[key];
    return v is List<String> ? List.of(v) : null;
  }

  @override
  Future<String?> getString(String key) async {
    final v = data[key];
    return v is String ? v : null;
  }

  @override
  Future<void> remove(String key) async {
    data.remove(key);
  }

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);
}

SavedTask task(String id) => SavedTask(
      id: id,
      name: 'Task $id',
      phoneNumber: '+15555550100',
      taskInstructions: 'Confirm booking',
      infoFields: [],
      createdAt: DateTime(2026, 1, 1),
    );

void main() {
  late FakeSecure secure;
  late FakeLegacy legacy;
  late SecureLocalStore store;

  setUp(() {
    secure = FakeSecure();
    legacy = FakeLegacy();
    store = SecureLocalStore(secure: secure, legacy: legacy);
  });

  test('migrates legacy list to secure storage and deletes plaintext',
      () async {
    final items = [task('a').toJsonString(), task('b').toJsonString()];
    legacy.data['saved_tasks'] = items;

    final result = await store.readStringList('saved_tasks');

    expect(result, items);
    expect(jsonDecode(secure.data['saved_tasks']!), items);
    expect(legacy.data.containsKey('saved_tasks'), isFalse);
  });

  test('migrates legacy string (monitor phone) and deletes plaintext',
      () async {
    legacy.data['monitor_phone'] = '+16475550123';

    expect(await store.readString('monitor_phone'), '+16475550123');
    expect(secure.data['monitor_phone'], '+16475550123');
    expect(legacy.data.containsKey('monitor_phone'), isFalse);
  });

  test('returns empty when nothing is stored anywhere', () async {
    expect(await store.readStringList('saved_tasks'), isEmpty);
    expect(await store.readString('monitor_phone'), isNull);
  });

  test('keeps legacy plaintext if secure write fails', () async {
    legacy.data['saved_tasks'] = [task('a').toJsonString()];
    secure.failWrites = true;

    await expectLater(
      store.readStringList('saved_tasks'),
      throwsA(isA<SecureStorageException>()),
    );
    expect(legacy.data.containsKey('saved_tasks'), isTrue);
  });

  test('keeps legacy plaintext if secure write is silently dropped', () async {
    legacy.data['saved_tasks'] = [task('a').toJsonString()];
    secure.silentlyDropWrites = true;

    await expectLater(
      store.readStringList('saved_tasks'),
      throwsA(isA<SecureStorageException>()),
    );
    expect(legacy.data.containsKey('saved_tasks'), isTrue);
  });

  test('secure value wins and leftover plaintext copy is removed', () async {
    secure.data['saved_tasks'] = jsonEncode(['secure']);
    legacy.data['saved_tasks'] = ['plain'];

    expect(await store.readStringList('saved_tasks'), ['secure']);
    expect(legacy.data.containsKey('saved_tasks'), isFalse);
  });

  test('read failure surfaces a clear error mentioning locked keyring',
      () async {
    secure.failReads = true;
    try {
      await store.readStringList('saved_tasks');
      fail('expected SecureStorageException');
    } on SecureStorageException catch (e) {
      expect(e.message, contains('locked'));
      expect(e.message, contains('Nothing was saved as plain text'));
    }
  });

  test('StorageService loads migrated tasks and persists securely', () async {
    legacy.data['saved_tasks'] = [task('a').toJsonString()];
    final service = StorageService(store: store);

    await service.load();
    expect(service.loaded, isTrue);
    expect(service.error, isNull);
    expect(service.tasks.map((t) => t.id), ['a']);
    expect(legacy.data.containsKey('saved_tasks'), isFalse);

    await service.save(task('b'));
    final stored = (jsonDecode(secure.data['saved_tasks']!) as List)
        .map((s) => SavedTask.fromJsonString(s as String).id)
        .toSet();
    expect(stored, {'a', 'b'});
  });

  test('StorageService reports error and refuses to overwrite on load failure',
      () async {
    secure.data['saved_tasks'] = jsonEncode([task('a').toJsonString()]);
    secure.failReads = true;
    final service = StorageService(store: store);

    await service.load();
    expect(service.loaded, isTrue);
    expect(service.error, isNotNull);

    await expectLater(
      service.save(task('x')),
      throwsA(isA<SecureStorageException>()),
    );
    expect(service.tasks, isEmpty);
    expect(
      (jsonDecode(secure.data['saved_tasks']!) as List).length,
      1,
      reason: 'existing secure data must not be overwritten',
    );
  });

  test('StorageService rolls back in-memory change when save fails', () async {
    final service = StorageService(store: store);
    await service.load();
    secure.failWrites = true;

    await expectLater(
      service.save(task('x')),
      throwsA(isA<SecureStorageException>()),
    );
    expect(service.tasks, isEmpty);
  });

  test('StorageService retry succeeds once storage is available', () async {
    secure.data['saved_tasks'] = jsonEncode([task('a').toJsonString()]);
    secure.failReads = true;
    final service = StorageService(store: store);
    await service.load();
    expect(service.error, isNotNull);

    secure.failReads = false;
    await service.retry();

    expect(service.error, isNull);
    expect(service.tasks.map((t) => t.id), ['a']);
  });
}
