import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/services/audio_service.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/hybrid_dictionary_repository.dart';
import '../../models/dictionary_models.dart';
import '../../../personalization/services/learning_memory_service.dart';
import '../dictionary_screen.dart';

class QuickLookupSheet extends StatefulWidget {
  final String? initialWord;

  const QuickLookupSheet({super.key, this.initialWord});

  static Future<void> show(BuildContext context, {String? initialWord}) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickLookupSheet(initialWord: initialWord),
    );
  }

  @override
  State<QuickLookupSheet> createState() => _QuickLookupSheetState();
}

class _QuickLookupSheetState extends State<QuickLookupSheet> {
  final TextEditingController _controller = TextEditingController();
  final HybridDictionaryRepository _repo = HybridDictionaryRepository.instance;

  DictionaryDirection _direction = DictionaryDirection.auto;
  List<DictionarySuggestItem> _suggestions = const [];
  List<DictionarySuggestItem> _relatedWords = const [];
  DictionaryLookupResult? _result;
  bool _isLoading = false;
  bool _isSaving = false;
  String? _error;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    AudioService.init();
    if (widget.initialWord != null && widget.initialWord!.trim().isNotEmpty) {
      _controller.text = widget.initialWord!.trim();
      _performLookup(_controller.text);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String val) {
    _debounce?.cancel();
    if (val.trim().isEmpty) {
      setState(() {
        _suggestions = const [];
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 220), () async {
      final list = await _repo.suggest(val, direction: _direction, limit: 8);
      if (mounted) {
        setState(() => _suggestions = list);
      }
    });
  }

  Future<void> _performLookup(String word) async {
    final clean = word.trim();
    if (clean.isEmpty) return;
    HapticService.selection();
    setState(() {
      _isLoading = true;
      _error = null;
      _suggestions = const [];
      _relatedWords = const [];
    });

    final res = await _repo.lookup(clean, direction: _direction);
    final related = await _repo.findRelatedWords(clean, limit: 6);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      _result = res;
      _relatedWords = related
          .where((r) => r.headword.toLowerCase() != clean.toLowerCase())
          .toList();
      if (res == null) {
        _error = 'Hiện đang ngoại tuyến và chưa có sẵn mục từ "$clean".';
      }
    });
  }

  Future<void> _saveToNotebook() async {
    final res = _result;
    if (res == null || _isSaving) return;
    setState(() => _isSaving = true);
    final firstMeaning = res.meanings.isNotEmpty && res.meanings.first.items.isNotEmpty
        ? res.meanings.first.items.first.meaning
        : '';
    await LearningMemoryService.instance.recordStoryLookup(
      word: res.headword,
      meaningVi: (res.summary != null && res.summary!.trim().isNotEmpty)
          ? res.summary!.trim()
          : firstMeaning,
      cefr: res.cefrLevel ?? 'B1',
    );
    final ok = await _repo.saveToNotebook(res);
    if (!mounted) return;
    setState(() {
      _isSaving = false;
      if (ok) {
        _result = res.copyWith(savedInNotebook: true);
      }
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Đã lưu "${res.headword}" vào Sổ từ vựng!'
              : 'Chưa đồng bộ được "${res.headword}" lên Sổ từ vựng máy chủ. Vui lòng thử lại.',
        ),
        backgroundColor: ok ? AppColors.success : AppColors.warning,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Container(
      height: MediaQuery.of(context).size.height * 0.84,
      padding: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: Colors.grey.shade300,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(
              children: [
                const Icon(Icons.menu_book_rounded, color: AppColors.primary),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Tra từ nhanh (Anh - Việt)',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
                _buildDirectionChip(),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18),
            child: TextField(
              controller: _controller,
              onChanged: _onQueryChanged,
              onSubmitted: _performLookup,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Nhập từ tiếng Anh hoặc tiếng Việt...',
                prefixIcon: const Icon(Icons.search_rounded, color: AppColors.primary),
                suffixIcon: _controller.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () {
                          _controller.clear();
                          setState(() {
                            _suggestions = const [];
                            _result = null;
                            _error = null;
                          });
                        },
                      )
                    : null,
                filled: true,
                fillColor: Colors.white,
                contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.border),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
                : _suggestions.isNotEmpty
                    ? ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                        itemCount: _suggestions.length,
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (_, i) {
                          final item = _suggestions[i];
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                            title: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    item.headword,
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (item.ipa != null && item.ipa!.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Text(
                                    item.ipa!,
                                    style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
                                  ),
                                ],
                              ],
                            ),
                            subtitle: item.summary != null && item.summary!.isNotEmpty
                                ? Text(
                                    item.summary!,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5),
                                  )
                                : null,
                            trailing: const Icon(Icons.north_west_rounded, size: 16, color: AppColors.textSecondary),
                            onTap: () {
                              _controller.text = item.headword;
                              _performLookup(item.headword);
                            },
                          );
                        },
                      )
                    : _error != null
                        ? ListView(
                            padding: const EdgeInsets.all(20),
                            children: [
                              Container(
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: const Color(0xFFF7CCD6)),
                                ),
                                child: Column(
                                  children: [
                                    const Icon(Icons.translate_rounded, color: AppColors.primary, size: 32),
                                    const SizedBox(height: 8),
                                    Text(
                                      _error!,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w600),
                                    ),
                                    const SizedBox(height: 12),
                                    ElevatedButton.icon(
                                      onPressed: () {
                                        final q = _controller.text.trim();
                                        Navigator.pop(context);
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) => DictionaryScreen(
                                              initialTab: 1,
                                              initialTranslateText: q,
                                              autoTranslate: q.isNotEmpty,
                                            ),
                                          ),
                                        );
                                      },
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppColors.primary,
                                        foregroundColor: Colors.white,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      ),
                                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                                      label: const Text('Dịch câu & Phân tích AI ngay'),
                                    ),
                                  ],
                                ),
                              ),
                              if (_relatedWords.isNotEmpty) ...[
                                const SizedBox(height: 16),
                                const Text(
                                  '✦ Từ gợi ý liên quan trong từ điển',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.textPrimary),
                                ),
                                const SizedBox(height: 8),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 8,
                                  children: _relatedWords.map((rw) {
                                    return ActionChip(
                                      backgroundColor: Colors.white,
                                      side: const BorderSide(color: AppColors.border),
                                      label: Text(
                                        rw.summary != null && rw.summary!.isNotEmpty
                                            ? '${rw.headword} — ${rw.summary}'
                                            : rw.headword,
                                        style: const TextStyle(fontSize: 12.5),
                                      ),
                                      onPressed: () {
                                        _controller.text = rw.headword;
                                        _performLookup(rw.headword);
                                      },
                                    );
                                  }).toList(),
                                ),
                              ],
                            ],
                          )
                        : _result != null
                            ? DictionaryEntryDetailCard(
                                result: _result!,
                                isSaving: _isSaving,
                                onSaveToNotebook: _saveToNotebook,
                                onTapRelatedWord: (w) {
                                  _controller.text = w;
                                  _performLookup(w);
                                },
                              )
                            : const Center(
                                child: Text(
                                  'Gõ từ tiếng Anh hoặc tiếng Việt để tra cứu nhanh.',
                                  style: TextStyle(color: AppColors.textSecondary),
                                ),
                              ),
          ),
        ],
      ),
    );
  }

  Widget _buildDirectionChip() {
    String label = 'Tự động';
    if (_direction == DictionaryDirection.enVi) label = 'Anh ➔ Việt';
    if (_direction == DictionaryDirection.viEn) label = 'Việt ➔ Anh';
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        setState(() {
          if (_direction == DictionaryDirection.auto) {
            _direction = DictionaryDirection.enVi;
          } else if (_direction == DictionaryDirection.enVi) {
            _direction = DictionaryDirection.viEn;
          } else {
            _direction = DictionaryDirection.auto;
          }
        });
        if (_controller.text.trim().isNotEmpty) {
          _onQueryChanged(_controller.text);
        }
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFFFFE8EE),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFF7CCD6)),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: AppColors.primary,
          ),
        ),
      ),
    );
  }
}

class DictionaryEntryDetailCard extends StatelessWidget {
  final DictionaryLookupResult result;
  final bool isSaving;
  final VoidCallback onSaveToNotebook;
  final void Function(String word)? onTapRelatedWord;

  const DictionaryEntryDetailCard({
    super.key,
    required this.result,
    required this.isSaving,
    required this.onSaveToNotebook,
    this.onTapRelatedWord,
  });

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 24),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              result.headword,
                              style: const TextStyle(
                                fontSize: 24,
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            if (result.cefrLevel != null && result.cefrLevel!.isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFFEF3C7),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  result.cefrLevel!,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFFB45309),
                                  ),
                                ),
                              ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: result.isOffline
                                    ? const Color(0xFFECFDF5)
                                    : const Color(0xFFEFF6FF),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                result.isOffline ? 'Offline' : 'Online',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: result.isOffline
                                      ? AppColors.success
                                      : const Color(0xFF2563EB),
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        if ((result.phoneticUk ?? result.ipa ?? '').isNotEmpty)
                          Wrap(
                            spacing: 12,
                            children: [
                              if (result.phoneticUk != null && result.phoneticUk!.isNotEmpty)
                                Text('UK ${result.phoneticUk}',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5))
                              else if (result.ipa != null && result.ipa!.isNotEmpty)
                                Text(result.ipa!,
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5)),
                              if (result.phoneticUs != null && result.phoneticUs!.isNotEmpty)
                                Text('US ${result.phoneticUs}',
                                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 13.5)),
                            ],
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () {
                      HapticService.selection();
                      AudioService.speak(result.headword);
                    },
                    style: IconButton.styleFrom(
                      backgroundColor: const Color(0xFFFFE8EE),
                      foregroundColor: AppColors.primary,
                    ),
                    icon: const Icon(Icons.volume_up_rounded),
                  ),
                ],
              ),
              if (result.summary != null && result.summary!.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  result.summary!,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: result.savedInNotebook || isSaving ? null : onSaveToNotebook,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: result.savedInNotebook ? AppColors.success : AppColors.primary,
                    foregroundColor: Colors.white,
                    disabledBackgroundColor: result.savedInNotebook ? AppColors.success : Colors.grey.shade300,
                    disabledForegroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: Icon(
                    result.savedInNotebook ? Icons.bookmark_added_rounded : Icons.bookmark_add_outlined,
                    size: 18,
                  ),
                  label: Text(
                    isSaving
                        ? 'Đang lưu...'
                        : (result.savedInNotebook ? 'Đã có trong Sổ từ vựng' : 'Lưu vào Sổ từ vựng'),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (result.ieltsDefinitions.isNotEmpty) ...[
          const SizedBox(height: 14),
          const Text(
            '✦ Nghĩa học thuật IELTS',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          ...result.ieltsDefinitions.map(
            (def) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF7CCD6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (def.partOfSpeech.isNotEmpty)
                    Text(
                      def.partOfSpeech.toUpperCase(),
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primary,
                        letterSpacing: 0.6,
                      ),
                    ),
                  const SizedBox(height: 4),
                  Text(def.definitionVi, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14.5)),
                  if (def.definitionEn.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(def.definitionEn, style: const TextStyle(fontSize: 13, color: AppColors.textSecondary)),
                  ],
                  if (def.exampleEn.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('“${def.exampleEn}”',
                              style: const TextStyle(fontStyle: FontStyle.italic, fontSize: 13)),
                          if (def.exampleVi.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(def.exampleVi,
                                style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary)),
                          ],
                        ],
                      ),
                    ),
                  ],
                  if (def.synonyms.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        const Text('Đồng nghĩa:',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.textSecondary)),
                        ...def.synonyms.take(5).map(
                              (s) => InkWell(
                                onTap: onTapRelatedWord != null ? () => onTapRelatedWord!(s) : null,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(s, style: const TextStyle(fontSize: 12, color: AppColors.primaryDark)),
                                ),
                              ),
                            ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
        if (result.meanings.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            result.direction == 'VI_EN' ? '✦ Nghĩa Việt ➔ Anh' : '✦ Từ điển chi tiết Anh ➔ Việt',
            style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          ...result.meanings.map(
            (group) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    group.partOfSpeech,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...group.items.map(
                    (it) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('• ${it.meaning}', style: const TextStyle(fontSize: 14)),
                          ...it.examples.map(
                            (ex) => Padding(
                              padding: const EdgeInsets.only(left: 12, top: 3),
                              child: Text(
                                ex.translation.isNotEmpty ? '${ex.text} — ${ex.translation}' : ex.text,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontStyle: FontStyle.italic,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
        if (result.wordFamily.isNotEmpty) ...[
          const SizedBox(height: 8),
          const Text(
            '✦ Họ từ vựng (Word Family)',
            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w800, color: AppColors.textPrimary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: result.wordFamily.map((wf) {
              return ActionChip(
                backgroundColor: Colors.white,
                side: const BorderSide(color: AppColors.border),
                label: Text('${wf.word} (${wf.pos}): ${wf.meaningVi}', style: const TextStyle(fontSize: 12)),
                onPressed: onTapRelatedWord != null ? () => onTapRelatedWord!(wf.word) : null,
              );
            }).toList(),
          ),
        ],
        if (result.etymology != null && result.etymology!.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFDF2F8),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Nguồn gốc từ: ${result.etymology!}',
              style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
            ),
          ),
        ],
      ],
    );
  }
}
