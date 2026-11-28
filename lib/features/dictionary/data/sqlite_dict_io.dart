import 'dart:convert';
import 'dart:io';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/dictionary_models.dart';

class SqliteDictionaryAdapter {
  static const String _dbFileName = 'ielts_dict.sqlite';
  Database? _db;

  Future<String> _dbPath() async {
    final dir = await getDatabasesPath();
    return p.join(dir, _dbFileName);
  }

  Future<bool> isBundleInstalled() async {
    try {
      final path = await _dbPath();
      final file = File(path);
      return file.existsSync() && file.lengthSync() > 1024;
    } catch (_) {
      return false;
    }
  }

  Future<bool> saveBundleBytes(List<int> bytes) async {
    try {
      await _db?.close();
      _db = null;
      final path = await _dbPath();
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> deleteBundle() async {
    await _db?.close();
    _db = null;
    final path = await _dbPath();
    final file = File(path);
    if (file.existsSync()) {
      await file.delete();
    }
  }

  Future<Database?> _open() async {
    if (_db != null && _db!.isOpen) return _db;
    if (!await isBundleInstalled()) return null;
    final path = await _dbPath();
    _db = await openDatabase(path, readOnly: true);
    return _db;
  }

  Future<int> getEntryCount() async {
    final db = await _open();
    if (db == null) return 0;
    final rows = await db.rawQuery('SELECT COUNT(*) AS c FROM dictionary_entries');
    return (rows.first['c'] as num?)?.toInt() ?? 0;
  }

  Future<List<DictionarySuggestItem>> suggest(
    String query,
    DictionaryDirection direction,
    int limit,
  ) async {
    final db = await _open();
    if (db == null) return const [];
    final clean = query.trim();
    if (clean.isEmpty) return const [];

    final resolved = DictionaryDirection.resolve(clean, direction);
    final lower = clean.toLowerCase();
    final norm = DictionaryDirection.normalizeForSearch(clean);

    final rows = await db.rawQuery(
      '''
      SELECT headword, direction, ipa, cefr_level, part_of_speech, summary
      FROM dictionary_entries
      WHERE direction = ?
        AND (headword_lower LIKE ? OR normalized_headword LIKE ?)
      ORDER BY
        CASE WHEN headword_lower = ? THEN 0 ELSE 1 END,
        LENGTH(headword),
        headword_lower
      LIMIT ?
      ''',
      [resolved.wireValue, '$lower%', '$norm%', lower, limit],
    );

    return rows
        .map((r) => DictionarySuggestItem(
              headword: r['headword']?.toString() ?? '',
              direction: r['direction']?.toString() ?? resolved.wireValue,
              ipa: r['ipa']?.toString(),
              cefrLevel: r['cefr_level']?.toString(),
              partOfSpeech: r['part_of_speech']?.toString(),
              summary: r['summary']?.toString(),
            ))
        .toList();
  }

  Future<DictionaryLookupResult?> lookup(
    String word,
    DictionaryDirection direction,
  ) async {
    final db = await _open();
    if (db == null) return null;
    final clean = word.trim();
    if (clean.isEmpty) return null;

    final resolved = DictionaryDirection.resolve(clean, direction);
    final lower = clean.toLowerCase();
    final norm = DictionaryDirection.normalizeForSearch(clean);

    var rows = await db.rawQuery(
      '''
      SELECT headword, direction, ipa, cefr_level, part_of_speech, summary, payload_json, source
      FROM dictionary_entries
      WHERE direction = ? AND (headword_lower = ? OR normalized_headword = ?)
      ORDER BY CASE WHEN headword_lower = ? THEN 0 ELSE 1 END, id
      LIMIT 1
      ''',
      [resolved.wireValue, lower, norm, lower],
    );

    if (rows.isEmpty) {
      final other = resolved == DictionaryDirection.enVi
          ? DictionaryDirection.viEn
          : DictionaryDirection.enVi;
      rows = await db.rawQuery(
        '''
        SELECT headword, direction, ipa, cefr_level, part_of_speech, summary, payload_json, source
        FROM dictionary_entries
        WHERE direction = ? AND (headword_lower = ? OR normalized_headword = ?)
        LIMIT 1
        ''',
        [other.wireValue, lower, norm],
      );
    }

    if (rows.isEmpty) return null;
    final r = rows.first;
    Map<String, dynamic> payload = {};
    try {
      payload = jsonDecode(r['payload_json']?.toString() ?? '{}') as Map<String, dynamic>;
    } catch (_) {}

    return DictionaryLookupResult.fromJson({
      'headword': r['headword'],
      'direction': r['direction'],
      'ipa': r['ipa'],
      'phoneticUk': payload['phoneticUk'],
      'phoneticUs': payload['phoneticUs'],
      'audioUrl': payload['audioUrl'],
      'cefrLevel': r['cefr_level'],
      'partOfSpeech': r['part_of_speech'],
      'summary': r['summary'],
      'meanings': payload['meanings'] ?? const [],
      'ieltsDefinitions': payload['ieltsDefinitions'] ?? const [],
      'wordFamily': payload['wordFamily'] ?? const [],
      'etymology': payload['etymology'],
      'source': '${r['source']} (Offline SQLite)',
      'savedInNotebook': false,
      'isOffline': true,
    });
  }
}
