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
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: _focusNode.hasFocus ? AppColors.primary : const Color(0xFFF3D5DE),
              width: 1.3,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withOpacity(0.06),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            children: [
              const SizedBox(width: 12),
              const Icon(Icons.search_rounded, color: AppColors.primary, size: 21),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _controller,
                  focusNode: _focusNode,
                  onChanged: _onChanged,
                  onSubmitted: _submitQuery,
                  textInputAction: TextInputAction.search,
                  style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
                  decoration: const InputDecoration(
                    hintText: 'Tra từ Anh - Việt hoặc gõ câu để dịch...',
                    hintStyle: TextStyle(fontSize: 13.5, color: AppColors.textSecondary),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              if (_controller.text.isNotEmpty)
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.textSecondary),
                  onPressed: () {
                    _controller.clear();
                    setState(() => _suggestions = const []);
                  },
                ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: InkWell(
                  borderRadius: BorderRadius.circular(11),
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
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFE8EE),
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.translate_rounded, size: 15, color: AppColors.primary),
                        SizedBox(width: 4),
                        Text(
                          'Dịch',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primary,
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
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF3D5DE)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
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
              separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF6ECF0)),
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
                        const Icon(Icons.search_rounded, size: 16, color: AppColors.textSecondary),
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
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13.5,
                                        color: AppColors.textPrimary,
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (item.ipa != null && item.ipa!.isNotEmpty) ...[
                                    const SizedBox(width: 6),
                                    Text(
                                      item.ipa!,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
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
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const Icon(Icons.north_west_rounded, size: 15, color: AppColors.primary),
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
