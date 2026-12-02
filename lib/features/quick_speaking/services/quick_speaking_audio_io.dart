import 'dart:convert';
import 'dart:io';

Future<String> buildQuickSpeakingRecordingPath() async {
  final ts = DateTime.now().millisecondsSinceEpoch;
  return '${Directory.systemTemp.path}${Platform.pathSeparator}quick_speaking_$ts.m4a';
}

Future<({String? base64Data, String mimeType})> readQuickSpeakingAudioPayload(String? path) async {
  if (path == null || path.trim().isEmpty) {
    return (base64Data: null, mimeType: 'audio/mp4');
  }
  try {
    final file = File(path);
    if (!await file.exists()) {
      return (base64Data: null, mimeType: 'audio/mp4');
    }
    final bytes = await file.readAsBytes();
    if (bytes.length <= 512 || bytes.length > 6 * 1024 * 1024) {
      return (base64Data: null, mimeType: 'audio/mp4');
    }
    return (base64Data: base64Encode(bytes), mimeType: 'audio/mp4');
  } catch (_) {
    return (base64Data: null, mimeType: 'audio/mp4');
  }
}
