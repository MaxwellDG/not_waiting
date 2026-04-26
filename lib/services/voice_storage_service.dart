import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/voice_profile.dart';

class VoiceStorageService extends ChangeNotifier {
  static const _profilesKey = 'voice_profiles';
  static const _selectedKey = 'selected_voice_id';

  final List<VoiceProfile> _profiles = [];
  String? _selectedId;
  bool _loaded = false;

  List<VoiceProfile> get profiles => List.unmodifiable(_profiles);
  String? get selectedId => _selectedId;
  bool get loaded => _loaded;

  VoiceProfile? get selectedProfile {
    if (_selectedId == null) return null;
    try {
      return _profiles.firstWhere((p) => p.id == _selectedId);
    } catch (_) {
      return null;
    }
  }

  Future<void> load() async {
    if (_loaded) return;
    final prefs = await SharedPreferences.getInstance();

    final raw = prefs.getStringList(_profilesKey) ?? [];
    _profiles.clear();
    for (final s in raw) {
      try {
        _profiles.add(VoiceProfile.fromJsonString(s));
      } catch (_) {}
    }
    _profiles.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    _selectedId = prefs.getString(_selectedKey);
    _loaded = true;
    notifyListeners();
  }

  Future<void> save(VoiceProfile profile) async {
    _profiles.removeWhere((p) => p.id == profile.id);
    _profiles.insert(0, profile);
    await _persist();
    notifyListeners();
  }

  Future<void> delete(String id) async {
    _profiles.removeWhere((p) => p.id == id);
    if (_selectedId == id) {
      _selectedId = _profiles.isNotEmpty ? _profiles.first.id : null;
    }
    await _persist();
    notifyListeners();
  }

  Future<void> rename(String id, String newName) async {
    final index = _profiles.indexWhere((p) => p.id == id);
    if (index == -1) return;
    _profiles[index] = _profiles[index].copyWith(name: newName);
    await _persist();
    notifyListeners();
  }

  Future<void> select(String id) async {
    _selectedId = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedKey, id);
    notifyListeners();
  }

  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _profilesKey,
      _profiles.map((p) => p.toJsonString()).toList(),
    );
    if (_selectedId != null) {
      await prefs.setString(_selectedKey, _selectedId!);
    } else {
      await prefs.remove(_selectedKey);
    }
  }
}
