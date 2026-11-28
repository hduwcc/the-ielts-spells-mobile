class InChatSpeechPlatform {
  static bool get isSupported => false;

  static Future<void> start({
    required String locale,
    required void Function(String transcript, bool isFinal) onResult,
    required void Function(String error) onError,
    required void Function() onEnd,
  }) async {
    onError('Trình duyệt hiện tại không hỗ trợ nhận diện giọng nói trực tiếp.');
    onEnd();
  }

  static void stop() {}
}
