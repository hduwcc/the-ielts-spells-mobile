import 'dart:convert';
import 'package:flutter/services.dart';

enum GameDifficulty { easy, medium, hard }

enum CefrLevel { a1, a2, b1, b2, c1, c2 }

extension CefrLevelExtension on CefrLevel {
  String get code => name.toUpperCase();

  String get shortLabel => code;

  String get label {
    switch (this) {
      case CefrLevel.a1:
        return 'A1 • Cơ bản (Từ vựng quen thuộc hàng ngày)';
      case CefrLevel.a2:
        return 'A2 • Sơ cấp (Giao tiếp thông dụng)';
      case CefrLevel.b1:
        return 'B1 • Trung cấp (Band 4.5 - 5.5)';
      case CefrLevel.b2:
        return 'B2 • Trung cao cấp (Band 6.0 - 6.5)';
      case CefrLevel.c1:
        return 'C1 • Cao cấp (Band 7.0 - 8.0)';
      case CefrLevel.c2:
        return 'C2 • Thành thạo (Band 8.5 - 9.0)';
    }
  }

  GameDifficulty toGameDifficulty() {
    switch (this) {
      case CefrLevel.a1:
      case CefrLevel.a2:
        return GameDifficulty.easy;
      case CefrLevel.b1:
      case CefrLevel.b2:
        return GameDifficulty.medium;
      case CefrLevel.c1:
      case CefrLevel.c2:
        return GameDifficulty.hard;
    }
  }
}

extension GameDifficultyExtension on GameDifficulty {
  CefrLevel get defaultCefr {
    switch (this) {
      case GameDifficulty.easy:
        return CefrLevel.a2;
      case GameDifficulty.medium:
        return CefrLevel.b1;
      case GameDifficulty.hard:
        return CefrLevel.c1;
    }
  }

  String get label {
    switch (this) {
      case GameDifficulty.easy:
        return 'Dễ (Band 5.0 - 6.0)';
      case GameDifficulty.medium:
        return 'Trung bình (Band 6.5 - 7.0)';
      case GameDifficulty.hard:
        return 'Khó (Band 7.5 - 8.5+)';
    }
  }

  String get shortLabel {
    switch (this) {
      case GameDifficulty.easy:
        return 'Dễ';
      case GameDifficulty.medium:
        return 'Vừa';
      case GameDifficulty.hard:
        return 'Khó';
    }
  }
}

class MiniGamesDataset {
  static Map<String, dynamic>? _cachedCefrBank;

  static Future<Map<String, dynamic>> _loadCefrBank() async {
    if (_cachedCefrBank != null) return _cachedCefrBank!;
    try {
      final raw = await rootBundle.loadString('assets/games/minigames_cefr_bank.json');
      _cachedCefrBank = jsonDecode(raw) as Map<String, dynamic>;
      return _cachedCefrBank!;
    } catch (_) {
      return const {};
    }
  }

  static const Set<String> _junkCollocationTokens = {
    'hers', 'his', 'him', 'her', 'my', 'your', 'our', 'their', 'mine', 'yours',
    'maybe', 'but', 'because', 'what', 'which', 'who', 'whom', 'that', 'this',
    'these', 'those', 'anything', 'something', 'nothing', 'everything', 'another',
    'else', 'then', 'so', 'also', 'too', 'very', 'all', 'both', 'each',
    'one', 'two', 'three', 'eight', 'ten', 'sixty', 'nineteen', 'eighty',
    'january', 'february', 'march', 'april', 'june', 'july', 'august',
    'september', 'october', 'november', 'december', '1st', 'called',
  };

  static bool _isMeaningfulCollocation(String left, String right) {
    final l = left.trim().toLowerCase();
    final r = right.trim().toLowerCase();
    if (l.isEmpty || r.isEmpty || l == r) return false;
    final lWords = l.split(RegExp(r'\s+'));
    final rWords = r.split(RegExp(r'\s+'));
    if (lWords.length == 1 && _junkCollocationTokens.contains(l)) return false;
    if (rWords.length == 1 && _junkCollocationTokens.contains(r)) return false;
    // Reject trivial pronoun-ending or preposition-number splits like "in + June", "see + him", "my + mum"
    if (RegExp(r'^\d').hasMatch(l) || RegExp(r'^\d').hasMatch(r)) return false;
    if ((l == 'in' || l == 'on' || l == 'at' || l == 'with') && rWords.length == 1 && r != 'time' && r != 'mind') {
      return false;
    }
    return true;
  }

  static Future<List<Map<String, String>>> loadCollocationsByCefr(CefrLevel level) async {
    final curated = List<Map<String, String>>.from(getCollocations(level.toGameDifficulty()));
    final seen = <String>{
      for (final p in curated) '${p['left']!.toLowerCase()}::${p['right']!.toLowerCase()}',
    };

    final bank = await _loadCefrBank();
    final collocationsMap = bank['collocations'] as Map<String, dynamic>?;
    final rawList = collocationsMap?[level.code] as List?;
    final merged = <Map<String, String>>[...curated];

    if (rawList != null && rawList.isNotEmpty) {
      for (final e in rawList) {
        if (e is! Map) continue;
        final left = e['left']?.toString().trim() ?? '';
        final right = e['right']?.toString().trim() ?? '';
        if (!_isMeaningfulCollocation(left, right)) continue;
        final key = '${left.toLowerCase()}::${right.toLowerCase()}';
        if (seen.add(key)) {
          merged.add({'left': left, 'right': right});
        }
      }
    }
    merged.shuffle();
    return merged;
  }

  static Future<List<Map<String, dynamic>>> loadSpeedVocabByCefr(
    CefrLevel level, {
    int count = 10,
  }) async {
    final bank = await _loadCefrBank();
    final speedMap = bank['speedVocab'] as Map<String, dynamic>?;
    final rawList = speedMap?[level.code] as List?;
    if (rawList != null && rawList.isNotEmpty) {
      final parsed = rawList
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      parsed.shuffle();
      return parsed.take(count).toList();
    }
    final fallback = List<Map<String, dynamic>>.from(getSpeedVocabItems(level.toGameDifficulty()));
    fallback.shuffle();
    return fallback.take(count).toList();
  }

  static List<Map<String, dynamic>> getGrammarItemsByCefr(CefrLevel level) {
    final items = switch (level) {
      CefrLevel.a1 => _grammarA1,
      CefrLevel.a2 => _grammarA2,
      CefrLevel.b1 => [...getGrammarItems(GameDifficulty.easy), ..._grammarA2.take(4)],
      CefrLevel.b2 => getGrammarItems(GameDifficulty.medium),
      CefrLevel.c1 => getGrammarItems(GameDifficulty.hard),
      CefrLevel.c2 => [...getGrammarItems(GameDifficulty.hard), ..._grammarC2Extra],
    };
    final copy = List<Map<String, dynamic>>.from(items);
    copy.shuffle();
    return copy;
  }

  static const List<Map<String, dynamic>> _grammarA1 = [
    {
      'id': 'ga1_1',
      'tokens': ['I', 'am', 'a', 'student', 'and', 'she', 'are', 'a', 'teacher.'],
      'errorIndex': 6,
      'correctedToken': 'is',
      'category': 'To Be (A1)',
      'explanationVi': 'Chủ ngữ số ít "she" đi với động từ to-be "is", không dùng "are".',
    },
    {
      'id': 'ga1_2',
      'tokens': ['He', 'eat', 'an', 'apple', 'for', 'breakfast', 'every', 'day.'],
      'errorIndex': 1,
      'correctedToken': 'eats',
      'category': 'Present Simple (A1)',
      'explanationVi': 'Chủ ngữ ngôi thứ ba số ít "He" ở hiện tại đơn thêm "s" ("eats").',
    },
    {
      'id': 'ga1_3',
      'tokens': ['I', 'have', 'a', 'umbrella', 'in', 'my', 'bag.'],
      'errorIndex': 2,
      'correctedToken': 'an',
      'category': 'Articles a/an (A1)',
      'explanationVi': 'Trước nguyên âm "u" (/ʌ/) của "umbrella" phải dùng mạo từ "an".',
    },
    {
      'id': 'ga1_4',
      'tokens': ['There', 'is', 'three', 'books', 'on', 'the', 'table.'],
      'errorIndex': 1,
      'correctedToken': 'are',
      'category': 'There is / There are (A1)',
      'explanationVi': 'Danh từ số nhiều "three books" đi với "There are".',
    },
    {
      'id': 'ga1_5',
      'tokens': ['My', 'birthday', 'is', 'on', 'July.'],
      'errorIndex': 3,
      'correctedToken': 'in',
      'category': 'Prepositions of Time (A1)',
      'explanationVi': 'Dùng giới từ "in" trước tháng ("in July"), chỉ dùng "on" trước ngày cụ thể.',
    },
    {
      'id': 'ga1_6',
      'tokens': ['Does', 'they', 'live', 'in', 'a', 'big', 'house?'],
      'errorIndex': 0,
      'correctedToken': 'Do',
      'category': 'Questions (A1)',
      'explanationVi': 'Chủ ngữ số nhiều "they" dùng trợ động từ "Do" ở câu hỏi hiện tại đơn.',
    },
    {
      'id': 'ga1_7',
      'tokens': ['She', 'don\'t', 'like', 'drinking', 'cold', 'coffee.'],
      'errorIndex': 1,
      'correctedToken': 'doesn\'t',
      'category': 'Negatives (A1)',
      'explanationVi': 'Chủ ngữ "She" ở thể phủ định hiện tại đơn dùng "doesn\'t".',
    },
    {
      'id': 'ga1_8',
      'tokens': ['There', 'are', 'two', 'child', 'playing', 'in', 'the', 'yard.'],
      'errorIndex': 3,
      'correctedToken': 'children',
      'category': 'Irregular Plural (A1)',
      'explanationVi': 'Dạng số nhiều bất quy tắc của "child" là "children".',
    },
    {
      'id': 'ga1_9',
      'tokens': ['My', 'sister', 'always', 'watch', 'cartoons', 'after', 'dinner.'],
      'errorIndex': 3,
      'correctedToken': 'watches',
      'category': 'Present Simple (A1)',
      'explanationVi': 'Chủ ngữ số ít "My sister" đi với động từ chia "-es": "watches".',
    },
    {
      'id': 'ga1_10',
      'tokens': ['We', 'usually', 'goes', 'to', 'the', 'park', 'on', 'Sunday.'],
      'errorIndex': 2,
      'correctedToken': 'go',
      'category': 'Subject-Verb Agreement (A1)',
      'explanationVi': 'Chủ ngữ "We" ở hiện tại đơn dùng động từ nguyên thể "go".',
    },
    {
      'id': 'ga1_11',
      'tokens': ['Look!', 'The', 'bus', 'are', 'coming', 'down', 'the', 'street.'],
      'errorIndex': 3,
      'correctedToken': 'is',
      'category': 'Present Continuous (A1)',
      'explanationVi': '"The bus" là danh từ số ít nên dùng trợ động từ "is".',
    },
    {
      'id': 'ga1_12',
      'tokens': ['How', 'many', 'milk', 'do', 'we', 'have', 'in', 'the', 'fridge?'],
      'errorIndex': 1,
      'correctedToken': 'much',
      'category': 'Countable vs Uncountable (A1)',
      'explanationVi': '"Milk" là danh từ không đếm được nên phải dùng "How much".',
    },
    {
      'id': 'ga1_13',
      'tokens': ['She', 'can', 'speaks', 'three', 'languages', 'very', 'well.'],
      'errorIndex': 2,
      'correctedToken': 'speak',
      'category': 'Modal Verb Can (A1)',
      'explanationVi': 'Sau động từ khuyết thiếu "can" luôn là động từ nguyên mẫu không "s": "speak".',
    },
    {
      'id': 'ga1_14',
      'tokens': ['I', 'am', 'born', 'in', 'a', 'small', 'coastal', 'town.'],
      'errorIndex': 1,
      'correctedToken': 'was',
      'category': 'Be Born (A1)',
      'explanationVi': 'Sự kiện ra đời đã xảy ra trong quá khứ nên dùng "I was born".',
    },
  ];

  static const List<Map<String, dynamic>> _grammarA2 = [
    {
      'id': 'ga2_1',
      'tokens': ['This', 'movie', 'is', 'more', 'better', 'than', 'the', 'old', 'one.'],
      'errorIndex': 3,
      'correctedToken': '',
      'category': 'Comparatives (A2)',
      'explanationVi': '"Better" đã là dạng so sánh hơn của "good", không thêm "more" ở trước.',
    },
    {
      'id': 'ga2_2',
      'tokens': ['Last', 'night,', 'we', 'goed', 'to', 'the', 'cinema', 'together.'],
      'errorIndex': 3,
      'correctedToken': 'went',
      'category': 'Past Simple (A2)',
      'explanationVi': 'Quá khứ bất quy tắc của động từ "go" là "went", không thêm "-ed".',
    },
    {
      'id': 'ga2_3',
      'tokens': ['How', 'much', 'friends', 'do', 'you', 'have', 'at', 'school?'],
      'errorIndex': 1,
      'correctedToken': 'many',
      'category': 'Quantifiers (A2)',
      'explanationVi': '"Friends" là danh từ đếm được số nhiều nên phải dùng "How many".',
    },
    {
      'id': 'ga2_4',
      'tokens': ['She', 'was', 'watching', 'TV', 'while', 'her', 'brother', 'read', 'a', 'book.'],
      'errorIndex': 7,
      'correctedToken': 'was reading',
      'category': 'Past Continuous (A2)',
      'explanationVi': 'Hai hành động diễn ra song song trong quá khứ nối bằng "while" đều chia quá khứ tiếp diễn.',
    },
    {
      'id': 'ga2_5',
      'tokens': ['You', 'should', 'to', 'drink', 'more', 'water', 'every', 'day.'],
      'errorIndex': 2,
      'correctedToken': '',
      'category': 'Modal Verbs (A2)',
      'explanationVi': 'Sau động từ khuyết thiếu "should" luôn là động từ nguyên thể không "to".',
    },
    {
      'id': 'ga2_6',
      'tokens': ['He', 'is', 'the', 'most', 'tallest', 'boy', 'in', 'our', 'class.'],
      'errorIndex': 3,
      'correctedToken': '',
      'category': 'Superlatives (A2)',
      'explanationVi': 'Tính từ ngắn "tall" chia so sánh nhất là "tallest", không dùng kèm "most".',
    },
    {
      'id': 'ga2_7',
      'tokens': ['We', 'haven\'t', 'saw', 'our', 'grandparents', 'since', 'last', 'summer.'],
      'errorIndex': 2,
      'correctedToken': 'seen',
      'category': 'Present Perfect (A2)',
      'explanationVi': 'Thì hiện tại hoàn thành dùng phân từ hai "have/has + V3" ("seen").',
    },
    {
      'id': 'ga2_8',
      'tokens': ['Please', 'remember', 'locking', 'the', 'door', 'before', 'you', 'leave.'],
      'errorIndex': 2,
      'correctedToken': 'to lock',
      'category': 'Verb Patterns (A2)',
      'explanationVi': '"Remember to V" là nhớ phải làm việc gì đó sắp tới; "remember V-ing" là nhớ đã làm trong quá khứ.',
    },
    {
      'id': 'ga2_9',
      'tokens': ['Although', 'it', 'rained', 'heavily,', 'but', 'we', 'still', 'went', 'hiking.'],
      'errorIndex': 4,
      'correctedToken': '',
      'category': 'Conjunctions (A2)',
      'explanationVi': 'Trong tiếng Anh đã có "Although" đứng đầu mệnh đề thì không dùng thêm "but" ở vế sau.',
    },
    {
      'id': 'ga2_10',
      'tokens': ['This', 'dictionary', 'is', 'more', 'usefuler', 'than', 'the', 'old', 'edition.'],
      'errorIndex': 4,
      'correctedToken': 'useful',
      'category': 'Comparatives (A2)',
      'explanationVi': 'Tính từ dài "useful" dùng "more useful", không thêm đuôi "-er".',
    },
    {
      'id': 'ga2_11',
      'tokens': ['She', 'has', 'lived', 'in', 'Hanoi', 'for', '2018.'],
      'errorIndex': 5,
      'correctedToken': 'since',
      'category': 'For vs Since (A2)',
      'explanationVi': 'Trước mốc thời gian cụ thể "2018" dùng "since"; "for" đi với khoảng thời gian.',
    },
    {
      'id': 'ga2_12',
      'tokens': ['Do', 'you', 'mind', 'to', 'open', 'the', 'window', 'for', 'fresh', 'air?'],
      'errorIndex': 3,
      'correctedToken': 'opening',
      'category': 'Gerunds (A2)',
      'explanationVi': 'Cấu trúc lịch sự "Do you mind + V-ing" ("opening"), không dùng "to V".',
    },
    {
      'id': 'ga2_13',
      'tokens': ['Neither', 'Tom', 'nor', 'his', 'friends', 'was', 'at', 'the', 'meeting.'],
      'errorIndex': 5,
      'correctedToken': 'were',
      'category': 'Neither/Nor Agreement (A2)',
      'explanationVi': 'Với "Neither A nor B", động từ chia theo chủ ngữ gần nhất ("his friends" số nhiều → "were").',
    },
    {
      'id': 'ga2_14',
      'tokens': ['If', 'it', 'will', 'rain', 'tomorrow,', 'we', 'will', 'stay', 'indoors.'],
      'errorIndex': 2,
      'correctedToken': 'rains',
      'category': 'First Conditional (A2)',
      'explanationVi': 'Trong mệnh đề "If" câu điều kiện loại 1 chỉ dùng thì hiện tại đơn ("rains"), không dùng "will".',
    },
  ];

  static const List<Map<String, dynamic>> _grammarC2Extra = [
    {
      'id': 'gc2_1',
      'tokens': ['Seldom', 'we', 'have', 'witnessed', 'such', 'unprecedented', 'ecological', 'resilience.'],
      'errorIndex': 1,
      'correctedToken': 'have we',
      'category': 'Negative Inversion (C2)',
      'explanationVi': 'Khi trạng từ phủ định "Seldom" đứng đầu câu, cần đảo trợ động từ lên trước chủ ngữ ("Seldom have we...").',
    },
    {
      'id': 'gc2_2',
      'tokens': ['Had', 'the', 'policy', 'been', 'enacted', 'earlier,', 'disparities', 'would', 'diminish', 'today.'],
      'errorIndex': 8,
      'correctedToken': 'have diminished',
      'category': 'Mixed Conditional (C2)',
      'explanationVi': 'Giả định quá khứ dẫn đến kết quả đã diễn ra hoặc hoàn tất: cân nhắc phối thì chính xác theo ngữ cảnh.',
    },
  ];
  // ==========================================
  // 1. COLLOCATION HUNTER DATASET
  // ==========================================

  static List<Map<String, String>> getCollocations(GameDifficulty difficulty) {
    switch (difficulty) {
      case GameDifficulty.easy:
        return [
          {'left': 'make', 'right': 'a big decision'},
          {'left': 'take', 'right': 'detailed notes'},
          {'left': 'pay', 'right': 'close attention'},
          {'left': 'gain', 'right': 'valuable knowledge'},
          {'left': 'catch', 'right': 'someone\'s attention'},
          {'left': 'give', 'right': 'helpful advice'},
          {'left': 'save', 'right': 'precious time'},
          {'left': 'reach', 'right': 'a final agreement'},
          {'left': 'raise', 'right': 'public awareness'},
          {'left': 'broaden', 'right': 'one\'s horizons'},
          {'left': 'set', 'right': 'a realistic goal'},
          {'left': 'break', 'right': 'a bad habit'},
          {'left': 'spend', 'right': 'quality time'},
          {'left': 'express', 'right': 'personal opinion'},
          {'left': 'overcome', 'right': 'major difficulties'},
          {'left': 'achieve', 'right': 'great success'},
          {'left': 'face', 'right': 'tough challenges'},
          {'left': 'play', 'right': 'an active role'},
          {'left': 'improve', 'right': 'living standards'},
          {'left': 'build', 'right': 'strong confidence'},
        ];

      case GameDifficulty.medium:
        return [
          {'left': 'pose', 'right': 'a serious threat'},
          {'left': 'deeply', 'right': 'rooted in culture'},
          {'left': 'exert', 'right': 'a profound impact'},
          {'left': 'bridge', 'right': 'the generation gap'},
          {'left': 'foster', 'right': 'creativity and innovation'},
          {'left': 'pave', 'right': 'the way for progress'},
          {'left': 'yield', 'right': 'promising results'},
          {'left': 'bear', 'right': 'full responsibility'},
          {'left': 'draw', 'right': 'a valid conclusion'},
          {'left': 'reach', 'right': 'a broad consensus'},
          {'left': 'address', 'right': 'a pressing concern'},
          {'left': 'allocate', 'right': 'national resources'},
          {'left': 'fulfill', 'right': 'academic criteria'},
          {'left': 'curb', 'right': 'environmental pollution'},
          {'left': 'trigger', 'right': 'economic recession'},
          {'left': 'harness', 'right': 'solar energy'},
          {'left': 'tackle', 'right': 'unemployment crisis'},
          {'left': 'instill', 'right': 'moral values'},
          {'left': 'maintain', 'right': 'ecological balance'},
          {'left': 'strike', 'right': 'a work-life balance'},
        ];

      case GameDifficulty.hard:
        return [
          {'left': 'wreak', 'right': 'havoc on biodiversity'},
          {'left': 'shed', 'right': 'light on the enigma'},
          {'left': 'cast', 'right': 'doubt on the theory'},
          {'left': 'grapple', 'right': 'with dire consequences'},
          {'left': 'run', 'right': 'contrary to popular belief'},
          {'left': 'exercise', 'right': 'utmost restraint'},
          {'left': 'strike', 'right': 'a delicate balance'},
          {'left': 'reap', 'right': 'tangible benefits'},
          {'left': 'precipitate', 'right': 'an economic downfall'},
          {'left': 'engender', 'right': 'mutual understanding'},
          {'left': 'stem', 'right': 'from systemic flaws'},
          {'left': 'hinge', 'right': 'on multilateral cooperation'},
          {'left': 'catalyze', 'right': 'technological breakthrough'},
          {'left': 'herald', 'right': 'a new digital era'},
          {'left': 'attenuate', 'right': 'societal friction'},
          {'left': 'exacerbate', 'right': 'existing disparities'},
          {'left': 'relinquish', 'right': 'monopolistic control'},
          {'left': 'disseminate', 'right': 'scholarly findings'},
          {'left': 'jeopardize', 'right': 'future sustainability'},
          {'left': 'underscore', 'right': 'the paramount importance'},
        ];
    }
  }

  // ==========================================
  // 2. GRAMMAR DETECTIVE DATASET
  // ==========================================

  static List<Map<String, dynamic>> getGrammarItems(GameDifficulty difficulty) {
    switch (difficulty) {
      case GameDifficulty.easy:
        return [
          {
            'id': 'ge1',
            'tokens': ['She', 'go', 'to', 'the', 'library', 'every', 'Saturday', 'morning.'],
            'errorIndex': 1,
            'correctedToken': 'goes',
            'category': 'Subject-Verb Agreement',
            'explanationVi': 'Chủ ngữ "She" ở thì hiện tại đơn đi kèm động từ thêm -s/-es ("goes").',
          },
          {
            'id': 'ge2',
            'tokens': ['There', 'are', 'a', 'lot', 'of', 'informations', 'on', 'the', 'website.'],
            'errorIndex': 5,
            'correctedToken': 'information',
            'category': 'Uncountable Noun',
            'explanationVi': '"Information" là danh từ không đếm được trong tiếng Anh, tuyệt đối không thêm số nhiều "s".',
          },
          {
            'id': 'ge3',
            'tokens': ['He', 'is', 'interested', 'on', 'learning', 'foreign', 'languages.'],
            'errorIndex': 3,
            'correctedToken': 'in',
            'category': 'Preposition Error',
            'explanationVi': 'Cụm từ chuẩn là "interested in something" (thích thú điều gì), không đi với giới từ "on".',
          },
          {
            'id': 'ge4',
            'tokens': ['Many', 'people', 'enjoys', 'watching', 'movies', 'at', 'home.'],
            'errorIndex': 2,
            'correctedToken': 'enjoy',
            'category': 'Subject-Verb Agreement',
            'explanationVi': '"People" là danh từ số nhiều, vì vậy động từ phải ở dạng nguyên mẫu "enjoy".',
          },
          {
            'id': 'ge5',
            'tokens': ['Yesterday,', 'my', 'brother', 'buy', 'a', 'new', 'laptop', 'online.'],
            'errorIndex': 3,
            'correctedToken': 'bought',
            'category': 'Past Tense',
            'explanationVi': 'Với trạng từ chỉ thời gian quá khứ "Yesterday", động từ phải chia ở quá khứ đơn ("bought").',
          },
          {
            'id': 'ge6',
            'tokens': ['I', 'look', 'forward', 'to', 'meet', 'you', 'next', 'week.'],
            'errorIndex': 4,
            'correctedToken': 'meeting',
            'category': 'Verb Pattern',
            'explanationVi': 'Cấu trúc "look forward to" luôn đi kèm với danh động từ V-ing ("meeting").',
          },
          {
            'id': 'ge7',
            'tokens': ['Neither', 'John', 'or', 'his', 'friends', 'arrived', 'on', 'time.'],
            'errorIndex': 2,
            'correctedToken': 'nor',
            'category': 'Correlative Conjunction',
            'explanationVi': 'Cặp liên từ song hành chuẩn là "Neither ... nor", còn "Either ... or".',
          },
          {
            'id': 'ge8',
            'tokens': ['She', 'speaks', 'English', 'very', 'good', 'in', 'daily', 'conversations.'],
            'errorIndex': 4,
            'correctedToken': 'well',
            'category': 'Adverb vs Adjective',
            'explanationVi': 'Bổ nghĩa cho động từ "speaks" phải dùng trạng từ "well", không dùng tính từ "good".',
          },
        ];

      case GameDifficulty.medium:
        return [
          {
            'id': 'gm1',
            'tokens': ['The', 'number', 'of', 'vehicles', 'have', 'surged', 'dramatically', 'recently.'],
            'errorIndex': 4,
            'correctedToken': 'has',
            'category': 'Subject-Verb Agreement',
            'explanationVi': '"The number of + danh từ số nhiều" đi với động từ số ít ("has surged"), chỉ có "A number of" mới đi với số nhiều.',
          },
          {
            'id': 'gm2',
            'tokens': ['Despite', 'of', 'studying', 'hard,', 'she', 'could', 'not', 'pass', 'the', 'test.'],
            'errorIndex': 1,
            'correctedToken': '',
            'category': 'Preposition Error',
            'explanationVi': 'Sau "Despite" không có "of" (Despite + N/V-ing). Chỉ "In spite of" mới dùng giới từ "of".',
          },
          {
            'id': 'gm3',
            'tokens': ['Technology', 'allows', 'people', 'communicating', 'easily', 'across', 'borders.'],
            'errorIndex': 3,
            'correctedToken': 'to communicate',
            'category': 'Verb Pattern',
            'explanationVi': 'Cấu trúc chuẩn là "allow someone TO DO something", không dùng trực tiếp dạng V-ing.',
          },
          {
            'id': 'gm4',
            'tokens': ['Governments', 'should', 'prioritize', 'invest', 'in', 'clean', 'energy.'],
            'errorIndex': 3,
            'correctedToken': 'investing',
            'category': 'Gerund vs Infinitive',
            'explanationVi': 'Động từ "prioritize" luôn đi kèm với danh từ hoặc danh động từ V-ing ("prioritize investing").',
          },
          {
            'id': 'gm5',
            'tokens': ['One', 'of', 'the', 'main', 'reason', 'is', 'rapid', 'urbanization.'],
            'errorIndex': 4,
            'correctedToken': 'reasons',
            'category': 'Singular vs Plural',
            'explanationVi': 'Cấu trúc "One of the + danh từ số nhiều" bắt buộc danh từ phải thêm "s" ("reasons").',
          },
          {
            'id': 'gm6',
            'tokens': ['If', 'she', 'had', 'listened', 'to', 'advice,', 'she', 'would', 'succeed.'],
            'errorIndex': 8,
            'correctedToken': 'would have succeeded',
            'category': 'Third Conditional',
            'explanationVi': 'Câu điều kiện loại 3 diễn tả giả định quá khứ: "If + had + V3, S + would have + V3".',
          },
          {
            'id': 'gm7',
            'tokens': ['The', 'committee', 'discussed', 'about', 'the', 'proposed', 'environmental', 'reforms.'],
            'errorIndex': 3,
            'correctedToken': '',
            'category': 'Redundant Preposition',
            'explanationVi': 'Động từ ngoại động từ "discuss" đi trực tiếp với tân ngữ, không đi kèm "about".',
          },
          {
            'id': 'gm8',
            'tokens': ['He', 'is', 'accustomed', 'to', 'wake', 'up', 'at', 'dawn.'],
            'errorIndex': 4,
            'correctedToken': 'waking',
            'category': 'Preposition + Gerund',
            'explanationVi': 'Cụm "be accustomed to + V-ing" (quen với việc làm gì), trong đó "to" là giới từ.',
          },
        ];

      case GameDifficulty.hard:
        return [
          {
            'id': 'gh1',
            'tokens': ['Hardly', 'had', 'the', 'lecture', 'started', 'than', 'the', 'fire', 'alarm', 'rang.'],
            'errorIndex': 5,
            'correctedToken': 'when',
            'category': 'Negative Inversion',
            'explanationVi': 'Cấu trúc đảo ngữ chuẩn: "Hardly had + S + V3 WHEN + S + V-ed". Chỉ "No sooner" mới đi với "than".',
          },
          {
            'id': 'gh2',
            'tokens': ['The', 'board', 'demanded', 'that', 'every', 'employee', 'is', 'punctual.'],
            'errorIndex': 6,
            'correctedToken': 'be',
            'category': 'Subjunctive Mood',
            'explanationVi': 'Trong mệnh đề giả định sau "demanded that...", động từ phải ở dạng nguyên thể không "to" ("be punctual").',
          },
          {
            'id': 'gh3',
            'tokens': ['Not', 'only', 'she', 'finished', 'the', 'essay,', 'but', 'she', 'also', 'excelled.'],
            'errorIndex': 2,
            'correctedToken': 'did she finish',
            'category': 'Fronting Inversion',
            'explanationVi': 'Khi cụm "Not only" đứng đầu câu, mệnh đề đầu tiên bắt buộc phải đảo ngữ ("Not only did she finish...").',
          },
          {
            'id': 'gh4',
            'tokens': ['Walking', 'through', 'the', 'park,', 'a', 'heavy', 'rain', 'suddenly', 'began.'],
            'errorIndex': 4,
            'correctedToken': 'we were caught in',
            'category': 'Dangling Modifier',
            'explanationVi': 'Lỗi phân từ treo (Dangling participle): Cơn mưa không thể "đi bộ qua công viên". Chủ ngữ chính phải là người đi bộ.',
          },
          {
            'id': 'gh5',
            'tokens': ['Were', 'he', 'to', 'arrived', 'early,', 'the', 'symposium', 'would', 'proceed.'],
            'errorIndex': 3,
            'correctedToken': 'arrive',
            'category': 'Inversion in Conditionals',
            'explanationVi': 'Đảo ngữ câu điều kiện loại 2 với "Were": "Were + S + TO V-inf" ("Were he to arrive...").',
          },
          {
            'id': 'gh6',
            'tokens': ['The', 'students', 'preferred', 'researching', 'online', 'rather', 'than', 'to', 'visit', 'libraries.'],
            'errorIndex': 7,
            'correctedToken': '',
            'category': 'Parallel Structure',
            'explanationVi': 'Cấu trúc song hành với "prefer doing ... rather than ...": bỏ "to", giữ nguyên động từ dạng nguyên thể hoặc V-ing đồng nhất.',
          },
          {
            'id': 'gh7',
            'tokens': ['Scarcely', 'the', 'delegates', 'had', 'convened', 'when', 'the', 'blackout', 'struck.'],
            'errorIndex': 1,
            'correctedToken': 'had the delegates',
            'category': 'Negative Inversion',
            'explanationVi': 'Đảo ngữ với "Scarcely": "Scarcely + HAD + S + V3 when ...".',
          },
          {
            'id': 'gh8',
            'tokens': ['It', 'is', 'imperative', 'that', 'she', 'submits', 'the', 'dissertation', 'promptly.'],
            'errorIndex': 5,
            'correctedToken': 'submit',
            'category': 'Subjunctive Mood',
            'explanationVi': 'Thể giả định sau tính từ mệnh lệnh "It is imperative that + S + V-bare" ("submit").',
          },
        ];
    }
  }

  // ==========================================
  // 3. SPEED VOCAB DATASET
  // ==========================================

  static List<Map<String, dynamic>> getSpeedVocabItems(GameDifficulty difficulty) {
    switch (difficulty) {
      case GameDifficulty.easy:
        return [
          {
            'id': 'sve1',
            'word': 'Crucial',
            'pos': 'adj',
            'phonetic': '/ˈkruː.ʃəl/',
            'correctMeaning': 'Cực kỳ quan trọng, quyết định',
            'options': ['Bình thường, dễ dãi', 'Cực kỳ quan trọng, quyết định', 'Nguy hiểm, độc hại', 'Tạm thời, ngắn ngủi'],
          },
          {
            'id': 'sve2',
            'word': 'Acquire',
            'pos': 'v',
            'phonetic': '/əˈkwaɪər/',
            'correctMeaning': 'Đạt được, thu nhận được',
            'options': ['Đánh mất, làm hỏng', 'Trì hoãn thời gian', 'Đạt được, thu nhận được', 'Từ chối dứt khoát'],
          },
          {
            'id': 'sve3',
            'word': 'Efficient',
            'pos': 'adj',
            'phonetic': '/ɪˈfɪʃ.ənt/',
            'correctMeaning': 'Hiệu quả, năng suất cao',
            'options': ['Hiệu quả, năng suất cao', 'Chậm chạp, lề mề', 'Tốn kém chi phí', 'Phức tạp, rắc rối'],
          },
          {
            'id': 'sve4',
            'word': 'Benefit',
            'pos': 'n',
            'phonetic': '/ˈben.ɪ.fɪt/',
            'correctMeaning': 'Lợi ích, thuận lợi',
            'options': ['Tác hại, rủi ro', 'Lợi ích, thuận lợi', 'Khoản nợ lớn', 'Trở ngại ban đầu'],
          },
          {
            'id': 'sve5',
            'word': 'Maintain',
            'pos': 'v',
            'phonetic': '/meɪnˈteɪn/',
            'correctMeaning': 'Duy trì, giữ vững',
            'options': ['Phá hủy hoàn toàn', 'Duy trì, giữ vững', 'Thay đổi liên tục', 'Rời bỏ vị trí'],
          },
          {
            'id': 'sve6',
            'word': 'Significant',
            'pos': 'adj',
            'phonetic': '/sɪɡˈnɪf.ɪ.kənt/',
            'correctMeaning': 'Đáng kể, có ý nghĩa lớn',
            'options': ['Nhỏ bé, vô nghĩa', 'Đáng kể, có ý nghĩa lớn', 'Lộn xộn, bất thường', 'Khó hiểu, mơ hồ'],
          },
          {
            'id': 'sve7',
            'word': 'Contribute',
            'pos': 'v',
            'phonetic': '/kənˈtrɪb.juːt/',
            'correctMeaning': 'Đóng góp, góp phần',
            'options': ['Lấy đi tất cả', 'Phản đối dữ dội', 'Đóng góp, góp phần', 'Thất hứa nhiều lần'],
          },
          {
            'id': 'sve8',
            'word': 'Diverse',
            'pos': 'adj',
            'phonetic': '/daɪˈvɜːs/',
            'correctMeaning': 'Đa dạng, phong phú',
            'options': ['Đơn điệu, tẻ nhạt', 'Đa dạng, phong phú', 'Chật hẹp, gò bó', 'Cổ xưa, lỗi thời'],
          },
          {
            'id': 'sve9',
            'word': 'Pollution',
            'pos': 'n',
            'phonetic': '/pəˈluː.ʃən/',
            'correctMeaning': 'Sự ô nhiễm môi trường',
            'options': ['Không khí trong lành', 'Sự ô nhiễm môi trường', 'Cảnh quan thiên nhiên', 'Nguồn nước sạch'],
          },
          {
            'id': 'sve10',
            'word': 'Solution',
            'pos': 'n',
            'phonetic': '/səˈluː.ʃən/',
            'correctMeaning': 'Giải pháp, cách khắc phục',
            'options': ['Nguyên nhân gốc rễ', 'Sự bế tắc lâu dài', 'Giải pháp, cách khắc phục', 'Trở ngại nghiêm trọng'],
          },
        ];

      case GameDifficulty.medium:
        return [
          {
            'id': 'svm1',
            'word': 'Procrastinate',
            'pos': 'v',
            'phonetic': '/prəˈkræs.tɪ.neɪt/',
            'correctMeaning': 'Trì hoãn, chần chừ',
            'options': ['Thúc đẩy tiến độ', 'Trì hoãn, chần chừ', 'Hợp tác chặt chẽ', 'Phân chia tài nguyên'],
          },
          {
            'id': 'svm2',
            'word': 'Ubiquitous',
            'pos': 'adj',
            'phonetic': '/juːˈbɪk.wə.təs/',
            'correctMeaning': 'Phổ biến, ở đâu cũng có',
            'options': ['Hiếm gặp, quý giá', 'Tạm thời, ngắn ngủi', 'Phổ biến, ở đâu cũng có', 'Nghiêm khắc, ngặt nghèo'],
          },
          {
            'id': 'svm3',
            'word': 'Mitigate',
            'pos': 'v',
            'phonetic': '/ˈmɪt.ɪ.ɡeɪt/',
            'correctMeaning': 'Làm giảm bớt, xoa dịu',
            'options': ['Làm trầm trọng thêm', 'Làm giảm bớt, xoa dịu', 'Bắt buộc tuân thủ', 'Kích hoạt hệ thống'],
          },
          {
            'id': 'svm4',
            'word': 'Detrimental',
            'pos': 'adj',
            'phonetic': '/ˌdet.rɪˈmen.təl/',
            'correctMeaning': 'Gây hại, có hại',
            'options': ['Có lợi cho sức khỏe', 'Vô thưởng vô phạt', 'Gây hại, có hại', 'Thiết yếu, bắt buộc'],
          },
          {
            'id': 'svm5',
            'word': 'Plausible',
            'pos': 'adj',
            'phonetic': '/ˈplɔː.zə.bəl/',
            'correctMeaning': 'Hợp lý, đáng tin cậy',
            'options': ['Hoàn toàn vô căn cứ', 'Kỳ quặc, khó tin', 'Hợp lý, đáng tin cậy', 'Tàn nhẫn, lạnh lùng'],
          },
          {
            'id': 'svm6',
            'word': 'Substantiate',
            'pos': 'v',
            'phonetic': '/səbˈstæn.ʃi.eɪt/',
            'correctMeaning': 'Chứng minh bằng bằng chứng',
            'options': ['Bác bỏ phán quyết', 'Che giấu sự thật', 'Chứng minh bằng bằng chứng', 'Trì hoãn điều tra'],
          },
          {
            'id': 'svm7',
            'word': 'Disparity',
            'pos': 'n',
            'phonetic': '/dɪˈspær.ə.ti/',
            'correctMeaning': 'Sự chênh lệch, bất bình đẳng',
            'options': ['Sự tương đồng tuyệt đối', 'Sự chênh lệch, bất bình đẳng', 'Hiệp ước hòa bình', 'Mối quan hệ thân thiết'],
          },
          {
            'id': 'svm8',
            'word': 'Exemplify',
            'pos': 'v',
            'phonetic': '/ɪɡˈzem.plɪ.faɪ/',
            'correctMeaning': 'Minh họa, là tấm gương cho',
            'options': ['Lên án công khai', 'Minh họa, là tấm gương cho', 'Xóa bỏ quy định', 'Đơn giản hóa vấn đề'],
          },
          {
            'id': 'svm9',
            'word': 'Pragmatic',
            'pos': 'adj',
            'phonetic': '/præɡˈmæt.ɪk/',
            'correctMeaning': 'Thực tế, mang tính thực tiễn',
            'options': ['Mộng mơ, viển vông', 'Lý thuyết suông', 'Thực tế, mang tính thực tiễn', 'Bảo thủ, cứng nhắc'],
          },
          {
            'id': 'svm10',
            'word': 'Alleviate',
            'pos': 'v',
            'phonetic': '/əˈliː.vi.eɪt/',
            'correctMeaning': 'Xoa dịu, giảm bớt đau đớn',
            'options': ['Kích động xung đột', 'Xoa dịu, giảm bớt đau đớn', 'Phóng đại hậu quả', 'Bỏ bê trách nhiệm'],
          },
        ];

      case GameDifficulty.hard:
        return [
          {
            'id': 'svh1',
            'word': 'Ephemeral',
            'pos': 'adj',
            'phonetic': '/ɪˈfem.ər.əl/',
            'correctMeaning': 'Phù du, chóng tàn, ngắn ngủi',
            'options': ['Bất diệt, vĩnh hằng', 'Phù du, chóng tàn, ngắn ngủi', 'Vững chắc như núi', 'Lan rộng khắp nơi'],
          },
          {
            'id': 'svh2',
            'word': 'Exacerbate',
            'pos': 'v',
            'phonetic': '/ɪɡˈzæs.ə.beɪt/',
            'correctMeaning': 'Làm trầm trọng thêm tình hình',
            'options': ['Xoa dịu mâu thuẫn', 'Làm trầm trọng thêm tình hình', 'Thống kê số liệu', 'Phê bình nghiêm khắc'],
          },
          {
            'id': 'svh3',
            'word': 'Equivocal',
            'pos': 'adj',
            'phonetic': '/ɪˈkwɪv.ə.kəl/',
            'correctMeaning': 'Mập mờ, nước đôi, không rõ ràng',
            'options': ['Chính xác tuyệt đối', 'Đồng thuận cao', 'Mập mờ, nước đôi, không rõ ràng', 'Dứt khoát, minh bạch'],
          },
          {
            'id': 'svh4',
            'word': 'Pernicious',
            'pos': 'adj',
            'phonetic': '/pəˈnɪʃ.əs/',
            'correctMeaning': 'Hiểm hại, gây tác hại âm thầm',
            'options': ['Hiểm hại, gây tác hại âm thầm', 'Rực rỡ, lộng lẫy', 'Khoan dung, độ lượng', 'Bất ngờ, đột ngột'],
          },
          {
            'id': 'svh5',
            'word': 'Ubiquity',
            'pos': 'n',
            'phonetic': '/juːˈbɪk.wə.ti/',
            'correctMeaning': 'Sự có mặt ở khắp mọi nơi',
            'options': ['Sự khan hiếm trầm trọng', 'Sự có mặt ở khắp mọi nơi', 'Vùng sâu vùng xa', 'Khoảnh khắc thoáng qua'],
          },
          {
            'id': 'svh6',
            'word': 'Anomalous',
            'pos': 'adj',
            'phonetic': '/əˈnɒm.ə.ləs/',
            'correctMeaning': 'Bất thường, dị thường',
            'options': ['Đúng quy chuẩn', 'Bất thường, dị thường', 'Được dự đoán trước', 'Hài hòa cân đối'],
          },
          {
            'id': 'svh7',
            'word': 'Sycophant',
            'pos': 'n',
            'phonetic': '/ˈsɪk.ə.fænt/',
            'correctMeaning': 'Kẻ nịnh hót, bợ đỡ',
            'options': ['Người lãnh đạo uy tín', 'Kẻ thù không đội trời chung', 'Kẻ nịnh hót, bợ đỡ', 'Nhà nghiên cứu độc lập'],
          },
          {
            'id': 'svh8',
            'word': 'Intransigent',
            'pos': 'adj',
            'phonetic': '/ɪnˈtræn.zɪ.dʒənt/',
            'correctMeaning': 'Ngoan cố, không chịu thỏa hiệp',
            'options': ['Dễ thuyết phục, linh hoạt', 'Ngoan cố, không chịu thỏa hiệp', 'Nhút nhát, e dè', 'Tận tâm, chu đáo'],
          },
          {
            'id': 'svh9',
            'word': 'Juxtaposition',
            'pos': 'n',
            'phonetic': '/ˌdʒʌk.stə.pəˈzɪʃ.ən/',
            'correctMeaning': 'Sự đặt cạnh nhau để tương phản',
            'options': ['Sự cô lập hoàn toàn', 'Sự đặt cạnh nhau để tương phản', 'Sự pha trộn hòa tan', 'Sự biến mất dần dần'],
          },
          {
            'id': 'svh10',
            'word': 'Paradigm',
            'pos': 'n',
            'phonetic': '/ˈpær.ə.daɪm/',
            'correctMeaning': 'Mô hình, hệ hình tư duy chuẩn',
            'options': ['Sai sót kỹ thuật nhỏ', 'Mô hình, hệ hình tư duy chuẩn', 'Ý kiến cá nhân chủ quan', 'Trở ngại tạm thời'],
          },
        ];
    }
  }
}
