import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:convert';

class ApiService {
  // Update this whenever your ngrok URL changes
  static const String baseUrl = 'https://charcoal-scoured-hula.ngrok-free.dev';

  /// WebSocket URL for monitoring a live call.
  static String monitorWsUrl(String sessionKey) {
    final wsBase = baseUrl
        .replaceFirst('https://', 'wss://')
        .replaceFirst('http://', 'ws://');
    return '$wsBase/stream/monitor/ws/$sessionKey';
  }

  /// Clone a voice on ElevenLabs via our backend.
  /// Returns the ElevenLabs voice_id on success.
  static Future<String> cloneVoice({
    required String name,
    required List<String> audioPaths,
  }) async {
    final uri = Uri.parse('$baseUrl/voices/clone');
    final request = http.MultipartRequest('POST', uri);

    request.fields['name'] = name;

    for (final path in audioPaths) {
      final file = File(path);
      final bytes = await file.readAsBytes();
      final filename = path.split('/').last;
      request.files.add(http.MultipartFile.fromBytes(
        'files',
        bytes,
        filename: filename,
      ));
    }

    final streamed = await request.send();
    final body = await streamed.stream.bytesToString();

    if (streamed.statusCode != 200) {
      throw Exception('Clone failed (${streamed.statusCode}): $body');
    }

    final json = jsonDecode(body) as Map<String, dynamic>;
    return json['voice_id'] as String;
  }

  /// Initiate an outbound AI phone call.
  /// Returns a map with 'call_id' and 'session_key'.
  static Future<Map<String, String>> initiateCall({
    required String phoneNumber,
    required String task,
    required Map<String, String> info,
    String? voiceId,
  }) async {
    final uri = Uri.parse('$baseUrl/calls/initiate');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'phone_number': phoneNumber,
        'task': task,
        'info': info,
        if (voiceId != null) 'voice_id': voiceId,
      }),
    );

    if (response.statusCode != 200) {
      throw Exception('Call failed (${response.statusCode}): ${response.body}');
    }

    final json = jsonDecode(response.body) as Map<String, dynamic>;
    return {
      'call_id': json['call_id'] as String,
      'session_key': json['session_key'] as String,
    };
  }

  /// Take over a live call from the AI by bridging the user into a conference.
  static Future<void> takeOver({
    required String sessionKey,
    required String phoneNumber,
  }) async {
    final uri = Uri.parse('$baseUrl/calls/$sessionKey/takeover');
    final response = await http.post(
      uri,
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'phone_number': phoneNumber}),
    );

    if (response.statusCode != 200) {
      throw Exception('Takeover failed (${response.statusCode}): ${response.body}');
    }
  }
}
