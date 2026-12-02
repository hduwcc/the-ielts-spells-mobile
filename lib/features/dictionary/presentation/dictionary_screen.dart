import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../data/hybrid_dictionary_repository.dart';
import '../models/dictionary_models.dart';
import 'widgets/quick_lookup_sheet.dart';

class DictionaryScreen extends StatefulWidget {
  final int initialTab;
  final String? initialWord;
  final String? initialTranslateText;
  final bool autoTranslate;

  const DictionaryScreen({
    super.key,
    this.initialTab = 0,
    this.initialWord,
    this.initialTranslateText,
    this.autoTranslate = false,
  });

  @override
  State<DictionaryScreen> createState() => _DictionaryScreenState();
}

class _DictionaryScreenState extends State<DictionaryScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final HybridDictionaryRepository _repo = HybridDictionaryRepository.instance;

  // Lookup Tab State
  final TextEditingController _wordController = TextEditingController();
  DictionaryDirection _lookupDirection = DictionaryDirection.auto;
  List<DictionarySuggestItem> _suggestions = const [];
  List<String> _recentQueries = const [];
  DictionaryLookupResult? _lookupResult;
  bool _isLookingUp = false;
  bool _isSavingWord = false;
  String? _lookupError;
  Timer? _suggestDebounce;

  // Translate Tab State
  final TextEditingController _translateController = TextEditingController();
  String _sourceLang = 'auto';
  String _targetLang = 'auto';
  bool _includeIeltsTip = true;
  bool _isTranslating = false;
  TranslationResult? _translationResult;
  String? _translateError;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this, initialIndex: widget.initialTab);
    AudioService.init();
    _loadRecent();
    if (widget.initialWord != null && widget.initialWord!.trim().isNotEmpty) {
      _wordController.text = widget.initialWord!.trim();
      _lookupWord(_wordController.text);
    }
    if (widget.initialTranslateText != null && widget.initialTranslateText!.trim().isNotEmpty) {
      _translateController.text = widget.initialTranslateText!.trim();
      if (widget.autoTranslate) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _translateSentence();
        });
      }
    }
  }

  @override
  void dispose() {
    _suggestDebounce?.cancel();
    _tabController.dispose();
    _wordController.dispose();
    _translateController.dispose();
    super.dispose();
  }

  Future<void> _loadRecent() async {
    final recent = await _repo.getRecentQueries();
    if (mounted) setState(() => _recentQueries = recent);
  }

  void _onWordInputChanged(String value) {
    _suggestDebounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _suggestions = const [];
        _lookupError = null;
      });
      return;
    }
    _suggestDebounce = Timer(const Duration(milliseconds: 200), () async {
      final list = await _repo.suggest(value, direction: _lookupDirection, limit: 10);
      if (mounted) setState(() => _suggestions = list);
    });
  }

  Future<void> _lookupWord(String word) async {
    final clean = word.trim();
    if (clean.isEmpty) return;
    HapticService.selection();
    FocusScope.of(context).unfocus();
    setState(() {
      _isLookingUp = true;
      _lookupError = null;
      _suggestions = const [];
    });

    final res = await _repo.lookup(clean, direction: _lookupDirection);
    await _loadRecent();
    if (!mounted) return;
    setState(() {
      _isLookingUp = false;
      _lookupResult = res;
      if (res == null) {
        _lookupError = 'Chưa tìm thấy "$clean". Hãy kiểm tra chính tả hoặc kết nối mạng để dùng AI tra sâu.';
      }
    });
  }

  Future<void> _saveCurrentWord() async {
    final res = _lookupResult;
    if (res == null || _isSavingWord) return;
    setState(() => _isSavingWord = true);
    final ok = await _repo.saveToNotebook(res);
    if (!mounted) return;
    setState(() {
      _isSavingWord = false;
      if (ok) _lookupResult = res.copyWith(savedInNotebook: true);
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          ok
              ? 'Đã lưu "${res.headword}" vào Sổ từ vựng!'
              : 'Không thể đồng bộ lên máy chủ (cần đăng nhập & có mạng).',
        ),
        backgroundColor: ok ? AppColors.success : AppColors.warning,
      ),
    );
  }

  Future<void> _translateSentence() async {
    final text = _translateController.text.trim();
    if (text.isEmpty || _isTranslating) return;
    HapticService.selection();
    FocusScope.of(context).unfocus();
    setState(() {
      _isTranslating = true;
      _translateError = null;
    });

    final res = await _repo.translate(
      text: text,
      sourceLang: _sourceLang,
      targetLang: _targetLang,
      includeIeltsTip: _includeIeltsTip,
    );
    if (!mounted) return;
    setState(() {
      _isTranslating = false;
      _translationResult = res;
      if (res == null) {
        _translateError =
            'Không thể dịch lúc này. Nếu đang Offline, hãy tải gói ngôn ngữ ML Kit trong phần Cài đặt Offline.';
      }
    });
  }

  void _swapTranslateLanguages() {
    HapticService.selection();
    setState(() {
      if (_sourceLang == 'auto') {
        _sourceLang = 'vi';
        _targetLang = 'en';
      } else if (_sourceLang == 'vi') {
        _sourceLang = 'en';
        _targetLang = 'vi';
      } else {
        _sourceLang = 'auto';
        _targetLang = 'auto';
      }
    });
  }

  void _openOfflineManagerModal() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _OfflinePackSheet(repo: _repo),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.canvas,
      appBar: AppBar(
        backgroundColor: c.surface,
        elevation: 0,
        title: Text(
          'Từ Điển & Dịch Nghĩa',
          style: TextStyle(
            color: c.textPrimary,
            fontWeight: FontWeight.w700,
            fontSize: 18,
          ),
        ),
        iconTheme: IconThemeData(color: c.textPrimary),
        actions: [
          TextButton.icon(
            onPressed: _openOfflineManagerModal,
            icon: Icon(Icons.cloud_download_outlined, size: 19, color: c.accentStrong),
            label: Text(
              'Offline',
              style: TextStyle(color: c.accentStrong, fontWeight: FontWeight.w700),
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          labelColor: c.accentStrong,
          unselectedLabelColor: c.textMuted,
          indicatorColor: c.accentStrong,
          indicatorWeight: 3,
          tabs: const [
            Tab(icon: Icon(Icons.menu_book_rounded, size: 18), text: 'Tra từ (Anh - Việt)'),
            Tab(icon: Icon(Icons.translate_rounded, size: 18), text: 'Dịch câu / Đoạn'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildLookupTab(),
          _buildTranslateTab(),
        ],
      ),
    );
  }

  Widget _buildLookupTab() {
    final c = AppColors.of(context);
    return Column(
      children: [
        Container(
          color: c.surface,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _wordController,
                      onChanged: _onWordInputChanged,
                      onSubmitted: _lookupWord,
                      textInputAction: TextInputAction.search,
                      style: TextStyle(color: c.textPrimary),
                      decoration: InputDecoration(
                        hintText: 'Nhập từ cần tra (VD: resilient, kiên cường)...',
                        prefixIcon: Icon(Icons.search_rounded, color: c.accentStrong),
                        suffixIcon: _wordController.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded, size: 18),
                                onPressed: () {
                                  _wordController.clear();
                                  setState(() {
                                    _suggestions = const [];
                                    _lookupResult = null;
                                    _lookupError = null;
                                  });
                                },
                              )
                            : null,
                        filled: true,
                        fillColor: c.canvas,
                        contentPadding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: c.borderCard),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: c.borderCard),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: BorderSide(color: c.accentStrong, width: 1.5),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => _lookupWord(_wordController.text),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: c.primaryAction,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(56, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Tra', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    _directionPill(DictionaryDirection.auto, 'Tự động'),
                    const SizedBox(width: 8),
                    _directionPill(DictionaryDirection.enVi, 'Anh ➔ Việt'),
                    const SizedBox(width: 8),
                    _directionPill(DictionaryDirection.viEn, 'Việt ➔ Anh'),
                  ],
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _isLookingUp
              ? Center(child: CircularProgressIndicator(color: c.accentStrong))
              : _suggestions.isNotEmpty
                  ? ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      itemCount: _suggestions.length,
                      separatorBuilder: (_, __) => Divider(height: 1, color: c.borderSoft),
                      itemBuilder: (_, i) {
                        final item = _suggestions[i];
                        return ListTile(
                          title: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item.headword,
                                  style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (item.cefrLevel != null && item.cefrLevel!.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: c.warning.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    item.cefrLevel!,
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: c.warning,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: item.summary != null && item.summary!.isNotEmpty
                              ? Text(
                                  item.summary!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: c.textMuted),
                                )
                              : null,
                          trailing: Icon(Icons.chevron_right_rounded, color: c.textSoft),
                          onTap: () {
                            _wordController.text = item.headword;
                            _lookupWord(item.headword);
                          },
                        );
                      },
                    )
                  : _lookupError != null
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              _lookupError!,
                              textAlign: TextAlign.center,
                              style: TextStyle(color: c.textMuted),
                            ),
                          ),
                        )
                      : _lookupResult != null
                          ? DictionaryEntryDetailCard(
                              result: _lookupResult!,
                              isSaving: _isSavingWord,
                              onSaveToNotebook: _saveCurrentWord,
                              onTapRelatedWord: (w) {
                                _wordController.text = w;
                                _lookupWord(w);
                              },
                            )
                          : _buildLookupEmptyState(),
        ),
      ],
    );
  }

  Widget _directionPill(DictionaryDirection dir, String label) {
    final c = AppColors.of(context);
    final selected = _lookupDirection == dir;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: c.accentSoft,
      backgroundColor: c.canvas,
      labelStyle: TextStyle(
        color: selected ? c.accentStrong : c.textMuted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 12.5,
      ),
      side: BorderSide(color: selected ? c.accentStrong : c.borderCard),
      onSelected: (_) {
        setState(() => _lookupDirection = dir);
        if (_wordController.text.trim().isNotEmpty) {
          _onWordInputChanged(_wordController.text);
        }
      },
    );
  }

  Widget _buildLookupEmptyState() {
    final c = AppColors.of(context);
    const sampleWords = ['resilient', 'ubiquitous', 'mitigate', 'giáo dục', 'phát triển'];
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        if (_recentQueries.isNotEmpty) ...[
          Text(
            'Vừa tra gần đây',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _recentQueries
                .map(
                  (w) => ActionChip(
                    label: Text(w, style: TextStyle(color: c.textPrimary)),
                    backgroundColor: c.surface,
                    side: BorderSide(color: c.borderCard),
                    onPressed: () {
                      _wordController.text = w;
                      _lookupWord(w);
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 20),
        ],
        Text(
          'Từ vựng gợi ý IELTS',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: c.textPrimary),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: sampleWords
              .map(
                (w) => ActionChip(
                  avatar: Icon(Icons.menu_book_rounded, size: 15, color: c.accentStrong),
                  label: Text(w, style: TextStyle(color: c.textPrimary)),
                  backgroundColor: c.surface,
                  side: BorderSide(color: c.borderHighlight),
                  onPressed: () {
                    _wordController.text = w;
                    _lookupWord(w);
                  },
                ),
              )
              .toList(),
        ),
      ],
    );
  }

  Widget _translateModeChip(String src, String tgt, String label) {
    final c = AppColors.of(context);
    final selected = _sourceLang == src && _targetLang == tgt;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      selectedColor: c.accentSoft,
      backgroundColor: c.canvas,
      labelStyle: TextStyle(
        color: selected ? c.accentStrong : c.textMuted,
        fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
        fontSize: 12,
      ),
      side: BorderSide(color: selected ? c.accentStrong : c.borderCard),
      onSelected: (_) {
        setState(() {
          _sourceLang = src;
          _targetLang = tgt;
        });
      },
    );
  }

  Widget _buildTranslateTab() {
    final c = AppColors.of(context);
    final srcLabel = _sourceLang == 'auto'
        ? 'Tự động nhận diện'
        : (_sourceLang == 'en' ? 'Tiếng Anh (English)' : 'Tiếng Việt');
    final tgtLabel = _targetLang == 'auto'
        ? 'Anh - Việt'
        : (_targetLang == 'vi' ? 'Tiếng Việt' : 'Tiếng Anh (English)');

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: c.borderCard),
          ),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      srcLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.textPrimary),
                    ),
                  ),
                  IconButton(
                    onPressed: _swapTranslateLanguages,
                    style: IconButton.styleFrom(
                      backgroundColor: c.accentSoft,
                      foregroundColor: c.accentStrong,
                    ),
                    icon: const Icon(Icons.swap_horiz_rounded),
                  ),
                  Expanded(
                    child: Text(
                      tgtLabel,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5, color: c.textPrimary),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  _translateModeChip('auto', 'auto', 'Tự động'),
                  _translateModeChip('en', 'vi', 'Anh ➔ Việt'),
                  _translateModeChip('vi', 'en', 'Việt ➔ Anh'),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: c.borderCard),
          ),
          child: Column(
            children: [
              TextField(
                controller: _translateController,
                maxLines: 5,
                minLines: 3,
                style: TextStyle(color: c.textPrimary),
                decoration: InputDecoration(
                  hintText: 'Nhập câu hoặc đoạn văn cần dịch...',
                  hintStyle: TextStyle(color: c.textSoft),
                  border: InputBorder.none,
                ),
              ),
              Divider(height: 16, color: c.borderSoft),
              Row(
                children: [
                  Expanded(
                    child: CheckboxListTile(
                      value: _includeIeltsTip,
                      onChanged: (v) => setState(() => _includeIeltsTip = v ?? true),
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeColor: c.primaryAction,
                      title: Text(
                        'Gợi ý sắc thái & từ vựng IELTS (Online AI)',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: c.textPrimary),
                      ),
                    ),
                  ),
                ],
              ),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: _isTranslating ? null : _translateSentence,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primaryAction,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 48),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: _isTranslating
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Icon(Icons.translate_rounded),
                  label: Text(
                    _isTranslating ? 'Đang dịch...' : 'Dịch Ngay',
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_translateError != null) ...[
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: c.error.withValues(alpha: 0.3)),
            ),
            child: Text(_translateError!, style: TextStyle(color: c.error, fontSize: 13)),
          ),
        ],
        if (_translationResult != null) ...[
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: c.borderHighlight),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: (_translationResult!.isOffline ? c.success : c.info).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _translationResult!.isOffline
                            ? 'Offline (${_translationResult!.provider})'
                            : 'Online (${_translationResult!.provider})',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _translationResult!.isOffline ? c.success : c.info,
                        ),
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      icon: Icon(Icons.volume_up_rounded, size: 20, color: c.accentStrong),
                      onPressed: () => AudioService.speak(_translationResult!.translatedText),
                    ),
                    IconButton(
                      icon: Icon(Icons.copy_rounded, size: 19, color: c.textMuted),
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: _translationResult!.translatedText));
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(content: Text('Đã sao chép bản dịch')),
                        );
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SelectableText(
                  _translationResult!.translatedText,
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: c.textPrimary,
                    height: 1.45,
                  ),
                ),
                if (_translationResult!.ieltsTip != null &&
                    _translationResult!.ieltsTip!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: c.accentSoft.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.lightbulb_rounded, color: c.accentStrong, size: 18),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _translationResult!.ieltsTip!,
                            style: TextStyle(fontSize: 13, color: c.textPrimary, height: 1.4),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_translationResult!.keyVocabulary.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    'Từ khóa nổi bật (chạm để tra):',
                    style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: c.textMuted),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _translationResult!.keyVocabulary.map((kv) {
                      return ActionChip(
                        backgroundColor: c.canvas,
                        side: BorderSide(color: c.borderCard),
                        label: Text(
                          '${kv.term} (${kv.partOfSpeech}): ${kv.meaning}',
                          style: TextStyle(fontSize: 12, color: c.textPrimary),
                        ),
                        onPressed: () {
                          _wordController.text = kv.term;
                          _tabController.animateTo(0);
                          _lookupWord(kv.term);
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _OfflinePackSheet extends StatefulWidget {
  final HybridDictionaryRepository repo;

  const _OfflinePackSheet({required this.repo});

  @override
  State<_OfflinePackSheet> createState() => _OfflinePackSheetState();
}

class _OfflinePackSheetState extends State<_OfflinePackSheet> {
  Map<String, dynamic>? _status;
  bool _downloadingSqlite = false;
  double _sqliteProgress = 0;
  bool _downloadingMlKit = false;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final s = await widget.repo.getOfflineStatus();
    if (mounted) setState(() => _status = s);
  }

  Future<void> _downloadSqlite() async {
    setState(() {
      _downloadingSqlite = true;
      _sqliteProgress = 0;
    });
    final ok = await widget.repo.downloadOfflineSqliteBundle(
      onProgress: (received, total) {
        if (mounted && total > 0) {
          setState(() => _sqliteProgress = received / total);
        }
      },
    );
    await _refresh();
    if (!mounted) return;
    setState(() => _downloadingSqlite = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã tải xong gói từ điển SQLite Offline!' : 'Không thể tải gói SQLite từ máy chủ.'),
        backgroundColor: ok ? AppColors.success : AppColors.warning,
      ),
    );
  }

  Future<void> _downloadMlKit() async {
    setState(() => _downloadingMlKit = true);
    final ok = await widget.repo.downloadOfflineMlKitModels();
    await _refresh();
    if (!mounted) return;
    setState(() => _downloadingMlKit = false);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(ok ? 'Đã tải xong gói dịch Anh - Việt ML Kit!' : 'Tải model ML Kit thất bại.'),
        backgroundColor: ok ? AppColors.success : AppColors.warning,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final s = _status;
    final supportsNative = s?['supportsNativeOffline'] == true;
    final sqliteInstalled = s?['sqliteInstalled'] == true;
    final sqliteCount = (s?['sqliteCount'] as num?)?.toInt() ?? 0;
    final mlkitReady = s?['mlkitReady'] == true;
    final coreCount = (s?['coreCount'] as num?)?.toInt() ?? 0;

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 14, 20, 28),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 42,
              height: 4,
              decoration: BoxDecoration(color: c.borderSoft, borderRadius: BorderRadius.circular(4)),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Quản lý Dữ liệu Từ điển & Dịch Offline',
            style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700, color: c.textPrimary),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: c.success.withValues(alpha: 0.14),
              child: Icon(Icons.bolt_rounded, color: c.success),
            ),
            title: Text('Từ điển cốt lõi IELTS (Tích hợp sẵn)',
                style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text('$coreCount từ trọng tâm hoạt động mọi lúc (kể cả trên Web)',
                style: TextStyle(color: c.textMuted)),
            trailing: Icon(Icons.check_circle_rounded, color: c.success),
          ),
          Divider(color: c.borderSoft),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: c.accentSoft,
              child: Icon(Icons.storage_rounded, color: c.accentStrong),
            ),
            title: Text('Kho từ điển đầy đủ SQLite (~128.000 từ)',
                style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text(
              !supportsNative
                  ? 'Chỉ hỗ trợ lưu file SQLite trên Android/iOS (Web gọi API + Core).'
                  : (sqliteInstalled
                      ? 'Đã cài đặt ($sqliteCount mục từ Anh - Việt)'
                      : 'Tải 1 lần (~55 MB) để tra hơn 128.000 từ khi mất mạng'),
              style: TextStyle(color: c.textMuted),
            ),
            trailing: !supportsNative
                ? null
                : sqliteInstalled
                    ? Icon(Icons.check_circle_rounded, color: c.success)
                    : ElevatedButton(
                        onPressed: _downloadingSqlite ? null : _downloadSqlite,
                        style: ElevatedButton.styleFrom(backgroundColor: c.primaryAction, foregroundColor: Colors.white),
                        child: Text(_downloadingSqlite
                            ? '${(_sqliteProgress * 100).toStringAsFixed(0)}%'
                            : 'Tải về'),
                      ),
          ),
          Divider(color: c.borderSoft),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: CircleAvatar(
              backgroundColor: c.info.withValues(alpha: 0.14),
              child: Icon(Icons.translate_rounded, color: c.info),
            ),
            title: Text('Gói dịch câu Offline (Google ML Kit)',
                style: TextStyle(fontWeight: FontWeight.w700, color: c.textPrimary)),
            subtitle: Text(
              !supportsNative
                  ? 'Chỉ hỗ trợ trên app Android/iOS (trên Web dùng server online).'
                  : (mlkitReady ? 'Đã sẵn sàng dịch Anh - Việt không cần mạng' : 'Tải 1 lần (~30 MB) để dịch câu khi mất mạng'),
              style: TextStyle(color: c.textMuted),
            ),
            trailing: !supportsNative
                ? null
                : mlkitReady
                    ? Icon(Icons.check_circle_rounded, color: c.success)
                    : ElevatedButton(
                        onPressed: _downloadingMlKit ? null : _downloadMlKit,
                        style: ElevatedButton.styleFrom(backgroundColor: c.info, foregroundColor: Colors.white),
                        child: Text(_downloadingMlKit ? 'Đang tải...' : 'Tải gói'),
                      ),
          ),
        ],
      ),
    );
  }
}
