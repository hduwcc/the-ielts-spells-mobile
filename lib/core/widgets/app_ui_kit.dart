import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Shared spacing, typography & mobile-first layout primitives for The IELTS Spells.
/// Designed around thumb-zone ergonomics, grouped surfaces (instead of card-spam),
/// clean Phosphor/Material iconography, and tabular numeric discipline.
class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 20;
  static const double xxl = 24;
}

class AppTypography {
  static const List<FontFeature> tabular = [FontFeature.tabularFigures()];

  static TextStyle tabularStyle(TextStyle style) =>
      style.copyWith(fontFeatures: tabular);

  static TextStyle metricValue(AppSemanticColors c,
          {double size = 22, Color? color}) =>
      TextStyle(
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color ?? c.textPrimary,
        fontFeatures: tabular,
        letterSpacing: -0.4,
      );

  static TextStyle sectionTitle(AppSemanticColors c) => TextStyle(
        fontSize: 16,
        fontWeight: FontWeight.w700,
        color: c.textPrimary,
        letterSpacing: -0.25,
      );

  static TextStyle eyebrow(AppSemanticColors c, {Color? color}) => TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: color ?? c.textSoft,
        letterSpacing: 0.7,
      );
}

/// Editorial section heading without AI-style `✦` bullets or decorative emojis.
class AppSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  const AppSectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.only(bottom: 10),
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: AppTypography.sectionTitle(c)),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: TextStyle(
                        fontSize: 12.5, color: c.textMuted, height: 1.3),
                  ),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            TextButton(
              onPressed: onAction,
              style: TextButton.styleFrom(
                minimumSize: const Size(44, 40),
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    actionLabel!,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: c.accentStrong,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.chevron_right_rounded,
                      size: 17, color: c.accentStrong),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// One crisp grouped container separated internally by 1px hairlines instead of stacking N loose cards.
class AppGroupedSection extends StatelessWidget {
  final List<Widget> children;
  final EdgeInsetsGeometry? margin;
  final double borderRadius;
  final Color? backgroundColor;
  final bool showDividers;
  final double dividerIndent;

  const AppGroupedSection({
    super.key,
    required this.children,
    this.margin,
    this.borderRadius = 18,
    this.backgroundColor,
    this.showDividers = true,
    this.dividerIndent = 16,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    final spaced = <Widget>[];
    for (int i = 0; i < children.length; i++) {
      spaced.add(children[i]);
      if (showDividers && i < children.length - 1) {
        spaced.add(Divider(
            height: 1,
            indent: dividerIndent,
            endIndent: 16,
            color: c.borderSubtle));
      }
    }
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        color: backgroundColor ??
            c.surface.withValues(alpha: c.isDark ? 0.86 : 0.90),
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
            color: c.isDark
                ? c.border
                : Colors.white.withValues(alpha: 0.94)),
        boxShadow: c.isDark
            ? null
            : [
                BoxShadow(
                    color: c.primaryAction.withValues(alpha: .07),
                    blurRadius: 12,
                    offset: const Offset(0, 4))
              ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: spaced,
        ),
      ),
    );
  }
}

/// Interactive row designed for one-handed phone ergonomics (>= 52dp tap target).
class AppGroupedRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final Color? iconBgColor;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final VoidCallback? onTap;

  const AppGroupedRow({
    super.key,
    this.icon,
    this.iconColor,
    this.iconBgColor,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailing,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              children: [
                if (leading != null) ...[
                  leading!,
                  const SizedBox(width: 12),
                ] else if (icon != null) ...[
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: iconBgColor ?? c.accentSoft,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: Icon(icon,
                        size: 20, color: iconColor ?? c.accentStrong),
                  ),
                  const SizedBox(width: 12),
                ],
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w600,
                          color: c.textPrimary,
                        ),
                      ),
                      if (subtitle != null && subtitle!.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: c.textMuted,
                            height: 1.3,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                trailing ??
                    (onTap != null
                        ? Icon(Icons.chevron_right_rounded,
                            size: 20, color: c.textSoft)
                        : const SizedBox.shrink()),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class AppStatItem {
  final String label;
  final String value;
  final Color? valueColor;
  final Color? accent;
  final Widget? illustration;

  const AppStatItem({
    required this.label,
    required this.value,
    this.valueColor,
    this.accent,
    this.illustration,
  });
}

/// Tabular metrics that become separate rows when the user enlarges text.
class AppStatStrip extends StatelessWidget {
  final List<AppStatItem> items;
  final Color? backgroundColor;

  const AppStatStrip({
    super.key,
    required this.items,
    this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      decoration: BoxDecoration(
        color: backgroundColor ??
            c.surface.withValues(alpha: c.isDark ? 0.86 : 0.90),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: c.isDark
                ? c.border
                : Colors.white.withValues(alpha: 0.94)),
      ),
      child: MediaQuery.textScalerOf(context).scale(1) > 1.3
          ? Column(children: [
              for (final item in items)
                Padding(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
                    child: Row(children: [
                      Expanded(
                          child: Text(item.label,
                              style: TextStyle(
                                  color: c.textMuted,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500))),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(item.value,
                              textAlign: TextAlign.right,
                              style: AppTypography.metricValue(c,
                                  size: 18,
                                  color: item.valueColor ??
                                      item.accent ??
                                      c.textPrimary))),
                    ])),
            ])
          : Row(
              children: [
                for (int i = 0; i < items.length; i++) ...[
                  if (i > 0)
                    Container(width: 1, height: 30, color: c.borderSubtle),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (items[i].illustration != null) ...[
                          items[i].illustration!,
                          const SizedBox(height: 5),
                        ],
                        Text(
                          items[i].value,
                          style: AppTypography.metricValue(
                            c,
                            size: 18,
                            color: items[i].valueColor ??
                                items[i].accent ??
                                c.textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          items[i].label,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: c.textMuted,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
    );
  }
}

/// Sticky bottom action bar anchored cleanly inside SafeArea for thumb-friendly primary CTAs.
class AppBottomActionDock extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const AppBottomActionDock({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(16, 10, 16, 14),
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Container(
      decoration: BoxDecoration(
        color: c.surface.withValues(alpha: c.isDark ? 0.90 : 0.92),
        border: Border(top: BorderSide(color: c.border)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(c.isDark ? 0.25 : 0.04),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: padding,
          child: child,
        ),
      ),
    );
  }
}

/// Clean empty/error placeholder block aligned with Web editorial tone.
class AppEmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;

  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle = '',
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: c.accentSoft,
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 28, color: c.accentStrong),
            ),
            const SizedBox(height: 14),
            Text(
              title,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: c.textPrimary,
              ),
            ),
            if (subtitle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                subtitle,
                textAlign: TextAlign.center,
                style:
                    TextStyle(fontSize: 13.5, color: c.textMuted, height: 1.4),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(onPressed: onAction, child: Text(actionLabel!)),
            ],
          ],
        ),
      ),
    );
  }
}
