import 'package:flutter/foundation.dart';
import '../models/voice_profile.dart';
import 'secure_local_store.dart';

/// Voice profiles (names, ElevenLabs voice IDs, clip paths) and the selected
/// voice. Stored in the OS secure store.
class VoiceStorageService extends ChangeNotifier {
  VoiceStorageService({SecureLocalStore? store})
      : _store = store ?? SecureLocalStore.instance;

  static const _profilesKey = 'voice_profiles';
  static const _selectedKey = 'selected_voice_id';

  final SecureLocalStore _store;
  final List<VoiceProfile> _profiles = [];
  String? _selectedId;
  bool _loaded = false;
  bool _loadFailed = false;
  String? _error;

  List<VoiceProfile> get profiles => List.unmodifiable(_profiles);
  String? get selectedId => _selectedId;
  bool get loaded => _loaded;
  String? get error => _error;

  VoiceProfile? get selectedProfile {
    if (_selectedId == null) return null;
    try {
      return _profiles.firstWhere((p) => p.id == _selectedId);
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    if (_loaded && !_loadFailed) return;
    try {
      final raw = await _store.readStringList(_profilesKey);
      _profiles.clear();
      for (final s in raw) {
        try {
          _profiles.add(VoiceProfile.fromJsonString(s));
        } catch (_) {}
      }
      _profiles.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      _selectedId = await _store.readString(_selectedKey);
      _loadFailed = false;
      _error = null;
    } on SecureStorageException catch (e) {
      _loadFailed = true;
      _error = e.message;
    } catch (e) {
      debugPrint('Unexpected error loading voice profiles: $e');
      _loadFailed = true;
      _error = SecureLocalStore.friendlyError('load', e);
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> retry() => load();

  Future<void> save(VoiceProfile profile) async {
    await _ensureLoaded();
    final previous = List<VoiceProfile>.of(_profiles);
    final previousSelected = _selectedId;
    _profiles.removeWhere((p) => p.id == profile.id);
    _profiles.insert(0, profile);
    await _persistOrRollback(previous, previousSelected);
    notifyListeners();
  }

  Future<void> delete(String id) async {
    await _ensureLoaded();
    final previous = List<VoiceProfile>.of(_profiles);
    final previousSelected = _selectedId;
    _profiles.removeWhere((p) => p.id == id);
    if (_selectedId == id) {
      _selectedId = _profiles.isNotEmpty ? _profiles.first.id : null;
    }
    await _persistOrRollback(previous, previousSelected);
    notifyListeners();
  }

  Future<void> rename(String id, String newName) async {
    await _ensureLoaded();
    final index = _profiles.indexWhere((p) => p.id == id);
    if (index == -1) return;
    final previous = List<VoiceProfile>.of(_profiles);
    _profiles[index] = _profiles[index].copyWith(name: newName);
    await _persistOrRollback(previous, _selectedId);
    notifyListeners();
  }

  Future<void> select(String id) async {
    await _ensureLoaded();
    final previousSelected = _selectedId;
    _selectedId = id;
    try {
      await _store.writeString(_selectedKey, id);
    } catch (_) {
      _selectedId = previousSelected;
      notifyListeners();
      rethrow;
    }
    notifyListeners();
  }

  Future<void> _ensureLoaded() async {
    if (!_loaded || _loadFailed) await load();
    if (_loadFailed) {
      throw SecureStorageException(
        _error ?? SecureLocalStore.friendlyError('load', 'unknown error'),
      );
    }
  }

  Future<void> _persistOrRollback(
    List<VoiceProfile> previous,
    String? previousSelected,
  ) async {
    try {
      await _persist();
    } catch (_) {
      _profiles
        ..clear()
        ..addAll(previous);
      _selectedId = previousSelected;
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _persist() async {
    await _store.writeStringList(
      _profilesKey,
      _profiles.map((p) => p.toJsonString()).toList(),
    );
    if (_selectedId != null) {
      await _store.writeString(_selectedKey, _selectedId!);
    } else {
      await _store.delete(_selectedKey);
    }
  }
}
