import 'package:shared_preferences/shared_preferences.dart';

/// The agent (default ElevenLabs voice) the user picked on the Welcome screen.
///
/// Stored in plain shared_preferences on purpose: the choice isn't sensitive.
/// The key is deliberately different from the old "selected_voice_id" key,
/// which the secure-storage migration reads and deletes.
class AgentSelectionStore {
  const AgentSelectionStore();

  static const String key = 'selected_agent_voice_id';

  Future<void> save(String voiceId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(key, voiceId);
  }

  Future<String?> load() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(key);
  }
}
