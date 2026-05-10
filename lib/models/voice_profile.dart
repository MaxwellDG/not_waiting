import 'dart:convert';

class AudioClip {
  final String path;
  final String fileName;
  final String source; // 'upload' | 'recording'

  const AudioClip({
    required this.path,
    required this.fileName,
    required this.source,
  });

  Map<String, dynamic> toJson() => {
        'path': path,
        'fileName': fileName,
        'source': source,
      };

  factory AudioClip.fromJson(Map<String, dynamic> json) => AudioClip(
        path: json['path'] as String,
        fileName: json['fileName'] as String,
        source: json['source'] as String,
      );
}

class VoiceProfile {
  final String id;
  final String name;
  final List<AudioClip> clips;
  final DateTime createdAt;
  final String? elevenLabsVoiceId; // null until cloned

  const VoiceProfile({
    required this.id,
    required this.name,
    required this.clips,
    required this.createdAt,
    this.elevenLabsVoiceId,
  });

  bool get isCloned => elevenLabsVoiceId != null;

  VoiceProfile copyWith({
    String? name,
    List<AudioClip>? clips,
    String? elevenLabsVoiceId,
  }) {
    return VoiceProfile(
      id: id,
      name: name ?? this.name,
      clips: clips ?? this.clips,
      createdAt: createdAt,
      elevenLabsVoiceId: elevenLabsVoiceId ?? this.elevenLabsVoiceId,
    );
  }

  int get totalClips => clips.length;
  int get uploadedCount => clips.where((c) => c.source == 'upload').length;
  int get recordedCount => clips.where((c) => c.source == 'recording').length;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'clips': clips.map((c) => c.toJson()).toList(),
        'createdAt': createdAt.toIso8601String(),
        'elevenLabsVoiceId': elevenLabsVoiceId,
      };

  factory VoiceProfile.fromJson(Map<String, dynamic> json) => VoiceProfile(
        id: json['id'] as String,
        name: json['name'] as String,
        clips: (json['clips'] as List<dynamic>)
            .map((e) => AudioClip.fromJson(e as Map<String, dynamic>))
            .toList(),
        createdAt: DateTime.parse(json['createdAt'] as String),
        elevenLabsVoiceId: json['elevenLabsVoiceId'] as String?,
      );

  String toJsonString() => jsonEncode(toJson());

  factory VoiceProfile.fromJsonString(String s) =>
      VoiceProfile.fromJson(jsonDecode(s) as Map<String, dynamic>);
}
