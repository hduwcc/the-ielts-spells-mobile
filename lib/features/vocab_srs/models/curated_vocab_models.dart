import 'dart:convert';

enum DeckCategory {
  basic,
  advanced,
  intensive,
}

class CuratedDeckSummary {
  final String id;
  final String slug;
  final String name;
  final String category; // 'BASIC', 'ADVANCED', 'INTENSIVE'
  final String description;
  final int totalWords;
  final int notLearnedCount;
  final int familiarCount;
  final int masteredCount;
  final int orderIndex;

  CuratedDeckSummary({
    required this.id,
    required this.slug,
    required this.name,
    required this.category,
    required this.description,
    required this.totalWords,
    required this.notLearnedCount,
    required this.familiarCount,
    required this.masteredCount,
    required this.orderIndex,
  });

  int get masteredPercent =>
      totalWords > 0 ? ((masteredCount / totalWords) * 100).round() : 0;

  factory CuratedDeckSummary.fromJson(Map<String, dynamic> json) {
    return CuratedDeckSummary(
      id: json['id']?.toString() ?? '',
      slug: json['slug']?.toString() ?? '',
      name: json['name']?.toString() ?? 'Bộ từ vựng',
      category: (json['category']?.toString() ?? 'BASIC').toUpperCase(),
      description: json['description']?.toString() ?? '',
      totalWords: (json['totalWords'] as num?)?.toInt() ?? 0,
      notLearnedCount: (json['notLearnedCount'] as num?)?.toInt() ?? 0,
      familiarCount: (json['familiarCount'] as num?)?.toInt() ?? 0,
      masteredCount: (json['masteredCount'] as num?)?.toInt() ?? 0,
      orderIndex: (json['orderIndex'] as num?)?.toInt() ?? 0,
    );
  }
}

class SentenceChunk {
  final String vi;
  final String en;

  SentenceChunk({required this.vi, required this.en});

  factory SentenceChunk.fromJson(Map<String, dynamic> json) {
    return SentenceChunk(
      vi: json['vi']?.toString() ?? '',
      en: json['en']?.toString() ?? '',
    );
  }
}

class SentenceExercise {
  final String vi;
  final String en;
  final List<SentenceChunk> chunks;

  SentenceExercise({
    required this.vi,
    required this.en,
    required this.chunks,
  });

  factory SentenceExercise.fromJson(Map<String, dynamic> json) {
    List<SentenceChunk> chunksList = [];
    if (json['ck'] is List) {
      chunksList = (json['ck'] as List)
          .map((c) => SentenceChunk.fromJson(Map<String, dynamic>.from(c as Map)))
          .toList();
    }
    return SentenceExercise(
      vi: json['vi']?.toString() ?? '',
      en: json['en']?.toString() ?? '',
      chunks: chunksList,
    );
  }
}

class CuratedVocabItem {
  final String id;
  final String deckId;
  final String term;
  final String? partOfSpeech;
  final String? phonetic;
  final String meaning;
  final String? exampleSentence;
  final String? exampleSentenceVi;
  final String? chunk;
  final List<String> collocations;
  final String? tip;
  final SentenceExercise? cwe;
  final SentenceExercise? cwh;
  final SentenceExercise? w3e;
  final SentenceExercise? w3h;
  String masteryStatus; // 'NOT_LEARNED', 'FAMILIAR', 'MASTERED'
  bool savedInNotebook;

  CuratedVocabItem({
    required this.id,
    required this.deckId,
    required this.term,
    this.partOfSpeech,
    this.phonetic,
    required this.meaning,
    this.exampleSentence,
    this.exampleSentenceVi,
    this.chunk,
    required this.collocations,
    this.tip,
    this.cwe,
    this.cwh,
    this.w3e,
    this.w3h,
    required this.masteryStatus,
    required this.savedInNotebook,
  });

  factory CuratedVocabItem.fromJson(Map<String, dynamic> json) {
    // Parse collocations
    List<String> colls = [];
    final rawCollocs = json['collocationsJson'];
    if (rawCollocs is String && rawCollocs.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCollocs);
        if (decoded is List) {
          colls = decoded.map((e) => e.toString()).toList();
        }
      } catch (_) {}
    } else if (json['collocations'] is List) {
      colls = (json['collocations'] as List).map((e) => e.toString()).toList();
    }

    // Parse exercises
    SentenceExercise? cweEx;
    SentenceExercise? cwhEx;
    SentenceExercise? w3eEx;
    SentenceExercise? w3hEx;

    final rawExercise = json['exerciseJson'];
    if (rawExercise is String && rawExercise.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawExercise);
        if (decoded is Map<String, dynamic>) {
          if (decoded['cwe'] != null) cweEx = SentenceExercise.fromJson(Map<String, dynamic>.from(decoded['cwe']));
          if (decoded['cwh'] != null) cwhEx = SentenceExercise.fromJson(Map<String, dynamic>.from(decoded['cwh']));
          if (decoded['w3e'] != null) w3eEx = SentenceExercise.fromJson(Map<String, dynamic>.from(decoded['w3e']));
          if (decoded['w3h'] != null) w3hEx = SentenceExercise.fromJson(Map<String, dynamic>.from(decoded['w3h']));
        }
      } catch (_) {}
    }

    return CuratedVocabItem(
      id: json['id']?.toString() ?? '',
      deckId: json['deckId']?.toString() ?? '',
      term: json['term']?.toString() ?? json['word']?.toString() ?? '',
      partOfSpeech: json['partOfSpeech']?.toString() ?? json['pos']?.toString(),
      phonetic: json['phonetic']?.toString(),
      meaning: json['meaning']?.toString() ?? json['meaningVi']?.toString() ?? 'Chưa có định nghĩa',
      exampleSentence: json['exampleSentence']?.toString() ?? json['exampleEn']?.toString(),
      exampleSentenceVi: json['exampleSentenceVi']?.toString() ?? json['exampleVi']?.toString(),
      chunk: json['chunk']?.toString(),
      collocations: colls,
      tip: json['tip']?.toString(),
      cwe: cweEx,
      cwh: cwhEx,
      w3e: w3eEx,
      w3h: w3hEx,
      masteryStatus: (json['masteryStatus']?.toString() ?? 'NOT_LEARNED').toUpperCase(),
      savedInNotebook: json['savedInNotebook'] == true,
    );
  }
}
