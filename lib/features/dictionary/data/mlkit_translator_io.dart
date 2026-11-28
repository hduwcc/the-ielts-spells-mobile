import 'package:google_mlkit_translation/google_mlkit_translation.dart';

class MlKitTranslatorAdapter {
  bool get isSupported => true;

  final OnDeviceTranslatorModelManager _modelManager =
      OnDeviceTranslatorModelManager();

  Future<bool> areModelsDownloaded() async {
    try {
      final enOk = await _modelManager
          .isModelDownloaded(TranslateLanguage.english.bcpCode);
      final viOk = await _modelManager
          .isModelDownloaded(TranslateLanguage.vietnamese.bcpCode);
      return enOk && viOk;
    } catch (_) {
      return false;
    }
  }

  Future<bool> downloadModels() async {
    try {
      final enOk = await _modelManager
          .downloadModel(TranslateLanguage.english.bcpCode);
      final viOk = await _modelManager
          .downloadModel(TranslateLanguage.vietnamese.bcpCode);
      return enOk && viOk;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteModels() async {
    try {
      await _modelManager.deleteModel(TranslateLanguage.english.bcpCode);
      await _modelManager.deleteModel(TranslateLanguage.vietnamese.bcpCode);
    } catch (_) {}
  }

  Future<String?> translate({
    required String text,
    required String sourceLang,
    required String targetLang,
  }) async {
    final source = sourceLang == 'vi'
        ? TranslateLanguage.vietnamese
        : TranslateLanguage.english;
    final target = targetLang == 'en'
        ? TranslateLanguage.english
        : TranslateLanguage.vietnamese;
    final translator = OnDeviceTranslator(
      sourceLanguage: source,
      targetLanguage: target,
    );
    try {
      return await translator.translateText(text);
    } catch (_) {
      return null;
    } finally {
      await translator.close();
    }
  }
}
