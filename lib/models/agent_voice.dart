/// A default ElevenLabs premade voice offered as an "agent" on the welcome
/// screen. Samples are bundled MP3 assets generated once by
/// not_waiting_api/scripts/generate_voice_samples.py (no API key in the app).
class AgentVoice {
  final String id;
  final String name;
  final String description;

  const AgentVoice({
    required this.id,
    required this.name,
    required this.description,
  });

  /// Asset path relative to the assets bundle, as used by audioplayers'
  /// AssetSource (which prefixes "assets/" itself).
  String get sampleAsset => 'voice_samples/$id.mp3';
}

const List<AgentVoice> kAgentVoices = [
  AgentVoice(
    id: '21m00Tcm4TlvDq8ikWAM',
    name: 'Rachel',
    description: 'Calm, American, female',
  ),
  AgentVoice(
    id: 'pNInz6obpgDQGcFmaJgB',
    name: 'Adam',
    description: 'Deep, American, male',
  ),
  AgentVoice(
    id: 'EXAVITQu4vr4xnSDxMaL',
    name: 'Sarah',
    description: 'Soft, friendly, American, female',
  ),
  AgentVoice(
    id: 'IKne3meq5aSn9XLyUdCD',
    name: 'Charlie',
    description: 'Casual, Australian, male',
  ),
  AgentVoice(
    id: 'onwK4e9ZLuTAKqWW03F9',
    name: 'Daniel',
    description: 'Authoritative, British, male',
  ),
  AgentVoice(
    id: 'pFZP5JQG7iQjIQuC4Bku',
    name: 'Lily',
    description: 'Warm, British, female',
  ),
];
