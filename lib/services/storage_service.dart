import 'package:flutter/foundation.dart';
import '../models/saved_task.dart';
import 'secure_local_store.dart';

/// Saved tasks (names, phone numbers, instructions and info fields such as
/// confirmation numbers). Stored in the OS secure store.
class StorageService extends ChangeNotifier {
  StorageService({SecureLocalStore? store})
      : _store = store ?? SecureLocalStore.instance;

  static const _key = 'saved_tasks';

  final SecureLocalStore _store;
  final List<SavedTask> _tasks = [];
  bool _loaded = false;
  bool _loadFailed = false;
  String? _error;

  List<SavedTask> get tasks => List.unmodifiable(_tasks);
  bool get loaded => _loaded;

  /// Set when secure storage could not be read. The UI shows this instead of
  /// an empty list.
  String? get error => _error;

  Future<void> load() async {
    if (_loaded && !_loadFailed) return;
    try {
      final raw = await _store.readStringList(_key);
      _tasks.clear();
      for (final s in raw) {
        try {
          _tasks.add(SavedTask.fromJsonString(s));
        } catch (_) {
          // skip corrupted entries
        }
      }
      // newest first
      _tasks.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _loadFailed = false;
      _error = null;
    } on SecureStorageException catch (e) {
      _loadFailed = true;
      _error = e.message;
    } catch (e) {
      debugPrint('Unexpected error loading saved tasks: $e');
      _loadFailed = true;
      _error = SecureLocalStore.friendlyError('load', e);
    }
    _loaded = true;
    notifyListeners();
  }

  /// Retries loading after a secure storage error.
  Future<void> retry() => load();

  Future<void> save(SavedTask task) async {
    await _ensureLoaded();
    final previous = List<SavedTask>.of(_tasks);
    _tasks.removeWhere((t) => t.id == task.id);
    _tasks.insert(0, task);
    await _persistOrRollback(previous);
    notifyListeners();
  }

  Future<void> delete(String id) async {
    await _ensureLoaded();
    final previous = List<SavedTask>.of(_tasks);
    _tasks.removeWhere((t) => t.id == id);
    await _persistOrRollback(previous);
    notifyListeners();
  }

  Future<void> rename(String id, String newName) async {
    await _ensureLoaded();
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    final previous = List<SavedTask>.of(_tasks);
    _tasks[index] = _tasks[index].copyWith(name: newName);
    await _persistOrRollback(previous);
    notifyListeners();
  }

  /// Never write if the existing data couldn't be read, or we'd overwrite it.
  Future<void> _ensureLoaded() async {
    if (!_loaded || _loadFailed) await load();
    if (_loadFailed) {
      throw SecureStorageException(
        _error ?? SecureLocalStore.friendlyError('load', 'unknown error'),
      );
    }
  }

  Future<void> _persistOrRollback(List<SavedTask> previous) async {
    try {
      await _persist();
    } catch (_) {
      _tasks
        ..clear()
        ..addAll(previous);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _persist() async {
    await _store.writeStringList(
      _key,
      _tasks.map((t) => t.toJsonString()).toList(),
    );
  }
}
