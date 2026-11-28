class StorySentence {
  final String id;
  final String en;
  final String vi;

  const StorySentence({
    required this.id,
    required this.en,
    required this.vi,
  });

  factory StorySentence.fromJson(Map<String, dynamic> json) {
    return StorySentence(
      id: (json['id'] ?? '').toString(),
      en: (json['en'] ?? '').toString(),
      vi: (json['vi'] ?? '').toString(),
    );
  }
}

class StoryHighlightWord {
  final String word;
  final String cefr;
  final String ipa;
  final String pos;
  final String meaningVi;

  const StoryHighlightWord({
    required this.word,
    required this.cefr,
    required this.ipa,
    required this.pos,
    required this.meaningVi,
  });

  factory StoryHighlightWord.fromJson(Map<String, dynamic> json) {
    return StoryHighlightWord(
      word: (json['word'] ?? '').toString(),
      cefr: (json['cefr'] ?? '').toString(),
      ipa: (json['ipa'] ?? '').toString(),
      pos: (json['pos'] ?? '').toString(),
      meaningVi: (json['meaningVi'] ?? '').toString(),
    );
  }
}

class StoryQuestion {
  final String promptEn;
  final String promptVi;
  final List<String> choices;
  final List<String> choicesVi;
  final int correctIndex;
  final String explanationVi;

  const StoryQuestion({
    required this.promptEn,
    required this.promptVi,
    required this.choices,
    required this.choicesVi,
    required this.correctIndex,
    required this.explanationVi,
  });

  factory StoryQuestion.fromJson(Map<String, dynamic> json) {
    return StoryQuestion(
      promptEn: (json['promptEn'] ?? '').toString(),
      promptVi: (json['promptVi'] ?? '').toString(),
      choices: List<String>.from((json['choices'] as List? ?? const []).map((e) => e.toString())),
      choicesVi: List<String>.from((json['choicesVi'] as List? ?? const []).map((e) => e.toString())),
      correctIndex: (json['correctIndex'] as num?)?.toInt() ?? 0,
      explanationVi: (json['explanationVi'] ?? '').toString(),
    );
  }
}

class BilingualStory {
  final String id;
  final String titleEn;
  final String titleVi;
  final String cefr;
  final String category;
  final int readingMinutes;
  final int wordCount;
  final String summaryEn;
  final String summaryVi;
  final String? moralEn;
  final String? moralVi;
  final List<StoryHighlightWord> highlights;
  final List<StorySentence> sentences;
  final List<StoryQuestion> questions;
  final String source;

  const BilingualStory({
    required this.id,
    required this.titleEn,
    required this.titleVi,
    required this.cefr,
    required this.category,
    required this.readingMinutes,
    required this.wordCount,
    required this.summaryEn,
    required this.summaryVi,
    this.moralEn,
    this.moralVi,
    required this.highlights,
    required this.sentences,
    required this.questions,
    required this.source,
  });

  factory BilingualStory.fromJson(Map<String, dynamic> json) {
    return BilingualStory(
      id: (json['id'] ?? '').toString(),
      titleEn: (json['titleEn'] ?? '').toString(),
      titleVi: (json['titleVi'] ?? '').toString(),
      cefr: (json['cefr'] ?? 'A2').toString().toUpperCase(),
      category: (json['category'] ?? 'Truyện ngắn').toString(),
      readingMinutes: (json['readingMinutes'] as num?)?.toInt() ?? 2,
      wordCount: (json['wordCount'] as num?)?.toInt() ?? 0,
      summaryEn: (json['summaryEn'] ?? '').toString(),
      summaryVi: (json['summaryVi'] ?? '').toString(),
      moralEn: json['moralEn']?.toString(),
      moralVi: json['moralVi']?.toString(),
      highlights: (json['highlights'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoryHighlightWord.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      sentences: (json['sentences'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => StorySentence.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      questions: (json['questions'] as List? ?? const [])
          .whereType<Map>()
          .map((e) => StoryQuestion.fromJson(Map<String, dynamic>.from(e)))
          .toList(),
      source: (json['source'] ?? '').toString(),
    );
  }
}
