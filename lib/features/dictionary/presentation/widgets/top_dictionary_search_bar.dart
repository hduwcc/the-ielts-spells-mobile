import 'dart:async';
import 'package:flutter/material.dart';
import '../../../../core/services/haptic_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/hybrid_dictionary_repository.dart';
import '../../models/dictionary_models.dart';
import '../dictionary_screen.dart';
import 'quick_lookup_sheet.dart';

class TopDictionarySearchBar extends StatefulWidget {
  const TopDictionarySearchBar({super.key});

  @override
  State<TopDictionarySearchBar> createState() => _TopDictionarySearchBarState();
}

class _TopDictionarySearchBarState extends State<TopDictionarySearchBar> {
  final TextEditingController _controller = TextEditingController();
  final FocusNode _focusNode = FocusNode();
  final HybridDictionaryRepository _repo = HybridDictionaryRepository.instance;

  List<DictionarySuggestItem> _suggestions = const [];
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    setState(() {});
    _debounce?.cancel();
    final trimmed = value.trim();
    if (trimmed.isEmpty) {
      setState(() => _suggestions = const []);
      return;
    }
    if (trimmed.split(RegExp(r'\s+')).length > 3) {
      setState(() => _suggestions = const []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 180), () async {
      final list = await _repo.suggest(trimmed, limit: 6);
      if (mounted) {
        setState(() => _suggestions = list);
      }
    });
  }

  void _submitQuery(String raw) {
    final clean = raw.trim();
    HapticService.selection();
    _focusNode.unfocus();
    setState(() => _suggestions = const []);

    if (clean.isEmpty) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const DictionaryScreen()),
      );
      return;
    }

    // Câu dài (> 3 từ) -> mở thẳng tab Dịch câu và tự động dịch luôn!
    if (clean.split(RegExp(r'\s+')).length > 3) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => DictionaryScreen(
            initialTab: 1,
            initialTranslateText: clean,
            autoTranslate: true,
          ),
        ),
      );
      return;
    }

    QuickLookupSheet.show(context, initialWord: clean);
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: c.isDark ? c.surfaceRaised : c.surface,
            borderRadius: BorderRadius.circular(28),
            border: Border.all(
              color: _focusNode.hasFocus
                  ? c.primaryAction
                  : (c.isDark ? c.borderSubtle : c.border),
              width: _focusNode.hasFocus ? 1.4 : 1,
            ),
            boxShadow: c.isDark
                ? null
                : [
                    BoxShadow(
                      color: const Color(0xFF541C31).withOpacity(0.05),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: Row(
            children: [
              const SizedBox(width: 14),
              Icon(Icons.search_rounded, color: c.accentStrong, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  onChanged: _onChanged,
                  onSubmitted: _submitQuery,
                  textInputAction: TextInputAction.search,
                  style: TextStyle(fontSize: 14, color: c.textPrimary),
                  decoration: InputDecoration(
                    hintText: 'Tra từ hoặc gõ câu để dịch...',
                    hintStyle: TextStyle(fontSize: 13.5, color: c.textMuted),
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    filled: false,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (_controller.text.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, size: 18, color: c.textMuted),
                  onPressed: () {
                    _controller.clear();
                    setState(() => _suggestions = const []);
                  },
                ),
              Padding(
                padding: const EdgeInsets.only(right: 5),
                child: InkWell(
                  borderRadius: BorderRadius.circular(22),
                  onTap: () {
                    HapticService.selection();
                    _focusNode.unfocus();
                    final pendingText = _controller.text.trim();
                    setState(() => _suggestions = const []);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => DictionaryScreen(
                          initialTab: 1,
                          initialTranslateText: pendingText.isNotEmpty ? pendingText : null,
                          autoTranslate: pendingText.isNotEmpty,
                        ),
                      ),
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: c.accentSoft,
                      borderRadius: BorderRadius.circular(22),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.translate_rounded, size: 14, color: c.accentStrong),
                        const SizedBox(width: 4),
                        Text(
                          'Dịch',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: c.accentStrong,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_suggestions.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 6),
            decoration: BoxDecoration(
              color: c.surface,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.border),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(c.isDark ? 0.35 : 0.08),
                  blurRadius: 14,
                  offset: const Offset(0, 6),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              padding: EdgeInsets.zero,
              itemCount: _suggestions.length,
              separatorBuilder: (_, __) => Divider(height: 1, color: c.borderSubtle),
              itemBuilder: (_, i) {
                final item = _suggestions[i];
                return InkWell(
                  borderRadius: i == 0
                      ? const BorderRadius.vertical(top: Radius.circular(14))
                      : i == _suggestions.length - 1
                          ? const BorderRadius.vertical(bottom: Radius.circular(14))
                          : BorderRadius.zero,
                  onTap: () {
                    _controller.text = item.headword;
                    _submitQuery(item.headword);
                  },
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded, size: 16, color: c.textMuted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.headword,
                                      style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: c.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (item.ipa != null && item.ipa!.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      item.ipa!,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: c.textMuted,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              if (item.summary != null && item.summary!.isNotEmpty)
                                Text(
                                  item.summary!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: c.textMuted,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Icon(Icons.north_west_rounded, size: 15, color: c.accentStrong),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
