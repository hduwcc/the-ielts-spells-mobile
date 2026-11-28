class MlKitTranslatorAdapter {
  bool get isSupported => false;

  Future<bool> areModelsDownloaded() async => false;

  Future<bool> downloadModels() async => false;

  Future<void> deleteModels() async {}

  Future<String?> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) async =>
      null;
}
