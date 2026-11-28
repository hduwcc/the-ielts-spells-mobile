import '../models/dictionary_models.dart';

class SqliteDictionaryAdapter {
  Future<bool> isBundleInstalled() async => false;

  Future<int> getEntryCount() async => 0;

  Future<bool> saveBundleBytes(List<int> bytes) async => false;

  Future<void> deleteBundle() async {}

  Future<List<DictionarySuggestItem>> suggest(
    String query,
    DictionaryDirection direction,
    int limit,
  ) async =>
      const [];

  Future<DictionaryLookupResult?> lookup(
    String word,
    DictionaryDirection direction,
  ) async =>
      null;
}
