import 'package:flutter_test/flutter_test.dart';
import 'package:the_ielts_spells_mobile/features/mini_games/data/mini_games_dataset.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('MiniGamesDataset loads rich CEFR A1-C2 collocations and speed vocab items', () async {
    final a1Colls = await MiniGamesDataset.loadCollocationsByCefr(CefrLevel.a1);
    final a2Colls = await MiniGamesDataset.loadCollocationsByCefr(CefrLevel.a2);
    final c2Colls = await MiniGamesDataset.loadCollocationsByCefr(CefrLevel.c2);

    expect(a1Colls.length, greaterThanOrEqualTo(100));
    expect(a2Colls.length, greaterThanOrEqualTo(100));
    expect(c2Colls.length, greaterThanOrEqualTo(30));

    final a1Speed = await MiniGamesDataset.loadSpeedVocabByCefr(CefrLevel.a1, count: 10);
    final c1Speed = await MiniGamesDataset.loadSpeedVocabByCefr(CefrLevel.c1, count: 10);

    expect(a1Speed.length, 10);
    expect(c1Speed.length, 10);
    expect((a1Speed.first['options'] as List).length, 4);

    final a1Grammar = MiniGamesDataset.getGrammarItemsByCefr(CefrLevel.a1);
    final a2Grammar = MiniGamesDataset.getGrammarItemsByCefr(CefrLevel.a2);
    expect(a1Grammar.length, greaterThanOrEqualTo(8));
    expect(a2Grammar.length, greaterThanOrEqualTo(8));
  });
}
