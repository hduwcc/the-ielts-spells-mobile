import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../models/vocab_card_model.dart';

class SmartFilterBar extends StatelessWidget {
  final SrsStage? selectedStage;
  final String? selectedBand;
  final bool filterErrorOnly;
  final ValueChanged<SrsStage?> onStageChanged;
  final ValueChanged<String?> onBandChanged;
  final ValueChanged<bool> onErrorFilterToggled;

  const SmartFilterBar({
    super.key,
    required this.selectedStage,
    required this.selectedBand,
    required this.filterErrorOnly,
    required this.onStageChanged,
    required this.onBandChanged,
    required this.onErrorFilterToggled,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          FilterChip(
            selected: filterErrorOnly,
            avatar: Icon(
              Icons.sync_problem_rounded,
              size: 16,
              color: filterErrorOnly ? Colors.white : c.warning,
            ),
            label: const Text('Lỗi từ Web'),
            selectedColor: c.warning,
            backgroundColor: c.surface,
            labelStyle: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: filterErrorOnly ? Colors.white : c.textPrimary,
            ),
            side: BorderSide(
              color: filterErrorOnly ? c.warning : c.borderCard,
            ),
            onSelected: (val) {
              HapticService.selection();
              onErrorFilterToggled(val);
            },
          ),
          const SizedBox(width: 8),
          _buildStageChip(c, null, 'Tất cả trạng thái'),
          const SizedBox(width: 6),
          _buildStageChip(c, SrsStage.newWord, 'Mới học'),
          const SizedBox(width: 6),
          _buildStageChip(c, SrsStage.learning, 'Đang ôn'),
          const SizedBox(width: 6),
          _buildStageChip(c, SrsStage.reviewing, 'Gần nhớ'),
          const SizedBox(width: 6),
          _buildStageChip(c, SrsStage.mastered, 'Đã thuộc'),
          const SizedBox(width: 8),
          _buildBandChip(c, null, 'Mọi Band'),
          const SizedBox(width: 6),
          _buildBandChip(c, '6.5', 'Band 6.5'),
          const SizedBox(width: 6),
          _buildBandChip(c, '7.5', 'Band 7.5+'),
        ],
      ),
    );
  }

  Widget _buildStageChip(AppSemanticColors c, SrsStage? stage, String label) {
    final isSelected = selectedStage == stage;
    return ChoiceChip(
      selected: isSelected,
      label: Text(label),
      selectedColor: c.primaryAction,
      backgroundColor: c.surface,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.normal,
        color: isSelected ? Colors.white : c.textMuted,
      ),
      side: BorderSide(color: isSelected ? c.primaryAction : c.borderCard),
      onSelected: (_) {
        HapticService.selection();
        onStageChanged(stage);
      },
    );
  }

  Widget _buildBandChip(AppSemanticColors c, String? band, String label) {
    final isSelected = selectedBand == band;
    return ChoiceChip(
      selected: isSelected,
      label: Text(label),
      selectedColor: c.accentStrong,
      backgroundColor: c.surface,
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.normal,
        color: isSelected ? Colors.white : c.textMuted,
      ),
      side: BorderSide(color: isSelected ? c.accentStrong : c.borderCard),
      onSelected: (_) {
        HapticService.selection();
        onBandChanged(band);
      },
    );
  }
}
