import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/mode_help_sheet.dart';
import '../../personalization/models/personalization_models.dart';
import '../../personalization/presentation/widgets/spellie_mascot_widget.dart';
import '../../personalization/services/learner_profile_service.dart';
import '../services/economy_service.dart';

class SpellsShopScreen extends StatefulWidget {
  const SpellsShopScreen({super.key});

  @override
  State<SpellsShopScreen> createState() => _SpellsShopScreenState();
}

class _SpellsShopScreenState extends State<SpellsShopScreen> {
  String? _previewSkin;
  String? _previewTitle;
  String _selectedTab = 'ALL'; // ALL | UTILITY | SKIN | TITLE
  bool _isBusy = false;
  bool _isLoading = true;
  final _scrollController = ScrollController();
  MascotKind? _previewKind;
  int _poseIndex = 0;

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _loadWallet();
  }

  Future<void> _loadWallet() async {
    try {
      await EconomyService.instance.loadWallet();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Chưa tải được cửa hàng. Vui lòng thử lại.')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _buyOrEquip(ShopItem item, EconomyWallet wallet) async {
    if (_isBusy || _isLoading) return;
    setState(() => _isBusy = true);
    HapticService.selection();

    try {
      final cleanTitle = item.name.replaceFirst('Danh hiệu: ', '');
      final isOwned = !item.consumable && wallet.ownedItems.contains(item.id);
      if (isOwned) {
        final isCurrentlyEquipped = (item.category == 'SKIN' &&
                wallet.equippedSkin == item.id) ||
            (item.category == 'TITLE' && wallet.equippedTitle == cleanTitle);
        final targetEquipId = isCurrentlyEquipped
            ? (item.category == 'TITLE' ? 'NONE_TITLE' : 'NONE')
            : item.id;
        final ok = await EconomyService.instance.equipItem(targetEquipId);
        if (!ok) {
          throw StateError(
              'Không thể lưu trang bị. Hãy kiểm tra kết nối rồi thử lại.');
        }
        if (mounted && item.category == 'SKIN') {
          setState(() {
            _previewSkin = isCurrentlyEquipped ? '' : item.id;
          });
        }
        if (mounted && item.category == 'TITLE') {
          setState(() => _previewTitle = isCurrentlyEquipped ? '' : cleanTitle);
        }
        if (mounted) {
          final c = AppColors.of(context);
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                isCurrentlyEquipped
                    ? 'Đã tháo ${item.name}'
                    : 'Đã trang bị ${item.name}',
              ),
              backgroundColor: c.primaryAction,
            ),
          );
        }
      } else {
        final err = await EconomyService.instance.buyItem(item);
        if (mounted) {
          final c = AppColors.of(context);
          if (err != null) {
            AudioService.playError();
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(err), backgroundColor: c.error),
            );
          } else {
            AudioService.playLevelUp();
            if (item.category == 'SKIN') {
              setState(() {
                _previewSkin = item.id;
              });
            } else if (item.category == 'TITLE') {
              setState(() => _previewTitle = cleanTitle);
            }
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Đã mua thành công ${item.name}'),
                backgroundColor: c.success,
              ),
            );
          }
        }
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content:
              Text('Chưa lưu được thay đổi. Kiểm tra kết nối rồi thử lại.'),
        ));
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Color _rarityColor(AppSemanticColors c, String rarity) {
    switch (rarity.toUpperCase()) {
      case 'LEGENDARY':
        return const Color(0xFFD97706);
      case 'EPIC':
        return const Color(0xFF7C3AED);
      case 'RARE':
        return const Color(0xFF0284C7);
      default:
        return c.textMuted;
    }
  }

  String _rarityLabel(String rarity) {
    switch (rarity.toUpperCase()) {
      case 'LEGENDARY':
        return 'Sử thi';
      case 'EPIC':
        return 'Cực hiếm';
      case 'RARE':
        return 'Hiếm';
      default:
        return 'Cơ bản';
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<LearnerProfile>(
      valueListenable: LearnerProfileService.instance.profileNotifier,
      builder: (context, profile, _) {
        final mentor = profile.mentor;
        return ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            final utilities =
                wallet.catalog.where((e) => e.category == 'UTILITY').toList();
            final skins =
                wallet.catalog.where((e) => e.category == 'SKIN').toList();
            final titles =
                wallet.catalog.where((e) => e.category == 'TITLE').toList();

            final displayedTitle = _previewTitle ?? wallet.equippedTitle;
            final c = AppColors.of(context);
            return Scaffold(
              backgroundColor: c.canvas,
              appBar: AppBar(
                backgroundColor: c.surface,
                foregroundColor: c.textPrimary,
                title: const Text('Cửa hàng',
                    style: TextStyle(fontWeight: FontWeight.w800)),
                actions: [
                  IconButton(
                    tooltip: 'Hướng dẫn cách dùng vật phẩm',
                    icon: const Icon(Icons.help_outline_rounded),
                    onPressed: () => ModeHelpSheet.show(
                      context,
                      title: 'Hướng dẫn Vật phẩm Cửa Hàng',
                      subtitle: 'Cách kích hoạt và sử dụng từng loại vật phẩm',
                      sections: const [
                        ModeHelpSection(
                          emoji: '🛡️',
                          title: 'Khiên Đóng Băng (50 💎)',
                          body:
                              'Tự động kích hoạt khi bạn mở app hoặc học lại sau ngày lỡ nghỉ: cứ 1 ngày nghỉ sẽ tự trừ 1 khiên để bảo toàn chuỗi Streak (dự trữ tối đa 3 khiên).',
                        ),
                        ModeHelpSection(
                          emoji: '⚜️',
                          title: 'Khiên Bảo Vệ Rank PvP (45 💎)',
                          body:
                              'Tự động giữ nguyên điểm RP nếu bạn không may thua 1 trận Đấu trường Xếp hạng 1v1 (không áp dụng khi tự đầu hàng/thoát trận). Dự trữ tối đa 5 khiên.',
                        ),
                        ModeHelpSection(
                          emoji: '⚡',
                          title:
                              'Tinh Thể x2 XP (35 💎) & x2 Kim Cương (40 💎)',
                          body:
                              'Hiệu lực ngay sau khi mua (x2 Kim cương 15 phút; x2 XP 30 phút, mua thêm sẽ cộng dồn thời gian). Dùng để tăng tốc độ thăng cấp và cày thưởng.',
                        ),
                        ModeHelpSection(
                          emoji: '🔍',
                          title: 'Gói 3 Gợi Ý 50/50 (30 💎)',
                          body:
                              'Bấm nút "🔍 50/50" ngay trong Đấu Trường PvP 1v1, Speed Vocab hoặc Grammar Detective để loại bỏ 2 đáp án sai.',
                        ),
                        ModeHelpSection(
                          emoji: '🎓',
                          title: 'Trang phục & Danh hiệu',
                          body:
                              'Mua 1 lần sở hữu vĩnh viễn. Chạm vào thẻ Trang phục hoặc Danh hiệu để xem thử trực tiếp trên linh vật bên trên, bấm Trang bị để dùng.',
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin:
                        const EdgeInsets.only(right: 14, top: 10, bottom: 10),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: c.infoSoft,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: c.info.withOpacity(0.4)),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.diamond_rounded, size: 15, color: c.info),
                        const SizedBox(width: 4),
                        Text(
                          '${wallet.gems}',
                          style: TextStyle(
                            fontWeight: FontWeight.w800,
                            color: c.isDark
                                ? const Color(0xFF93C5FD)
                                : const Color(0xFF1D4ED8),
                            fontSize: 13.5,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              body: ListView(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  SizedBox(
                    height: 3,
                    child: _isLoading || _isBusy
                        ? const LinearProgressIndicator(minHeight: 3)
                        : null,
                  ),
                  const SizedBox(height: 12),
                  _buildWardrobeStage(c, wallet, profile.mascotKind, skins),
                  if (displayedTitle != null && displayedTitle.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Center(child: _miniBadge(c, displayedTitle)),
                    ),
                  const SizedBox(height: 14),
                  // Category Filter Tabs
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _tabChip(c, mentor, 'ALL',
                            'Tất cả (${wallet.catalog.length})'),
                        const SizedBox(width: 8),
                        _tabChip(c, mentor, 'UTILITY',
                            'Hỗ trợ (${utilities.length})'),
                        const SizedBox(width: 8),
                        _tabChip(
                            c, mentor, 'SKIN', 'Trang phục (${skins.length})'),
                        const SizedBox(width: 8),
                        _tabChip(
                            c, mentor, 'TITLE', 'Danh hiệu (${titles.length})'),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  if (_selectedTab == 'ALL' || _selectedTab == 'SKIN') ...[
                    Text(
                      'Trang phục & Phụ kiện Linh vật',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Chạm vào thẻ trang phục để xem thử trực tiếp trên linh vật bên trên.',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    const SizedBox(height: 10),
                    _buildOutfitGrid(c, skins, wallet),
                    const SizedBox(height: 16),
                  ],

                  if (_selectedTab == 'ALL' || _selectedTab == 'TITLE') ...[
                    Text(
                      'Danh hiệu Vinh danh',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Hiển thị nổi bật dưới tên bạn ở Bạn bè, Đấu trường 1v1 & Bảng xếp hạng.',
                      style: TextStyle(fontSize: 12, color: c.textMuted),
                    ),
                    const SizedBox(height: 10),
                    ...titles
                        .map((item) => _buildItemTile(c, item, wallet, mentor)),
                  ],
                  if (_selectedTab == 'ALL' || _selectedTab == 'UTILITY') ...[
                    Text(
                      'Vật phẩm Hỗ trợ Học & Thi đấu',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: c.textPrimary),
                    ),
                    const SizedBox(height: 10),
                    ...utilities
                        .map((item) => _buildItemTile(c, item, wallet, mentor)),
                    const SizedBox(height: 16),
                  ],
                ],
              ),
            );
          },
        );
      },
    );
  }

  void _tryOutfit(String id) {
    HapticService.selection();
    setState(() {
      _previewSkin = id;
    });
    if (_scrollController.hasClients) {
      if (MediaQuery.disableAnimationsOf(context)) {
        _scrollController.jumpTo(0);
      } else {
        _scrollController.animateTo(0,
            duration: const Duration(milliseconds: 300), curve: Curves.easeOut);
      }
    }
  }

  Widget _buildWardrobeStage(AppSemanticColors c, EconomyWallet wallet,
      MascotKind defaultKind, List<ShopItem> skins) {
    final selectedKind = _previewKind ?? defaultKind;
    final previewSkin = _previewSkin ?? wallet.equippedSkin;
    final confirmed = previewSkin == wallet.equippedSkin;
    const poseNames = [
      'Thư giãn',
      'Chào bạn',
      'Suy nghĩ',
      'Giảng bài',
      'Đọc sách',
      'Viết bài',
      'Luyện nghe',
      'Cổ vũ',
      'Ăn mừng'
    ];
    final previewItem =
        skins.where((item) => item.id == previewSkin).firstOrNull;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: c.isDark ? c.surface : const Color(0xFFFFF0F5),
        borderRadius: BorderRadius.circular(24),
        border:
            Border.all(color: c.isDark ? c.border : const Color(0xFFE8CEDC)),
      ),
      child: Column(children: [
        Row(children: [
          Icon(Icons.checkroom_rounded, color: c.textPrimary, size: 22),
          const SizedBox(width: 8),
          Expanded(
              child: Text('Phòng thử đồ',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: c.textPrimary))),
          TextButton(
              onPressed: () => _tryOutfit(''), child: const Text('Đồ gốc')),
        ]),
        LayoutBuilder(builder: (context, constraints) {
          final size = (constraints.maxWidth / 2 - 14).clamp(80.0, 188.0);
          return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            for (final kind in [MascotKind.owl, MascotKind.dragon])
              Expanded(
                  child: Column(children: [
                Semantics(
                  label: '${kind.displayName}, ${poseNames[_poseIndex]}',
                  image: true,
                  child: SpellieMascotWidget(
                      kind: kind,
                      pose: kind == selectedKind
                          ? MascotAssets.wardrobePoses[_poseIndex]
                          : MascotPose.idle,
                      size: size,
                      equippedSkinOverride: previewSkin,
                      animateFloat: false),
                ),
                ChoiceChip(
                    label: Text(kind.displayName),
                    selected: selectedKind == kind,
                    onSelected: (_) => setState(() => _previewKind = kind)),
              ])),
          ]);
        }),
        const SizedBox(height: 6),
        Row(children: [
          IconButton(
              tooltip: 'Tư thế trước',
              onPressed: () =>
                  setState(() => _poseIndex = (_poseIndex + 8) % 9),
              icon: const Icon(Icons.chevron_left_rounded)),
          Expanded(
              child: Text('${poseNames[_poseIndex]} · ${_poseIndex + 1}/9',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: c.textPrimary))),
          IconButton(
              tooltip: 'Tư thế tiếp theo',
              onPressed: () =>
                  setState(() => _poseIndex = (_poseIndex + 1) % 9),
              icon: const Icon(Icons.chevron_right_rounded)),
        ]),
        Text(previewItem?.name ?? 'Bộ đồ của ${selectedKind.displayName}',
            textAlign: TextAlign.center,
            style:
                TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
        const SizedBox(height: 4),
        Text(confirmed ? 'Đang trang bị' : 'Đang thử · chưa thay đổi trang bị',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textMuted)),
        const SizedBox(height: 12),
        SizedBox(
            height: 64,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: skins.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = skins[index];
                return Tooltip(
                    message: 'Thử ${item.name}',
                    child: Semantics(
                      button: true,
                      selected: previewSkin == item.id,
                      label: 'Thử ${item.name}',
                      child: InkWell(
                        onTap: () => _tryOutfit(item.id),
                        borderRadius: BorderRadius.circular(16),
                        child: Container(
                            width: 64,
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                                color: c.surface,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                    width: previewSkin == item.id ? 2 : 1,
                                    color: previewSkin == item.id
                                        ? c.primaryAction
                                        : c.border)),
                            child: _itemImage(item, 52)),
                      ),
                    ));
              },
            )),
        const SizedBox(height: 10),
        Text('Mỗi lần trang bị một món cho Spellie và Ignis.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12, color: c.textMuted)),
      ]),
    );
  }

  Widget _itemImage(ShopItem item, double size) => Image.asset(
        item.resolvedImageAsset!,
        width: size,
        height: size,
        fit: BoxFit.contain,
        cacheWidth: (size * 2).round(),
        errorBuilder: (_, __, ___) =>
            Icon(Icons.checkroom_rounded, size: size / 2),
      );

  Widget _buildOutfitGrid(
      AppSemanticColors c, List<ShopItem> items, EconomyWallet wallet) {
    return LayoutBuilder(builder: (context, constraints) {
      final columns = constraints.maxWidth >= 328 &&
              MediaQuery.textScalerOf(context).scale(14) <= 18.2
          ? 2
          : 1;
      final width = (constraints.maxWidth - (columns - 1) * 12) / columns;
      return Wrap(spacing: 12, runSpacing: 12, children: [
        for (final item in items)
          SizedBox(width: width, child: _buildOutfitCard(c, item, wallet)),
      ]);
    });
  }

  Widget _buildOutfitCard(
      AppSemanticColors c, ShopItem item, EconomyWallet wallet) {
    final owned = wallet.ownedItems.contains(item.id);
    final equipped = wallet.equippedSkin == item.id;
    final affordable = wallet.gems >= item.priceGems;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
              color: equipped ? c.primaryAction : c.border,
              width: equipped ? 2 : 1)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Center(child: _itemImage(item, 88)),
        const SizedBox(height: 8),
        Text(item.name,
            style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 15,
                color: c.textPrimary)),
        const SizedBox(height: 4),
        Text(_rarityLabel(item.rarity),
            style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: _rarityColor(c, item.rarity))),
        const SizedBox(height: 6),
        Text(item.description,
            style: TextStyle(fontSize: 12, color: c.textMuted, height: 1.4)),
        const SizedBox(height: 8),
        Text(
            owned
                ? (equipped ? 'Đang trang bị' : 'Đã sở hữu')
                : '💎 ${item.priceGems}',
            style:
                TextStyle(fontWeight: FontWeight.w800, color: c.textPrimary)),
        if (!owned && !affordable)
          Text('Thiếu ${item.priceGems - wallet.gems} kim cương',
              style: TextStyle(fontSize: 12, color: c.textMuted)),
        TextButton(
            onPressed: () => _tryOutfit(item.id),
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            child: const Text('Thử đồ')),
        FilledButton(
          onPressed: _isBusy || _isLoading || (!owned && !affordable)
              ? null
              : () => _buyOrEquip(item, wallet),
          style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
          child: Text(
              owned ? (equipped ? 'Tháo ra' : 'Trang bị') : 'Đổi kim cương'),
        ),
      ]),
    );
  }

  Widget _tabChip(
      AppSemanticColors c, ActiveCompanion mentor, String key, String label) {
    final selected = _selectedTab == key;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w700,
          color: selected ? Colors.white : c.textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: mentor.accentColor,
      backgroundColor: c.surface,
      side: BorderSide(color: selected ? mentor.accentColor : c.border),
      showCheckmark: false,
      onSelected: (_) {
        HapticService.selection();
        setState(() => _selectedTab = key);
      },
    );
  }

  Widget _miniBadge(AppSemanticColors c, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: c.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: c.borderSubtle),
      ),
      child: Text(
        text,
        style: TextStyle(
            fontSize: 11, fontWeight: FontWeight.w700, color: c.textPrimary),
      ),
    );
  }

  Widget _buildItemTile(AppSemanticColors c, ShopItem item,
      EconomyWallet wallet, ActiveCompanion mentor) {
    final owned = !item.consumable && wallet.ownedItems.contains(item.id);
    final cleanTitle = item.name.replaceFirst('Danh hiệu: ', '');
    final equipped =
        (item.category == 'SKIN' && wallet.equippedSkin == item.id) ||
            (item.category == 'TITLE' && wallet.equippedTitle == cleanTitle);
    final affordable = wallet.gems >= item.priceGems;
    final rarityColor = _rarityColor(c, item.rarity);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
          color: c.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: equipped ? mentor.accentColor : c.border)),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: item.category == 'TITLE'
            ? () => setState(() => _previewTitle = cleanTitle)
            : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              if (item.resolvedImageAsset != null) _itemImage(item, 60),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(item.name,
                        style: TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                            color: c.textPrimary)),
                    const SizedBox(height: 4),
                    Text(_rarityLabel(item.rarity),
                        style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: rarityColor)),
                  ])),
            ]),
            const SizedBox(height: 8),
            Text(item.description,
                style:
                    TextStyle(fontSize: 12, height: 1.4, color: c.textMuted)),
            const SizedBox(height: 8),
            Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  style:
                      FilledButton.styleFrom(minimumSize: const Size(48, 48)),
                  onPressed: _isBusy || _isLoading || (!owned && !affordable)
                      ? null
                      : () => _buyOrEquip(item, wallet),
                  child: Text(owned
                      ? (equipped ? 'Tháo ra' : 'Trang bị')
                      : '💎 ${item.priceGems}'),
                )),
          ]),
        ),
      ),
    );
  }
}
