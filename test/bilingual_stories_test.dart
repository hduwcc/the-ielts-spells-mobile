import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:the_ielts_spells_mobile/features/bilingual_stories/data/bilingual_story_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('BilingualStoryRepository loads CEFR bilingual stories with EN/VI pairs', () async {
    SharedPreferences.setMockInitialValues({});
    final repo = BilingualStoryRepository.instance;
    final stories = await repo.loadStories();

    expect(stories.length, greaterThanOrEqualTo(40));
    final cefrLevels = stories.map((s) => s.cefr).toSet();
    expect(cefrLevels, containsAll(['A1', 'A2', 'B1', 'B2', 'C1', 'C2']));

    for (final story in stories.take(15)) {
      expect(story.titleEn.trim(), isNotEmpty);
      expect(story.titleVi.trim(), isNotEmpty);
      expect(story.sentences, isNotEmpty);
      expect(story.sentences.first.en.trim(), isNotEmpty);
      expect(story.sentences.first.vi.trim(), isNotEmpty);
    }

    final firstId = stories.first.id;
    expect(await repo.toggleBookmark(firstId), isTrue);
    expect(await repo.getBookmarkedIds(), contains(firstId));
    expect(await repo.toggleBookmark(firstId), isFalse);

    expect(await repo.markCompleted(firstId), isTrue);
    expect(await repo.markCompleted(firstId), isFalse);
    expect(await repo.getCompletedIds(), contains(firstId));
  });
}
