import 'package:shared_preferences/shared_preferences.dart';

/// Whether the user has ever added a cloned voice.
///
/// Plain shared_preferences on purpose (not sensitive). While this is false,
/// the dashboard's "AI Agent Voice" dropdown shows the "Personal Cloned Voice"
/// entry with a "+" icon.
class ClonedVoiceStore {
  const ClonedVoiceStore();

  static const String key = 'has_cloned_voice';

  /// Defaults to false.
  Future<bool> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(key) ?? false;
  }

  Future<void> save(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, value);
  }
}
