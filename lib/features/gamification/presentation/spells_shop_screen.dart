import 'package:flutter/material.dart';
import '../../../core/services/audio_service.dart';
import '../../../core/services/haptic_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/illustrated_surface.dart';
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
  String _selectedTab = 'SKIN';
  late MascotKind _previewKind =
      LearnerProfileService.instance.current.mascotKind;
  bool _isBusy = false;
  bool _isLoading = true;
  final _scrollController = ScrollController();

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
    final c = AppColors.of(context);
    return ValueListenableBuilder<EconomyWallet>(
        valueListenable: EconomyService.instance.walletNotifier,
        builder: (context, wallet, _) {
          final items =
              wallet.catalog.where((e) => e.category == _selectedTab).toList();
          return Scaffold(
            appBar: AppBar(
                toolbarHeight: MediaQuery.textScalerOf(context)
                    .scale(48)
                    .clamp(72.0, 144.0),
                title: Text('Cửa hàng kim cương',
                    maxLines: 2,
                    style: TextStyle(
                        fontFamily: 'Lora',
                        color: c.textPrimary,
                        height: 1.15,
                        fontSize: 20,
                        fontWeight: FontWeight.w700)),
                actions: [_GemBalance(wallet.gems)]),
            body: RefreshIndicator(
                onRefresh: _loadWallet,
                child: ListView(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
                    children: [
                      SizedBox(
                          height: 3,
                          child: _isLoading || _isBusy
                              ? const LinearProgressIndicator()
                              : null),
                      const SizedBox(height: 6),
                      _buildMascotShowcase(wallet),
                      const SizedBox(height: 16),
                      Row(children: [
                        Expanded(
                            child: _tab(c, 'SKIN', 'Trang phục',
                                Icons.checkroom_rounded)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: _tab(
                                c, 'UTILITY', 'Hỗ trợ', Icons.shield_rounded)),
                        const SizedBox(width: 8),
                        Expanded(
                            child: _tab(c, 'TITLE', 'Danh hiệu',
                                Icons.workspace_premium_rounded)),
                      ]),
                      const SizedBox(height: 20),
                      Row(children: [
                        Icon(
                            _selectedTab == 'SKIN'
                                ? Icons.storefront_rounded
                                : _selectedTab == 'UTILITY'
                                    ? Icons.shield_rounded
                                    : Icons.workspace_premium_rounded,
                            color: c.accentStrong,
                            size: 25),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text(
                                switch (_selectedTab) {
                                  'UTILITY' => 'Hỗ trợ học tập & thi đấu',
                                  'TITLE' => 'Danh hiệu vinh danh',
                                  _ => 'Trang phục & phụ kiện',
                                },
                                style: TextStyle(
                                    fontFamily: 'Lora',
                                    fontWeight: FontWeight.w700,
                                    fontSize: 19,
                                    color: c.textPrimary))),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          _selectedTab == 'SKIN'
                              ? 'Diện mạo mới cho Spellie & Ignis.'
                              : _selectedTab == 'UTILITY'
                                  ? 'Khiên bảo vệ, gợi ý và vật phẩm học tập.'
                                  : 'Hiển thị trong hồ sơ, bạn bè và bảng xếp hạng.',
                          style: TextStyle(
                              color: c.textMuted, fontSize: 11, height: 1.4)),
                      const SizedBox(height: 12),
                      _buildItemGrid(c, items, wallet),
                    ])),
          );
        });
  }

  Widget _tab(AppSemanticColors c, String value, String label, IconData icon) =>
      Semantics(
          selected: _selectedTab == value,
          button: true,
          child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 3, vertical: 10),
                  backgroundColor:
                      _selectedTab == value ? c.primaryAction : c.surface,
                  foregroundColor:
                      _selectedTab == value ? Colors.white : c.textPrimary,
                  side: BorderSide(
                      color:
                          _selectedTab == value ? c.primaryAction : c.border),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(15))),
              onPressed: () => setState(() => _selectedTab = value),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 19),
                const SizedBox(height: 4),
                Text(label,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 11, fontWeight: FontWeight.w700)),
              ])));

  Widget _buildMascotShowcase(EconomyWallet wallet) {
    final c = AppColors.of(context);
    return IllustratedSurface(
        background: StudyArt.shopDuo,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
        child: Column(children: [
          LayoutBuilder(builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final stageHeight = scale > 1.4 ? 260.0 : 220.0;
            final slotWidth = box.maxWidth * .53;
            final mascotSize = (box.maxWidth * .48).clamp(105.0, 190.0);
            Widget character(MascotKind kind) {
              final selected = _previewKind == kind;
              return Positioned(
                  left: kind == MascotKind.owl ? 0 : null,
                  right: kind == MascotKind.dragon ? 0 : null,
                  bottom: 0,
                  width: slotWidth,
                  child: Semantics(
                      button: true,
                      selected: selected,
                      label: 'Chọn ${kind.displayName} để thử trang phục',
                      child: InkWell(
                          key: ValueKey('shop-mascot-${kind.wireValue}'),
                          borderRadius: BorderRadius.circular(24),
                          onTap: () {
                            HapticService.selection();
                            setState(() => _previewKind = kind);
                          },
                          child:
                              Column(mainAxisSize: MainAxisSize.min, children: [
                            SizedBox(
                                height: stageHeight - 58,
                                child: Stack(
                                    alignment: Alignment.bottomCenter,
                                    children: [
                                      Positioned(
                                          bottom: 1,
                                          child: SizedBox(
                                              width: mascotSize * .92,
                                              height: 30,
                                              child: CustomPaint(
                                                  painter:
                                                      _MascotPlinthPainter()))),
                                      AnimatedScale(
                                          key: ValueKey(
                                              'shop-scale-${kind.wireValue}'),
                                          scale: selected ? 1.06 : .87,
                                          duration:
                                              const Duration(milliseconds: 220),
                                          alignment: Alignment.bottomCenter,
                                          child: AnimatedSlide(
                                              offset: selected
                                                  ? Offset.zero
                                                  : const Offset(0, -.035),
                                              duration: const Duration(
                                                  milliseconds: 220),
                                              child: SpellieMascotWidget(
                                                  kind: kind,
                                                  pose: MascotPose.idle,
                                                  size: mascotSize,
                                                  equippedSkinOverride:
                                                      _previewSkin,
                                                  animateFloat: false))),
                                    ])),
                            const SizedBox(height: 8),
                            AnimatedContainer(
                                duration: const Duration(milliseconds: 220),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                    color: selected
                                        ? c.primaryAction
                                        : c.surface.withValues(alpha: .88),
                                    borderRadius: BorderRadius.circular(16),
                                    border: Border.all(
                                        color: selected
                                            ? c.accentStrong
                                            : c.border)),
                                child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                          selected
                                              ? Icons.check_circle_rounded
                                              : Icons
                                                  .radio_button_unchecked_rounded,
                                          size: 17,
                                          color: selected
                                              ? Colors.white
                                              : c.textMuted),
                                      const SizedBox(width: 5),
                                      Flexible(
                                          child: Text(kind.displayName,
                                              style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w800,
                                                  color: selected
                                                      ? Colors.white
                                                      : c.textPrimary))),
                                    ])),
                          ]))));
            }

            // Paint the chosen mascot last so it sits in front of the other mascot.
            return SizedBox(
                height: stageHeight,
                child: Stack(clipBehavior: Clip.none, children: [
                  character(_previewKind == MascotKind.owl
                      ? MascotKind.dragon
                      : MascotKind.owl),
                  character(_previewKind),
                ]));
          }),
          const SizedBox(height: 12),
          SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                  onPressed: _isLoading
                      ? null
                      : () => _tryOutfit(wallet.equippedSkin ??
                          wallet.catalog
                              .where((e) => e.category == 'SKIN')
                              .firstOrNull
                              ?.id ??
                          ''),
                  icon: const Icon(Icons.checkroom_rounded, size: 21),
                  label: const Text('Thử trang phục cho linh vật',
                      textAlign: TextAlign.center))),
          if ((_previewTitle ?? wallet.equippedTitle)?.isNotEmpty ?? false)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(_previewTitle ?? wallet.equippedTitle!,
                    style: TextStyle(
                        color: c.accentStrong, fontWeight: FontWeight.w700))),
        ]));
  }

  Future<void> _tryOutfit(String id) async {
    HapticService.selection();
    await Navigator.of(context).push<void>(MaterialPageRoute(
        builder: (_) =>
            _OutfitFittingScreen(initialId: id, kind: _previewKind)));
    if (mounted) setState(() => _previewSkin = null);
  }

  Widget _itemImage(ShopItem item, double size) =>
      Image.asset(item.resolvedImageAsset!,
          width: size,
          height: size,
          fit: BoxFit.contain,
          cacheWidth: (size * 3).round(),
          errorBuilder: (_, __, ___) =>
              Icon(Icons.checkroom_rounded, size: size / 2));

  Widget _buildItemGrid(
          AppSemanticColors c, List<ShopItem> items, EconomyWallet wallet) =>
      LayoutBuilder(builder: (context, box) {
        final columns = MediaQuery.textScalerOf(context).scale(1) > 1.4 ||
                box.maxWidth < 270
            ? 1
            : 2;
        return Column(children: [
          for (var i = 0; i < items.length; i += columns)
            Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: IntrinsicHeight(
                    child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                      for (var col = 0; col < columns; col++) ...[
                        if (col > 0) const SizedBox(width: 10),
                        Expanded(
                            child: i + col < items.length
                                ? _itemCard(c, items[i + col], wallet)
                                : const SizedBox()),
                      ],
                    ]))),
        ]);
      });

  Widget _itemCard(AppSemanticColors c, ShopItem item, EconomyWallet wallet) {
    final owned = !item.consumable && wallet.ownedItems.contains(item.id);
    final title = item.name.replaceFirst('Danh hiệu: ', '');
    final equipped = item.category == 'SKIN'
        ? wallet.equippedSkin == item.id
        : wallet.equippedTitle == title;
    final skin = item.category == 'SKIN';
    return Container(
        key: ValueKey('shop-item-${item.id}'),
        decoration: BoxDecoration(
            color: c.surface,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: equipped ? c.accentStrong : c.border,
                width: equipped ? 1.7 : 1),
            boxShadow: [
              BoxShadow(
                  color: c.primaryAction.withValues(alpha: .07),
                  blurRadius: 10,
                  offset: const Offset(0, 4))
            ]),
        child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: skin ? () => _tryOutfit(item.id) : null,
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                    color: _rarityColor(c, item.rarity)
                                        .withValues(alpha: .08),
                                    borderRadius: BorderRadius.circular(13)),
                                child: _itemImage(item, 42)),
                            const SizedBox(width: 7),
                            Expanded(
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text(item.name,
                                      style: TextStyle(
                                          color: c.textPrimary,
                                          fontSize: 11,
                                          height: 1.3,
                                          fontWeight: FontWeight.w800)),
                                  const SizedBox(height: 5),
                                  Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 5, vertical: 2),
                                      decoration: BoxDecoration(
                                          color: _rarityColor(c, item.rarity)
                                              .withValues(alpha: .12),
                                          borderRadius:
                                              BorderRadius.circular(6)),
                                      child: Text(_rarityLabel(item.rarity),
                                          style: TextStyle(
                                              fontSize: 9,
                                              fontWeight: FontWeight.w700,
                                              color: _rarityColor(
                                                  c, item.rarity)))),
                                ])),
                          ]),
                      const SizedBox(height: 8),
                      Text(
                          switch (item.id) {
                            'SCHOLAR_HAT' =>
                              'Mũ tím viền vàng cho học giả nhỏ.',
                            'FLAME_CAPE' =>
                              'Áo choàng tinh tú, ánh vàng lấp lánh.',
                            'CYBER_VISOR' =>
                              'Kính pha lê cho ánh nhìn thông thái.',
                            'ACADEMIC_QUILL' =>
                              'Bút lông hồng, ghi lại điều vừa học.',
                            'CROWN_85' => 'Vương miện vàng nạm pha lê xanh.',
                            'WING_AURA' =>
                              'Đôi cánh ánh tím, viền vàng rực rỡ.',
                            'STAR_STAFF' => 'Trượng ngôi sao cùng pha lê tím.',
                            'ARCHMAGE_ROBE' =>
                              'Lễ phục đỏ tím, cổ lông mềm mại.',
                            _ => item.description,
                          },
                          style: TextStyle(
                              color: c.textMuted, fontSize: 10, height: 1.35)),
                      const Spacer(),
                      const SizedBox(height: 10),
                      Row(children: [
                        Icon(
                            owned
                                ? (equipped
                                    ? Icons.check_circle_rounded
                                    : Icons.check_rounded)
                                : Icons.diamond_rounded,
                            size: 16,
                            color: owned ? c.accentStrong : c.info),
                        const SizedBox(width: 4),
                        Flexible(
                            child: Text(
                                owned
                                    ? (equipped ? 'Đang mặc' : 'Đã có')
                                    : '${item.priceGems}',
                                style: TextStyle(
                                    color: c.textPrimary,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 12))),
                      ]),
                      const SizedBox(height: 7),
                      SizedBox(
                          width: double.infinity,
                          child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 38),
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 4),
                                  backgroundColor: c.surfaceRaised,
                                  textStyle: const TextStyle(
                                      fontFamily: 'BeVietnamPro',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700)),
                              onPressed: skin
                                  ? () => _tryOutfit(item.id)
                                  : _isBusy ||
                                          _isLoading ||
                                          (!owned &&
                                              wallet.gems < item.priceGems)
                                      ? null
                                      : () => _buyOrEquip(item, wallet),
                              child: Text(
                                  skin
                                      ? 'Thử đồ'
                                      : owned
                                          ? (equipped ? 'Tháo ra' : 'Trang bị')
                                          : 'Đổi ${item.priceGems} 💎',
                                  textAlign: TextAlign.center))),
                    ]))));
  }
}

class _GemBalance extends StatelessWidget {
  const _GemBalance(this.gems);
  final int gems;
  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
        child: Padding(
            padding: const EdgeInsets.only(right: 12),
            child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                    color: c.infoSoft,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: c.info.withValues(alpha: .15))),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.diamond_rounded, color: c.info, size: 18),
                  const SizedBox(width: 5),
                  Text('$gems',
                      style:
                          TextStyle(color: c.info, fontWeight: FontWeight.w800))
                ]))));
  }
}

class _OutfitFittingScreen extends StatefulWidget {
  const _OutfitFittingScreen({required this.initialId, required this.kind});
  final String initialId;
  final MascotKind kind;
  @override
  State<_OutfitFittingScreen> createState() => _OutfitFittingScreenState();
}

class _OutfitFittingScreenState extends State<_OutfitFittingScreen> {
  late String selectedId = widget.initialId;
  int poseIndex = 0;
  bool saving = false;
  bool ownedOnly = false;
  static const poseNames = [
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
  Future<void> _save(ShopItem item, EconomyWallet wallet) async {
    if (saving) return;
    if (wallet.equippedSkin == item.id) {
      Navigator.pop(context);
      return;
    }
    final owned = wallet.ownedItems.contains(item.id);
    final cost = owned ? 0 : item.priceGems;
    final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
              title: const Text('Lưu trang phục?'),
              content: Text(owned
                  ? 'Bạn đã sở hữu ${item.name}. Trang bị không mất thêm kim cương.'
                  : '${item.name}\n\nCần trả $cost kim cương. Sau khi xác nhận, món đồ sẽ được mua và trang bị ngay.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Để sau')),
                FilledButton(
                    onPressed: () => Navigator.pop(context, true),
                    child: Text(owned ? 'Trang bị' : 'Mua và trang bị'))
              ],
            ));
    if (confirmed != true || !mounted) return;
    setState(() => saving = true);
    try {
      final service = EconomyService.instance;
      final error = owned
          ? (await service.equipItem(item.id)
              ? null
              : 'Chưa lưu được trang phục. Vui lòng thử lại.')
          : await service.buyItem(item);
      if (!mounted) return;
      if (error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      } else {
        Navigator.pop(context);
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text(
                'Chưa lưu được trang phục. Kiểm tra kết nối rồi thử lại.')));
      }
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return PopScope(
        canPop: !saving,
        child: ValueListenableBuilder<EconomyWallet>(
          valueListenable: EconomyService.instance.walletNotifier,
          builder: (context, wallet, _) {
            final skins =
                wallet.catalog.where((e) => e.category == 'SKIN').toList();
            final visible = skins
                .where((e) => !ownedOnly || wallet.ownedItems.contains(e.id))
                .toList();
            final selected = skins.where((e) => e.id == selectedId).firstOrNull;
            final owned =
                selected != null && wallet.ownedItems.contains(selected.id);
            final cost = selected == null || owned ? 0 : selected.priceGems;
            final largeText = MediaQuery.textScalerOf(context).scale(1) > 1.4;
            return Scaffold(
              appBar: AppBar(
                  title: const Text('Phòng thử đồ'),
                  actions: [_GemBalance(wallet.gems)]),
              body: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 20),
                  children: [
                    Container(
                        decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                                color: c.isDark ? c.border : Colors.white,
                                width: 2),
                            boxShadow: [
                              BoxShadow(
                                  color: c.primaryAction.withValues(alpha: .12),
                                  blurRadius: 16,
                                  offset: const Offset(0, 4))
                            ]),
                        child: ClipRRect(
                            borderRadius: BorderRadius.circular(22),
                            child: Column(children: [
                              SizedBox(
                                  height: 286,
                                  child: Stack(children: [
                                    Positioned.fill(
                                        child: Image.asset(StudyArt.library,
                                            fit: BoxFit.cover,
                                            alignment: const Alignment(.8, 0),
                                            cacheWidth: 960,
                                            color: c.isDark
                                                ? Colors.black26
                                                : null,
                                            colorBlendMode: c.isDark
                                                ? BlendMode.darken
                                                : null)),
                                    Positioned(
                                        top: 12,
                                        left: 12,
                                        child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 12, vertical: 6),
                                            decoration: BoxDecoration(
                                                color: c.surface
                                                    .withValues(alpha: .9),
                                                borderRadius:
                                                    BorderRadius.circular(14)),
                                            child: Text(widget.kind.displayName,
                                                style: TextStyle(
                                                    color: c.accentStrong,
                                                    fontWeight:
                                                        FontWeight.w800)))),
                                    Positioned(
                                        bottom: 90,
                                        left: 0,
                                        right: 0,
                                        child: Center(
                                            child: SpellieMascotWidget(
                                                kind: widget.kind,
                                                pose: MascotAssets
                                                    .wardrobePoses[poseIndex],
                                                size: 195,
                                                equippedSkinOverride:
                                                    selectedId,
                                                animateFloat: false))),
                                  ])),
                              ColoredBox(
                                  color: c.surface,
                                  child: Row(children: [
                                    IconButton(
                                        tooltip: 'Tư thế trước',
                                        onPressed: () => setState(() =>
                                            poseIndex = (poseIndex + 8) % 9),
                                        icon: const Icon(
                                            Icons.chevron_left_rounded)),
                                    Expanded(
                                        child: Text(
                                            '${poseNames[poseIndex]} · ${poseIndex + 1}/9',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                                color: c.textMuted,
                                                fontSize: 12))),
                                    IconButton(
                                        tooltip: 'Tư thế tiếp theo',
                                        onPressed: () => setState(() =>
                                            poseIndex = (poseIndex + 1) % 9),
                                        icon: const Icon(
                                            Icons.chevron_right_rounded)),
                                  ])),
                            ]))),
                    const SizedBox(height: 14),
                    Text(selected?.name ?? 'Đồ gốc',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: c.textPrimary,
                            fontWeight: FontWeight.w800,
                            fontSize: 16)),
                    const SizedBox(height: 5),
                    Text(
                        selected?.description ??
                            'Diện mạo mặc định của bạn đồng hành.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: c.textMuted, fontSize: 11, height: 1.4)),
                    const SizedBox(height: 14),
                    Text('Trang phục trọn bộ · Chọn một món để thử',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: c.textMuted, fontSize: 10)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, children: [
                      ChoiceChip(
                          label: const Text('Tất cả trang phục'),
                          selected: !ownedOnly,
                          onSelected: saving
                              ? null
                              : (_) => setState(() => ownedOnly = false)),
                      ChoiceChip(
                          label: const Text('Đã sở hữu'),
                          selected: ownedOnly,
                          onSelected: saving
                              ? null
                              : (_) => setState(() => ownedOnly = true)),
                    ]),
                    const SizedBox(height: 10),
                    GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: visible.length + 1,
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: largeText ? 2 : 3,
                            mainAxisExtent: largeText ? 148 : 112,
                            crossAxisSpacing: 9,
                            mainAxisSpacing: 9),
                        itemBuilder: (context, index) {
                          final item = index == 0 ? null : visible[index - 1];
                          final id = item?.id ?? '';
                          final picked = selectedId == id;
                          final hasItem =
                              item == null || wallet.ownedItems.contains(id);
                          return Tooltip(
                              message: item?.name ?? 'Đồ gốc',
                              child: Semantics(
                                  selected: picked,
                                  button: true,
                                  child: Material(
                                      color: picked ? c.accentSoft : c.surface,
                                      shape: RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          side: BorderSide(
                                              color: picked
                                                  ? c.accentStrong
                                                  : c.border,
                                              width: picked ? 2 : 1)),
                                      child: InkWell(
                                          key: ValueKey('fitting-item-$id'),
                                          borderRadius:
                                              BorderRadius.circular(18),
                                          onTap: saving
                                              ? null
                                              : () => setState(
                                                  () => selectedId = id),
                                          child: Padding(
                                              padding: const EdgeInsets.all(7),
                                              child: Column(children: [
                                                Expanded(
                                                    child: Stack(
                                                        alignment:
                                                            Alignment.center,
                                                        children: [
                                                      item == null
                                                          ? Icon(
                                                              Icons
                                                                  .face_retouching_natural_rounded,
                                                              color: c
                                                                  .accentStrong,
                                                              size: 43)
                                                          : Image.asset(
                                                              item
                                                                  .resolvedImageAsset!,
                                                              width: 58,
                                                              height: 58,
                                                              fit: BoxFit
                                                                  .contain,
                                                              cacheWidth: 174),
                                                      if (picked)
                                                        Positioned(
                                                            right: 0,
                                                            top: 0,
                                                            child: Icon(
                                                                Icons
                                                                    .check_circle_rounded,
                                                                color: c
                                                                    .accentStrong,
                                                                size: 20)),
                                                    ])),
                                                const SizedBox(height: 4),
                                                item == null
                                                    ? Text('Đồ gốc',
                                                        style: TextStyle(
                                                            color:
                                                                c.textPrimary,
                                                            fontSize: 11))
                                                    : Row(
                                                        mainAxisAlignment:
                                                            MainAxisAlignment
                                                                .center,
                                                        children: [
                                                            if (!hasItem)
                                                              Icon(
                                                                  Icons
                                                                      .diamond_rounded,
                                                                  size: 13,
                                                                  color:
                                                                      c.info),
                                                            Flexible(
                                                                child: Text(
                                                                    hasItem
                                                                        ? 'Đã có'
                                                                        : '${item.priceGems}',
                                                                    style: TextStyle(
                                                                        color: c
                                                                            .textPrimary,
                                                                        fontSize:
                                                                            11,
                                                                        fontWeight:
                                                                            FontWeight.w700))),
                                                          ]),
                                              ]))))));
                        }),
                  ]),
              bottomNavigationBar: SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
                      child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                                'Số dư: ${wallet.gems} kim cương · Cần trả: $cost',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                    color: c.textMuted, fontSize: 12)),
                            const SizedBox(height: 8),
                            FilledButton(
                                onPressed: saving ||
                                        (!owned &&
                                            selected != null &&
                                            wallet.gems < cost)
                                    ? null
                                    : () async {
                                        if (selected != null) {
                                          await _save(selected, wallet);
                                        } else {
                                          setState(() => saving = true);
                                          try {
                                            final ok = await EconomyService
                                                .instance
                                                .equipItem('NONE');
                                            if (!context.mounted) return;
                                            if (ok) {
                                              Navigator.pop(context);
                                            } else {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(const SnackBar(
                                                      content: Text(
                                                          'Chưa lưu được thay đổi. Vui lòng thử lại.')));
                                            }
                                          } catch (_) {
                                            if (context.mounted) {
                                              ScaffoldMessenger.of(context)
                                                  .showSnackBar(const SnackBar(
                                                      content: Text(
                                                          'Chưa lưu được thay đổi. Vui lòng thử lại.')));
                                            }
                                          } finally {
                                            if (mounted) {
                                              setState(() => saving = false);
                                            }
                                          }
                                        }
                                      },
                                child: Text(saving ? 'Đang lưu…' : 'Lưu')),
                            if (selected != null &&
                                !owned &&
                                wallet.gems < cost)
                              Text(
                                  'Cần thêm ${cost - wallet.gems} kim cương để mua món này.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                      color: c.textMuted, fontSize: 12)),
                          ]))),
            );
          },
        ));
  }
}

class _MascotPlinthPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final side = Path()
      ..moveTo(0, 8)
      ..lineTo(0, 20)
      ..cubicTo(0, 32, size.width, 32, size.width, 20)
      ..lineTo(size.width, 8)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFFFF3D6), Color(0xFFDEB479), Color(0xFFF8DCA3)])
          .createShader(Offset.zero & size);
    canvas.drawPath(side, paint);
    canvas.drawPath(
        side,
        Paint()
          ..color = const Color(0xFFD8AF72)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
    final top = Rect.fromLTWH(0, 0, size.width, 17);
    canvas.drawOval(
        top,
        Paint()
          ..shader = const LinearGradient(
                  colors: [Color(0xFFFFFBF0), Color(0xFFF5DBB5)])
              .createShader(top));
    canvas.drawOval(
        top,
        Paint()
          ..color = const Color(0xFFFFE5AB)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5);
  }

  @override
  bool shouldRepaint(covariant _MascotPlinthPainter oldDelegate) => false;
}
