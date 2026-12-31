import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';
import '../theme/pve_theme.dart';
import 'inventory_widgets.dart';

class SquareAction extends StatelessWidget {
  const SquareAction(
    this.label,
    this.icon,
    this.onTap, {
    super.key,
    this.tablet = false,
    this.rail = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool tablet, rail;
  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: rail
        ? 42
        : tablet
        ? 38
        : 40,
    child: IconButton(
      tooltip: tr(label),
      onPressed: onTap,
      style: IconButton.styleFrom(
        padding: EdgeInsets.zero,
        minimumSize: Size.zero,
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        backgroundColor: rail ? PveTheme.subtleSurface : PveTheme.card,
        foregroundColor: PveTheme.bodyText,
        side: rail ? BorderSide.none : BorderSide(color: PveTheme.cardBorder),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(rail ? 12 : 11),
        ),
      ),
      icon: Icon(icon, size: rail ? 16 : 18),
    ),
  );
}

class PageHeading extends StatelessWidget {
  const PageHeading(
    this.title,
    this.trailing, {
    super.key,
    this.back,
    this.backLabel = '返回',
  });
  final String title, backLabel;
  final Widget trailing;
  final VoidCallback? back;
  @override
  Widget build(BuildContext context) {
    final stacked =
        trailing is DeskButton &&
        MediaQuery.textScalerOf(context).scale(14) > 18;
    final row = Row(
      children: [
        SquareAction(
          backLabel,
          Icons.arrow_back_rounded,
          back ?? () => Navigator.maybePop(context),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(
            tr(title),
            style: inventoryText(19, weight: FontWeight.w700),
          ),
        ),
        if (!stacked) ...[const SizedBox(width: 6), trailing],
      ],
    );
    if (!stacked) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [row, const SizedBox(height: 6), trailing],
    );
  }
}

enum ActionTone { plain, dark, brand, soft, danger, muted }

class DeskButton extends StatelessWidget {
  const DeskButton(
    this.label,
    this.onTap, {
    super.key,
    this.icon,
    this.tone = ActionTone.plain,
    this.height = 38,
    this.radius = 10,
    this.px = 12,
    this.size = 12.5,
    this.iconSize = 15,
  });
  const DeskButton.submit(this.label, this.icon, this.onTap, {super.key})
    : tone = ActionTone.brand,
      height = 42,
      radius = 11,
      px = 12,
      size = 13,
      iconSize = 15;
  final String label;
  final VoidCallback? onTap;
  final IconData? icon;
  final ActionTone tone;
  final double height, radius, px, size, iconSize;
  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch (tone) {
      ActionTone.dark => (PveTheme.darkButton, Colors.white, null),
      ActionTone.brand => (PveTheme.solid, Colors.white, null),
      ActionTone.soft => (PveTheme.primarySoft, PveTheme.primaryBlue, null),
      ActionTone.danger => (
        PveTheme.card,
        PveTheme.offlineText,
        PveTheme.dangerBorder,
      ),
      ActionTone.muted => (PveTheme.subtleSurface, PveTheme.bodyText, null),
      ActionTone.plain => (
        PveTheme.card,
        PveTheme.bodyText,
        PveTheme.cardBorder,
      ),
    };
    final curve = BorderRadius.circular(radius);
    return Semantics(
      button: true,
      enabled: onTap != null,
      child: Opacity(
        opacity: onTap == null ? 0.5 : 1,
        child: Material(
          color: bg,
          shape: RoundedRectangleBorder(
            borderRadius: curve,
            side: border == null ? BorderSide.none : BorderSide(color: border),
          ),
          child: InkWell(
            borderRadius: curve,
            onTap: onTap,
            child: Container(
              constraints: BoxConstraints(minHeight: height),
              padding: EdgeInsets.symmetric(horizontal: px),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (icon != null) ...[
                    Icon(icon, size: iconSize, color: fg),
                    SizedBox(width: height <= 24 ? 3 : 6),
                  ],
                  Flexible(
                    child: Text(
                      tr(label),
                      textAlign: TextAlign.center,
                      style: inventoryText(
                        size,
                        weight: FontWeight.w600,
                        color: fg,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class DeskBadge extends StatelessWidget {
  const DeskBadge(
    this.label, {
    super.key,
    this.good = false,
    this.failed = false,
  });
  final String label;
  final bool good, failed;
  @override
  Widget build(BuildContext context) => Container(
    constraints: const BoxConstraints(minHeight: 21),
    padding: const EdgeInsets.symmetric(horizontal: 8),
    decoration: BoxDecoration(
      color: failed
          ? PveTheme.offlineSoft
          : good
          ? PveTheme.onlineSoft
          : PveTheme.infoSoft,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Center(
      widthFactor: 1,
      heightFactor: 1,
      child: Text(
        tr(label),
        style: inventoryText(
          10.5,
          weight: FontWeight.w600,
          color: failed
              ? PveTheme.offlineText
              : good
              ? PveTheme.onlineText
              : PveTheme.infoText,
        ),
      ),
    ),
  );
}

class DeskField extends StatelessWidget {
  const DeskField(this.label, this.child, {super.key, this.badge});
  final String label;
  final Widget child;
  final Widget? badge;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            tr(label),
            style: inventoryText(11.5, color: PveTheme.secondaryText),
          ),
          ?badge,
        ],
      ),
      const SizedBox(height: 5),
      Container(
        height: MediaQuery.textScalerOf(context).scale(14) > 20 ? 56 : 40,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(
          color: PveTheme.fieldFill,
          border: Border.all(color: PveTheme.cardBorder),
          borderRadius: BorderRadius.circular(10),
        ),
        alignment: Alignment.centerLeft,
        child: child,
      ),
    ],
  );
}
