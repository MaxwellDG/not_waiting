import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/saved_task.dart';

class StorageService extends ChangeNotifier {
  static const _key = 'saved_tasks';

  final List<SavedTask> _tasks = [];
  bool _loaded = false;

  List<SavedTask> get tasks => List.unmodifiable(_tasks);
  bool get loaded => _loaded;

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? [];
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
    _loaded = true;
    notifyListeners();
  }

  Future<void> save(SavedTask task) async {
    _tasks.removeWhere((t) => t.id == task.id);
    _tasks.insert(0, task);
    await _persist();
    notifyListeners();
  }

  Future<void> delete(String id) async {
    _tasks.removeWhere((t) => t.id == id);
    await _persist();
    notifyListeners();
  }

  Future<void> rename(String id, String newName) async {
    final index = _tasks.indexWhere((t) => t.id == id);
    if (index == -1) return;
    _tasks[index] = _tasks[index].copyWith(name: newName);
    await _persist();
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _key,
      _tasks.map((t) => t.toJsonString()).toList(),
    );
  }
}
