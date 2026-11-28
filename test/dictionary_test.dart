import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/features/dictionary/data/hybrid_dictionary_repository.dart';
import 'package:the_ielts_spells_mobile/features/dictionary/models/dictionary_models.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  test('DictionaryDirection resolves EN_VI and VI_EN and normalizes accents', () {
    expect(
      DictionaryDirection.resolve('resilient', DictionaryDirection.auto),
      DictionaryDirection.enVi,
    );
    expect(
      DictionaryDirection.resolve('giáo dục', DictionaryDirection.auto),
      DictionaryDirection.viEn,
    );
    expect(
      DictionaryDirection.normalizeForSearch('Giáo Dục'),
      'giao duc',
    );
  });

  test('Core embedded IELTS dictionary loads offline EN->VI and VI->EN entries', () async {
    final repo = HybridDictionaryRepository.instance;
    final enSuggestions = await repo.suggest('serend', direction: DictionaryDirection.enVi, limit: 5);
    expect(enSuggestions.any((e) => e.headword.toLowerCase() == 'serendipity'), isTrue);

    final lookupRes = await repo.lookup('serendipity', direction: DictionaryDirection.enVi);
    expect(lookupRes, isNotNull);
    expect(lookupRes!.headword.toLowerCase(), 'serendipity');
    expect(lookupRes.cefrLevel, 'C2');

    // Verify user-reported regressions: wordFamily target "rainy" & Vietnamese phrase "Cơn mưa"
    final rainyRes = await repo.lookup('rainy', direction: DictionaryDirection.auto);
    expect(rainyRes, isNotNull);
    expect(rainyRes!.headword.toLowerCase(), 'rainy');

    final conMuaRes = await repo.lookup('Cơn mưa', direction: DictionaryDirection.auto);
    expect(conMuaRes, isNotNull);
    expect(conMuaRes!.direction, 'VI_EN');
    expect(conMuaRes.summary?.toLowerCase(), contains('rain'));
  });
}
