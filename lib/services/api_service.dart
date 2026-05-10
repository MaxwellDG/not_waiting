import 'dart:io';
import 'package:http/http.dart' as http;
import 'dart:convert';

class ApiService {
  // Update this whenever your ngrok URL changes
  static const String baseUrl = 'https://charcoal-scoured-hula.ngrok-free.dev';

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
      final ext = filename.split('.').last.toLowerCase();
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
  static Future<String> initiateCall({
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
    return json['call_id'] as String;
  }

}
