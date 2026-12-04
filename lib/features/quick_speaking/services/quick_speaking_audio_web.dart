import 'dart:convert';
import 'package:dio/dio.dart';

Future<String> buildQuickSpeakingRecordingPath() async {
  return '';
}

/// Fetches the actual recorded audio Blob produced by `record_web` (`audio/webm` or `audio/wav`).
Future<({String? base64Data, String mimeType})> readQuickSpeakingAudioPayload(String? path) async {
  if (path == null || path.trim().isEmpty) {
    return (base64Data: null, mimeType: 'audio/webm');
  }
  try {
    final dio = Dio();
    final response = await dio.get<List<int>>(
      path,
      options: Options(responseType: ResponseType.bytes),
    );
    final bytes = response.data;
    if (bytes == null || bytes.length <= 512 || bytes.length > 6 * 1024 * 1024) {
      return (base64Data: null, mimeType: 'audio/webm');
    }
    final headerMime = response.headers
        .value('content-type')
        ?.split(';')
        .first
        .trim()
        .toLowerCase();
    final mime = (headerMime != null && headerMime.startsWith('audio/'))
        ? headerMime
        : _detectAudioMimeFromBytes(bytes);
    return (base64Data: base64Encode(bytes), mimeType: mime);
  } catch (_) {
    return (base64Data: null, mimeType: 'audio/webm');
  }
}

String _detectAudioMimeFromBytes(List<int> bytes) {
  if (bytes.length >= 12 &&
      bytes[0] == 0x52 &&
      bytes[1] == 0x49 &&
      bytes[2] == 0x46 &&
      bytes[3] == 0x46 &&
      bytes[8] == 0x57 &&
      bytes[9] == 0x41 &&
      bytes[10] == 0x56 &&
      bytes[11] == 0x45) {
    return 'audio/wav';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x1A &&
      bytes[1] == 0x45 &&
      bytes[2] == 0xDF &&
      bytes[3] == 0xA3) {
    return 'audio/webm';
  }
  if (bytes.length >= 4 &&
      bytes[0] == 0x4F &&
      bytes[1] == 0x67 &&
      bytes[2] == 0x67 &&
      bytes[3] == 0x53) {
    return 'audio/ogg';
  }
  if (bytes.length >= 8 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return 'audio/mp4';
  }
  return 'audio/webm';
}
