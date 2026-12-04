import 'dart:math';
import 'package:flutter/material.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../models/vocab_card_model.dart';

class Flashcard3DFlipWidget extends StatefulWidget {
  final VocabCardModel card;
  final bool isFlipped;
  final VoidCallback onFlip;

  const Flashcard3DFlipWidget({
    super.key,
    required this.card,
    required this.isFlipped,
    required this.onFlip,
  });

  @override
  State<Flashcard3DFlipWidget> createState() => _Flashcard3DFlipWidgetState();
}

class _Flashcard3DFlipWidgetState extends State<Flashcard3DFlipWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _animController;
  late Animation<double> _animation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 400),
    );
    _animation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeInOutCubic),
    );

    if (widget.isFlipped) {
      _animController.value = 1.0;
    }
  }

  @override
  void didUpdateWidget(covariant Flashcard3DFlipWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isFlipped != oldWidget.isFlipped) {
      if (widget.isFlipped) {
        _animController.forward();
      } else {
        _animController.reverse();
      }
    }
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticService.selection();
        widget.onFlip();
      },
      child: AnimatedBuilder(
        animation: _animation,
        builder: (context, child) {
          final double angle = _animation.value * pi;
          final bool isUnder = angle > (pi / 2);

          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.0015) // 3D perspective
              ..rotateY(angle),
            child: isUnder
                ? Transform(
                    alignment: Alignment.center,
                    transform: Matrix4.identity()..rotateY(pi),
                    child: _buildBackCard(),
                  )
                : _buildFrontCard(),
          );
        },
      ),
    );
  }

  Widget _buildFrontCard() {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      height: 380,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: c.borderCard, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: c.isDark ? 0.35 : 0.06),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _buildBandBadge(c, widget.card.targetBand),
              _buildErrorSourceBadge(c, widget.card.errorSource),
            ],
          ),
          const Spacer(),
          Center(
            child: Column(
              children: [
                Text(
                  widget.card.word,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w700,
                    color: c.textPrimary,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  '${widget.card.phonetic} • (${widget.card.pos})',
                  style: TextStyle(
                    fontSize: 16,
                    color: c.accentStrong,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.touch_app_outlined, size: 16, color: c.textSoft),
                const SizedBox(width: 6),
                Text(
                  'Chạm để lật mặt sau',
                  style: TextStyle(fontSize: 13, color: c.textSoft),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBackCard() {
    final c = AppColors.of(context);
    return Container(
      width: double.infinity,
      height: 380,
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        color: c.surfaceAlt,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: c.borderHighlight, width: 1.5),
        boxShadow: [
          BoxShadow(
            color: c.accentStrong.withValues(alpha: c.isDark ? 0.16 : 0.08),
            blurRadius: 22,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                widget.card.word,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: c.accentStrong,
                ),
              ),
              _buildSrsStageBadge(c, widget.card.srsStage),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            widget.card.meaningVi,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: c.textPrimary,
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: c.canvas,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: c.borderCard),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Ngữ cảnh IELTS Band 7.0+:',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: c.gold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  widget.card.exampleEn,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontStyle: FontStyle.italic,
                    color: c.textPrimary,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  widget.card.exampleVi,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: c.textMuted,
                  ),
                ),
              ],
            ),
          ),
          if (widget.card.synonyms.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Từ đồng nghĩa:',
              style: TextStyle(fontSize: 12, color: c.textMuted),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: widget.card.synonyms.map((s) {
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.surface,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: c.borderCard),
                  ),
                  child: Text(
                    s,
                    style: TextStyle(fontSize: 12, color: c.textPrimary),
                  ),
                );
              }).toList(),
            ),
          ],
          const Spacer(),
          Center(
            child: Text(
              'Đánh giá mức độ nhớ của bạn ở bên dưới:',
              style: TextStyle(fontSize: 12, color: c.textSoft),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBandBadge(AppSemanticColors c, String band) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: c.accentSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: c.borderHighlight),
      ),
      child: Text(
        'Band $band+',
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: c.accentStrong,
        ),
      ),
    );
  }

  Widget _buildErrorSourceBadge(AppSemanticColors c, ErrorSource source) {
    if (source == ErrorSource.none) return const SizedBox();

    String label = 'Lỗi từ Web';
    Color color = c.warning;
    if (source == ErrorSource.webReading) {
      label = 'Lỗi Reading';
    } else if (source == ErrorSource.webWriting) {
      label = 'Lỗi Writing AI';
      color = c.accentStrong;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.sync_problem_rounded, color: color, size: 14),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
    );
  }

  Widget _buildSrsStageBadge(AppSemanticColors c, SrsStage stage) {
    String label = 'Mới học';
    Color color = c.textSoft;

    switch (stage) {
      case SrsStage.newWord:
        label = 'MỚI HỌC';
        color = c.textMuted;
        break;
      case SrsStage.learning:
        label = 'ĐANG ÔN';
        color = c.warning;
        break;
      case SrsStage.reviewing:
        label = 'GẦN NHỚ';
        color = c.info;
        break;
      case SrsStage.mastered:
        label = 'ĐÃ THUỘC';
        color = c.success;
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
      ),
    );
  }
}
