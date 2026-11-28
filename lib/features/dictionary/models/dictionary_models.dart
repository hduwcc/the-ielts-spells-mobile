enum DictionaryDirection {
  auto('AUTO'),
  enVi('EN_VI'),
  viEn('VI_EN');

  final String wireValue;
  const DictionaryDirection(this.wireValue);

  static DictionaryDirection fromWire(String? value) {
    if (value == 'VI_EN') return DictionaryDirection.viEn;
    if (value == 'EN_VI') return DictionaryDirection.enVi;
    return DictionaryDirection.auto;
  }

  static final RegExp _viChars = RegExp(
    r'[àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ]',
    caseSensitive: false,
  );

  static DictionaryDirection resolve(String query, DictionaryDirection requested) {
    if (requested != DictionaryDirection.auto) return requested;
    return _viChars.hasMatch(query) ? DictionaryDirection.viEn : DictionaryDirection.enVi;
  }

  static String normalizeForSearch(String input) {
    const withAccents = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ'
        'ÀÁẠẢÃÂẦẤẬẨẪĂẰẮẶẲẴÈÉẸẺẼÊỀẾỆỂỄÌÍỊỈĨÒÓỌỎÕÔỒỐỘỔỖƠỜỚỢỞỠÙÚỤỦŨƯỪỨỰỬỮỲÝỴỶỸĐ';
    const withoutAccents = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd'
        'AAAAAAAAAAAAAAAAAEEEEEEEEEEEIIIIIOOOOOOOOOOOOOOOOOUUUUUUUUUUUYYYYYD';
    var out = input.replaceAll('\uFEFF', '').trim();
    for (int i = 0; i < withAccents.length; i++) {
      out = out.replaceAll(withAccents[i], withoutAccents[i]);
    }
    return out.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
  }
}

class DictionarySuggestItem {
  final String headword;
  final String direction;
  final String? ipa;
  final String? cefrLevel;
  final String? partOfSpeech;
  final String? summary;

  const DictionarySuggestItem({
    required this.headword,
    required this.direction,
    this.ipa,
    this.cefrLevel,
    this.partOfSpeech,
    this.summary,
  });

  factory DictionarySuggestItem.fromJson(Map<String, dynamic> json) {
    return DictionarySuggestItem(
      headword: json['headword']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'EN_VI',
      ipa: json['ipa']?.toString(),
      cefrLevel: json['cefrLevel']?.toString(),
      partOfSpeech: json['partOfSpeech']?.toString(),
      summary: json['summary']?.toString(),
    );
  }
}

class DictionaryExampleItem {
  final String text;
  final String translation;

  const DictionaryExampleItem({required this.text, required this.translation});

  factory DictionaryExampleItem.fromJson(Map<String, dynamic> json) {
    return DictionaryExampleItem(
      text: json['text']?.toString() ?? '',
      translation: json['translation']?.toString() ?? '',
    );
  }
}

class DictionaryMeaningItem {
  final String meaning;
  final List<DictionaryExampleItem> examples;

  const DictionaryMeaningItem({required this.meaning, required this.examples});

  factory DictionaryMeaningItem.fromJson(Map<String, dynamic> json) {
    final rawEx = (json['examples'] as List?) ?? const [];
    return DictionaryMeaningItem(
      meaning: json['meaning']?.toString() ?? '',
      examples: rawEx
          .whereType<Map>()
          .map((e) => DictionaryExampleItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class DictionaryMeaningGroup {
  final String partOfSpeech;
  final List<DictionaryMeaningItem> items;

  const DictionaryMeaningGroup({required this.partOfSpeech, required this.items});

  factory DictionaryMeaningGroup.fromJson(Map<String, dynamic> json) {
    final rawItems = (json['items'] as List?) ?? const [];
    return DictionaryMeaningGroup(
      partOfSpeech: json['partOfSpeech']?.toString() ?? 'general',
      items: rawItems
          .whereType<Map>()
          .map((e) => DictionaryMeaningItem.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
    );
  }
}

class DictionaryIeltsDefinition {
  final String partOfSpeech;
  final String definitionEn;
  final String definitionVi;
  final String exampleEn;
  final String exampleVi;
  final List<String> synonyms;
  final List<String> antonyms;

  const DictionaryIeltsDefinition({
    required this.partOfSpeech,
    required this.definitionEn,
    required this.definitionVi,
    required this.exampleEn,
    required this.exampleVi,
    required this.synonyms,
    required this.antonyms,
  });

  factory DictionaryIeltsDefinition.fromJson(Map<String, dynamic> json) {
    return DictionaryIeltsDefinition(
      partOfSpeech: json['partOfSpeech']?.toString() ?? '',
      definitionEn: json['definitionEn']?.toString() ?? '',
      definitionVi: json['definitionVi']?.toString() ?? '',
      exampleEn: json['exampleEn']?.toString() ?? '',
      exampleVi: json['exampleVi']?.toString() ?? '',
      synonyms: List<String>.from((json['synonyms'] as List?) ?? const []),
      antonyms: List<String>.from((json['antonyms'] as List?) ?? const []),
    );
  }
}

class DictionaryWordFamilyItem {
  final String word;
  final String pos;
  final String meaningVi;

  const DictionaryWordFamilyItem({
    required this.word,
    required this.pos,
    required this.meaningVi,
  });

  factory DictionaryWordFamilyItem.fromJson(Map<String, dynamic> json) {
    return DictionaryWordFamilyItem(
      word: json['word']?.toString() ?? '',
      pos: json['pos']?.toString() ?? '',
      meaningVi: json['meaningVi']?.toString() ?? json['meaning_vi']?.toString() ?? '',
    );
  }
}

class DictionaryLookupResult {
  final String headword;
  final String direction;
  final String? ipa;
  final String? phoneticUk;
  final String? phoneticUs;
  final String? audioUrl;
  final String? cefrLevel;
  final String? partOfSpeech;
  final String? summary;
  final List<DictionaryMeaningGroup> meanings;
  final List<DictionaryIeltsDefinition> ieltsDefinitions;
  final List<DictionaryWordFamilyItem> wordFamily;
  final String? etymology;
  final String source;
  final bool savedInNotebook;
  final bool isOffline;

  const DictionaryLookupResult({
    required this.headword,
    required this.direction,
    this.ipa,
    this.phoneticUk,
    this.phoneticUs,
    this.audioUrl,
    this.cefrLevel,
    this.partOfSpeech,
    this.summary,
    required this.meanings,
    required this.ieltsDefinitions,
    required this.wordFamily,
    this.etymology,
    required this.source,
    this.savedInNotebook = false,
    this.isOffline = false,
  });

  DictionaryLookupResult copyWith({bool? savedInNotebook}) {
    return DictionaryLookupResult(
      headword: headword,
      direction: direction,
      ipa: ipa,
      phoneticUk: phoneticUk,
      phoneticUs: phoneticUs,
      audioUrl: audioUrl,
      cefrLevel: cefrLevel,
      partOfSpeech: partOfSpeech,
      summary: summary,
      meanings: meanings,
      ieltsDefinitions: ieltsDefinitions,
      wordFamily: wordFamily,
      etymology: etymology,
      source: source,
      savedInNotebook: savedInNotebook ?? this.savedInNotebook,
      isOffline: isOffline,
    );
  }

  Map<String, dynamic> toJson() => {
        'headword': headword,
        'direction': direction,
        'ipa': ipa,
        'phoneticUk': phoneticUk,
        'phoneticUs': phoneticUs,
        'audioUrl': audioUrl,
        'cefrLevel': cefrLevel,
        'partOfSpeech': partOfSpeech,
        'summary': summary,
        'meanings': meanings
            .map((m) => {
                  'partOfSpeech': m.partOfSpeech,
                  'items': m.items
                      .map((it) => {
                            'meaning': it.meaning,
                            'examples': it.examples
                                .map((ex) => {'text': ex.text, 'translation': ex.translation})
                                .toList(),
                          })
                      .toList(),
                })
            .toList(),
        'ieltsDefinitions': ieltsDefinitions
            .map((d) => {
                  'partOfSpeech': d.partOfSpeech,
                  'definitionEn': d.definitionEn,
                  'definitionVi': d.definitionVi,
                  'exampleEn': d.exampleEn,
                  'exampleVi': d.exampleVi,
                  'synonyms': d.synonyms,
                  'antonyms': d.antonyms,
                })
            .toList(),
        'wordFamily': wordFamily
            .map((w) => {'word': w.word, 'pos': w.pos, 'meaningVi': w.meaningVi})
            .toList(),
        'etymology': etymology,
        'source': source,
        'savedInNotebook': savedInNotebook,
        'isOffline': isOffline,
      };

  factory DictionaryLookupResult.fromJson(Map<String, dynamic> json, {bool? isOffline}) {
    return DictionaryLookupResult(
      headword: json['headword']?.toString() ?? '',
      direction: json['direction']?.toString() ?? 'EN_VI',
      ipa: json['ipa']?.toString(),
      phoneticUk: json['phoneticUk']?.toString(),
      phoneticUs: json['phoneticUs']?.toString(),
      audioUrl: json['audioUrl']?.toString(),
      cefrLevel: json['cefrLevel']?.toString(),
      partOfSpeech: json['partOfSpeech']?.toString(),
      summary: json['summary']?.toString(),
      meanings: ((json['meanings'] as List?) ?? const [])
          .whereType<Map>()
          .map((m) => DictionaryMeaningGroup.fromJson(Map<String, dynamic>.from(m)))
          .toList(),
      ieltsDefinitions: ((json['ieltsDefinitions'] as List?) ?? const [])
          .whereType<Map>()
          .map((d) => DictionaryIeltsDefinition.fromJson(Map<String, dynamic>.from(d)))
          .toList(),
      wordFamily: ((json['wordFamily'] as List?) ?? const [])
          .whereType<Map>()
          .map((w) => DictionaryWordFamilyItem.fromJson(Map<String, dynamic>.from(w)))
          .toList(),
      etymology: json['etymology']?.toString(),
      source: json['source']?.toString() ?? 'DICT',
      savedInNotebook: json['savedInNotebook'] == true,
      isOffline: isOffline ?? (json['isOffline'] == true),
    );
  }
}

class KeyVocabHighlight {
  final String term;
  final String meaning;
  final String partOfSpeech;

  const KeyVocabHighlight({
    required this.term,
    required this.meaning,
    required this.partOfSpeech,
  });

  factory KeyVocabHighlight.fromJson(Map<String, dynamic> json) {
    return KeyVocabHighlight(
      term: json['term']?.toString() ?? '',
      meaning: json['meaning']?.toString() ?? '',
      partOfSpeech: json['partOfSpeech']?.toString() ?? '',
    );
  }
}

class TranslationResult {
  final String sourceText;
  final String translatedText;
  final String sourceLang;
  final String targetLang;
  final String provider;
  final String? ieltsTip;
  final List<KeyVocabHighlight> keyVocabulary;
  final bool isOffline;

  const TranslationResult({
    required this.sourceText,
    required this.translatedText,
    required this.sourceLang,
    required this.targetLang,
    required this.provider,
    this.ieltsTip,
    this.keyVocabulary = const [],
    this.isOffline = false,
  });

  factory TranslationResult.fromJson(Map<String, dynamic> json) {
    return TranslationResult(
      sourceText: json['sourceText']?.toString() ?? '',
      translatedText: json['translatedText']?.toString() ?? '',
      sourceLang: json['sourceLang']?.toString() ?? 'en',
      targetLang: json['targetLang']?.toString() ?? 'vi',
      provider: json['provider']?.toString() ?? 'ONLINE',
      ieltsTip: json['ieltsTip']?.toString(),
      keyVocabulary: ((json['keyVocabulary'] as List?) ?? const [])
          .whereType<Map>()
          .map((k) => KeyVocabHighlight.fromJson(Map<String, dynamic>.from(k)))
          .toList(),
      isOffline: false,
    );
  }
}
