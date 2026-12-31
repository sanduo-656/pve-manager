import 'package:pve_manager/app/l10n.dart';
import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import 'pve_icon.dart';

Color get inventoryInk => PveTheme.textColor;
Color get inventoryMuted => PveTheme.secondaryText;
Color get inventoryBorder => PveTheme.cardBorder;

TextStyle inventoryText(
  double size, {
  Color? color,
  FontWeight weight = FontWeight.w400,
  double? height,
  bool numeric = false,
  double letterSpacing = 0,
}) => TextStyle(
  fontFamily: numeric ? 'Inter' : 'Noto Sans SC',
  fontSize: size,
  fontWeight: weight,
  color: color ?? inventoryInk,
  height:
      height ??
      (size == 11
          ? 16 / 11
          : size == 12
          ? 17 / 12
          : size == 13
          ? 19 / 13
          : size == 14
          ? 20 / 14
          : size == 21
          ? 28 / 21
          : 32 / 24),
  letterSpacing: letterSpacing,
  fontFeatures: numeric ? const [FontFeature.tabularFigures()] : null,
);

Color hostStatusDotColor(String? status) => switch (status) {
  'connected' => PveTheme.onlineDot,
  'reconnecting' || 'checking' => PveTheme.infoDot,
  'authenticationRequired' => PveTheme.warnDot,
  'networkUnavailable' ||
  'certificateRequired' ||
  'error' => PveTheme.offlineDot,
  _ => PveTheme.hintText,
};

class InventoryConnectionLine extends StatelessWidget {
  const InventoryConnectionLine({
    super.key,
    required this.menuKey,
    required this.value,
    required this.items,
    required this.onChanged,
    required this.online,
    this.lastUpdatedAt,
    this.statuses = const {},
    this.allLabel = '全部',
    this.summaryText,
  });
  final Key menuKey;
  final String value;
  final Map<String, String> items;
  final ValueChanged<String> onChanged;
  final bool online;
  final DateTime? lastUpdatedAt;
  final Map<String, String> statuses;
  final String allLabel;
  final String? summaryText;

  String get _updatedLabel {
    if (lastUpdatedAt == null) return '尚未更新';
    if (!online) return '上次数据 · 待确认';
    final minutes = DateTime.now().difference(lastUpdatedAt!).inMinutes;
    if (minutes < 1) return '刚刚更新';
    if (minutes < 60) return '$minutes 分钟前更新';
    return '${minutes ~/ 60} 小时前更新';
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SingleChildScrollView(
        key: menuKey,
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final entry in items.entries)
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: _HostFilterChip(
                  label: entry.key == 'all' ? allLabel : entry.value,
                  selected: value == entry.key,
                  dotColor: entry.key == 'all'
                      ? null
                      : hostStatusDotColor(statuses[entry.key]),
                  spinning:
                      statuses[entry.key] == 'reconnecting' ||
                      statuses[entry.key] == 'checking',
                  onTap: () => onChanged(entry.key),
                ),
              ),
          ],
        ),
      ),
      const SizedBox(height: 8),
      Row(
        children: [
          if (summaryText != null)
            Expanded(
              child: Text(
                tr(summaryText!),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inventoryText(11, color: PveTheme.secondaryText),
              ),
            )
          else
            const Spacer(),
          const SizedBox(width: 8),
          Text(
            tr(_updatedLabel),
            style: inventoryText(11, color: PveTheme.secondaryText),
          ),
        ],
      ),
    ],
  );
}

class _HostFilterChip extends StatelessWidget {
  const _HostFilterChip({
    required this.label,
    required this.selected,
    required this.dotColor,
    required this.onTap,
    this.spinning = false,
  });
  final String label;
  final bool selected;
  final Color? dotColor;
  final VoidCallback onTap;
  final bool spinning;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: selected ? PveTheme.darkButton : PveTheme.card,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34, maxWidth: 210),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            border: Border.all(
              color: selected ? PveTheme.textColor : PveTheme.cardBorder,
            ),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (dotColor != null) ...[
                if (spinning)
                  SizedBox.square(
                    dimension: 8,
                    child: CircularProgressIndicator(
                      strokeWidth: 1.5,
                      valueColor: AlwaysStoppedAnimation<Color>(
                        selected ? Colors.white : dotColor!,
                      ),
                    ),
                  )
                else
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                const SizedBox(width: 6),
              ],
              Flexible(
                child: Text(
                  label.startsWith('全部') ? tr(label) : label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inventoryText(
                    12,
                    color: selected ? Colors.white : PveTheme.bodyText,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class InventoryOverview extends StatelessWidget {
  const InventoryOverview({
    super.key,
    required this.title,
    required this.total,
    required this.counts,
    this.unit = '台',
    this.cpuUsage,
    this.memoryUsage,
    this.showMetrics = false,
    this.compact = false,
  });
  final String title;
  final int total;
  final Map<String, int> counts;
  final String unit;
  final double? cpuUsage;
  final double? memoryUsage;
  final bool showMetrics, compact;

  @override
  Widget build(BuildContext context) => Container(
    constraints: BoxConstraints(minHeight: compact ? 72 : 108),
    padding: compact
        ? const EdgeInsets.symmetric(horizontal: 14, vertical: 10)
        : const EdgeInsets.all(18),
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [PveTheme.heroStart, PveTheme.heroEnd],
      ),
      borderRadius: BorderRadius.circular(20),
      boxShadow: compact ? null : PveTheme.heroShadow,
    ),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            constraints.maxWidth < 250 ||
            MediaQuery.textScalerOf(context).scale(1) > 1.35;
        final totalBlock = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              tr(title),
              maxLines: stacked ? 2 : 1,
              overflow: TextOverflow.ellipsis,
              style: inventoryText(
                12,
                color: const Color(0xFFCBD5E1),
                weight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 6,
              crossAxisAlignment: WrapCrossAlignment.end,
              children: [
                Text(
                  tr('$total'),
                  style: inventoryText(
                    compact ? 26 : 34,
                    numeric: true,
                    weight: FontWeight.w700,
                    color: Colors.white,
                    height: 38 / 34,
                    letterSpacing: -0.8,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Text(
                    tr(unit),
                    style: inventoryText(12, color: const Color(0xFFCBD5E1)),
                  ),
                ),
              ],
            ),
          ],
        );
        Widget statRow(int i) => Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _breakdownDotColor(counts.keys.elementAt(i)),
              ),
            ),
            const SizedBox(width: 6),
            Text(
              tr(counts.keys.elementAt(i)),
              style: inventoryText(
                11.5,
                color: _breakdownTextColor(counts.keys.elementAt(i)),
              ),
            ),
            const SizedBox(width: 7),
            ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 20),
              child: Text(
                tr('${counts.values.elementAt(i)}'),
                textAlign: TextAlign.right,
                style: inventoryText(
                  13,
                  numeric: true,
                  weight: FontWeight.w700,
                  color: _breakdownValueColor(counts.keys.elementAt(i)),
                  height: 16 / 13,
                ),
              ),
            ),
          ],
        );
        final breakdown = stacked
            ? Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [for (var i = 0; i < counts.length; i++) statRow(i)],
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < counts.length; i++) ...[
                    if (i > 0) const SizedBox(height: 5),
                    statRow(i),
                  ],
                ],
              );
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (stacked) ...[
              totalBlock,
              const SizedBox(height: 12),
              breakdown,
            ] else
              Row(
                children: [
                  Expanded(child: totalBlock),
                  const SizedBox(width: 12),
                  breakdown,
                ],
              ),
            if (showMetrics) ...[
              SizedBox(height: compact ? 5 : 14),
              stacked
                  ? Column(
                      children: [
                        _HeroMetricBar(
                          label: '节点 CPU（在线）',
                          value: cpuUsage,
                          color: const Color(0xFF8CA2FF),
                        ),
                        const SizedBox(height: 10),
                        _HeroMetricBar(
                          label: '节点内存（在线）',
                          value: memoryUsage,
                          color: const Color(0xFF34D399),
                        ),
                      ],
                    )
                  : Row(
                      children: [
                        Expanded(
                          child: _HeroMetricBar(
                            label: '节点 CPU（在线）',
                            value: cpuUsage,
                            color: const Color(0xFF8CA2FF),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: _HeroMetricBar(
                            label: '节点内存（在线）',
                            value: memoryUsage,
                            color: const Color(0xFF34D399),
                          ),
                        ),
                      ],
                    ),
            ],
          ],
        );
      },
    ),
  );

  Color _breakdownDotColor(String key) => switch (key) {
    '运行中' || '在线' => const Color(0xFF34D399),
    '离线' => const Color(0xFFF87171),
    '未知' || '待确认' || '已暂停' => const Color(0xFFFBBF24),
    _ => const Color(0xFF94A3B8),
  };

  Color _breakdownTextColor(String key) => switch (key) {
    '离线' => const Color(0xFFFECACA),
    '未知' || '待确认' || '已暂停' => const Color(0xFFFDE68A),
    '运行中' || '在线' => const Color(0xFFE2E8F0),
    _ => const Color(0xFFCBD5E1),
  };

  Color _breakdownValueColor(String key) => switch (key) {
    '离线' => const Color(0xFFFECACA),
    '未知' || '待确认' || '已暂停' => const Color(0xFFFDE68A),
    _ => Colors.white,
  };
}

class _HeroMetricBar extends StatelessWidget {
  const _HeroMetricBar({
    required this.label,
    required this.value,
    required this.color,
  });
  final String label;
  final double? value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final pct = normalizedProgress(value);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                tr(label),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: inventoryText(11, color: const Color(0xFFCBD5E1)),
              ),
            ),
            const SizedBox(width: 4),
            Text(
              tr(formatPercent(value)),
              style: inventoryText(
                11,
                numeric: true,
                weight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ],
        ),
        const SizedBox(height: 5),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 4,
            child: LayoutBuilder(
              builder: (context, constraints) => Stack(
                children: [
                  const Positioned.fill(
                    child: ColoredBox(color: Color(0xFF334672)),
                  ),
                  SizedBox(
                    width: constraints.maxWidth * (pct ?? 0),
                    height: 4,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: color,
                        borderRadius: BorderRadius.circular(99),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class InventoryFilterMenu extends StatelessWidget {
  const InventoryFilterMenu({
    super.key,
    required this.label,
    required this.value,
    required this.items,
    required this.onChanged,
    this.icon = PveIconName.chevronDown,
    this.height = 36,
    this.textSize = 12,
    this.color,
    this.textWeight = FontWeight.w500,
  });
  final String label;
  final String value;
  final Map<String, String> items;
  final ValueChanged<String> onChanged;
  final PveIconName icon;
  final double height;
  final double textSize;
  final Color? color;
  final FontWeight textWeight;
  @override
  Widget build(BuildContext context) => PopupMenuButton<String>(
    tooltip: label,
    initialValue: value,
    onSelected: onChanged,
    padding: EdgeInsets.zero,
    itemBuilder: (_) => [
      for (final item in items.entries)
        PopupMenuItem(
          value: item.key,
          child: Text(tr(item.value), style: inventoryText(13)),
        ),
    ],
    child: SizedBox(
      height: height,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon == PveIconName.slidersHorizontal) ...[
            PveIcon(icon, size: 15, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              tr(items[value] ?? '全部连接'),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: inventoryText(
                textSize,
                color: color ?? PveTheme.secondaryText,
                weight: textWeight,
              ),
            ),
          ),
          if (icon != PveIconName.slidersHorizontal) ...[
            const SizedBox(width: 8),
            PveIcon(icon, size: 15, color: PveTheme.secondaryText),
          ],
        ],
      ),
    ),
  );
}

class InventoryTypeButton extends StatelessWidget {
  const InventoryTypeButton({
    super.key,
    required this.label,
    required this.width,
    required this.selected,
    required this.onPressed,
  });
  final String label;
  final double width;
  final bool selected;
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: Material(
      color: selected ? PveTheme.selected : PveTheme.card,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          constraints: BoxConstraints(minWidth: width, minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: selected ? null : Border.all(color: PveTheme.cardBorder),
          ),
          child: Center(
            child: Text(
              tr(label),
              style: inventoryText(
                12,
                color: selected ? PveTheme.primaryBlue : PveTheme.bodyText,
                weight: selected ? FontWeight.w600 : FontWeight.w500,
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class InventoryIcon extends StatelessWidget {
  const InventoryIcon({
    super.key,
    required this.icon,
    this.secondary = false,
    this.size = 38,
    this.detail = false,
  });
  final PveIconName icon;
  final bool secondary;
  final double size;
  final bool detail;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: secondary ? PveTheme.tealSoft : PveTheme.primarySoft,
      borderRadius: BorderRadius.circular(detail ? 16 : 11),
    ),
    child: Center(
      child: PveIcon(
        icon,
        size: detail ? 25 : 18,
        color: secondary ? PveTheme.tealAccent : PveTheme.primaryBlue,
      ),
    ),
  );
}

class InventoryUsage extends StatelessWidget {
  const InventoryUsage({
    super.key,
    required this.label,
    required this.value,
    required this.progress,
    this.secondary = false,
  });
  final String label;
  final String value;
  final double? progress;
  final bool secondary;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              tr(label),
              style: inventoryText(11, color: PveTheme.secondaryText),
            ),
          ),
          Text(
            tr(value),
            style: inventoryText(
              11,
              numeric: true,
              color: PveTheme.bodyText,
              weight: FontWeight.w600,
            ),
          ),
        ],
      ),
      const SizedBox(height: 5),
      InventoryTrack(progress: progress, secondary: secondary),
    ],
  );
}

class InventoryTrack extends StatelessWidget {
  const InventoryTrack({
    super.key,
    required this.progress,
    this.secondary = false,
    this.detail = false,
  });
  final double? progress;
  final bool secondary;
  final bool detail;
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(99),
    child: SizedBox(
      height: detail ? 6 : 4,
      child: LayoutBuilder(
        builder: (context, constraints) => Stack(
          children: [
            Positioned.fill(child: ColoredBox(color: PveTheme.track)),
            SizedBox(
              width: constraints.maxWidth * (normalizedProgress(progress) ?? 0),
              height: detail ? 6 : 4,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: secondary ? PveTheme.memoryTrack : PveTheme.cpuTrack,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class InventorySurface extends StatelessWidget {
  const InventorySurface({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.radius = 16,
  });
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  @override
  Widget build(BuildContext context) => Container(
    width: double.infinity,
    padding: padding,
    decoration: BoxDecoration(
      color: PveTheme.card,
      borderRadius: BorderRadius.circular(radius),
      boxShadow: PveTheme.cardShadow,
    ),
    foregroundDecoration: BoxDecoration(
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(color: inventoryBorder),
    ),
    child: child,
  );
}

class InventoryMetric extends StatelessWidget {
  const InventoryMetric({
    super.key,
    required this.label,
    required this.value,
    required this.description,
    required this.progress,
    this.secondary = false,
  });
  final String label;
  final String value;
  final String description;
  final double? progress;
  final bool secondary;
  @override
  Widget build(BuildContext context) => InventorySurface(
    padding: const EdgeInsets.all(18),
    radius: 16,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          tr(label),
          style: inventoryText(
            12,
            color: PveTheme.secondaryText,
            weight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 34,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              tr(value),
              style: inventoryText(
                28,
                numeric: true,
                height: 34 / 28,
                color: PveTheme.textColor,
                weight: FontWeight.w700,
                letterSpacing: -0.5,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          tr(description),
          style: inventoryText(11, color: PveTheme.secondaryText),
        ),
        const SizedBox(height: 10),
        InventoryTrack(progress: progress, secondary: secondary, detail: true),
      ],
    ),
  );
}

class InventoryMetadataRow extends StatelessWidget {
  const InventoryMetadataRow({
    super.key,
    required this.label,
    required this.value,
  });
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        tr(label),
        style: inventoryText(12.5, color: PveTheme.secondaryText),
      ),
      const SizedBox(width: 20),
      Expanded(
        child: Text(
          label == '所在物理机' || label == '所属连接' || label == '节点'
              ? value
              : tr(value),
          textAlign: TextAlign.right,
          style: inventoryText(
            12.5,
            color: PveTheme.textColor,
            weight: FontWeight.w600,
          ),
        ),
      ),
    ],
  );
}

class InventoryDetailHeading extends StatelessWidget {
  const InventoryDetailHeading({
    super.key,
    required this.title,
    required this.backLabel,
    this.onBack,
  });
  final String title;
  final String backLabel;
  final VoidCallback? onBack;
  @override
  Widget build(BuildContext context) => SizedBox(
    height: 44,
    child: Row(
      children: [
        if (onBack != null) ...[
          Tooltip(
            message: backLabel,
            child: Material(
              color: PveTheme.card,
              borderRadius: BorderRadius.circular(11),
              child: InkWell(
                borderRadius: BorderRadius.circular(11),
                onTap: onBack,
                child: Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(color: PveTheme.cardBorder),
                  ),
                  child: Center(
                    child: PveIcon(
                      PveIconName.arrowLeft,
                      size: 18,
                      color: PveTheme.textColor,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
        ],
        Expanded(
          child: Text(
            tr(title),
            style: inventoryText(
              21,
              weight: FontWeight.w700,
              letterSpacing: -0.3,
            ),
          ),
        ),
      ],
    ),
  );
}

class InventoryButtonContent extends StatelessWidget {
  const InventoryButtonContent({
    super.key,
    required this.icon,
    required this.label,
  });
  final Widget icon;
  final String label;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      icon,
      const SizedBox(width: 7),
      Flexible(child: Text(tr(label))),
    ],
  );
}

ButtonStyle inventoryPrimaryButtonStyle() => FilledButton.styleFrom(
  backgroundColor: PveTheme.darkButton,
  foregroundColor: Colors.white,
  disabledBackgroundColor: PveTheme.subtleSurface,
  disabledForegroundColor: PveTheme.hintText,
  minimumSize: const Size(0, 50),
  padding: const EdgeInsets.symmetric(horizontal: 16),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: inventoryText(14, weight: FontWeight.w600),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
);

ButtonStyle inventorySecondaryButtonStyle({bool danger = false}) =>
    OutlinedButton.styleFrom(
      backgroundColor: PveTheme.card,
      foregroundColor: danger ? PveTheme.offlineText : PveTheme.bodyText,
      disabledForegroundColor: const Color(0xFF94A3B8),
      minimumSize: const Size(0, 48),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
      side: BorderSide(
        color: danger ? const Color(0xFFFECACA) : PveTheme.cardBorder,
      ),
      textStyle: inventoryText(13, weight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
    );

double? normalizedProgress(double? value) =>
    value == null || !value.isFinite || value < 0
    ? null
    : value.clamp(0.0, 1.0);
double? memoryFraction(int? used, int? total) =>
    used == null || used < 0 || total == null || total <= 0
    ? null
    : used / total;
String formatPercent(double? value) {
  final normalized = normalizedProgress(value);
  return normalized == null ? '—' : '${(normalized * 100).toStringAsFixed(0)}%';
}

String formatMemory(int? used, int? total) {
  if (memoryFraction(used, total) == null) return '—';
  return '${formatBytes(used!)} / ${formatBytes(total!)}';
}

String formatBytes(int bytes) {
  const gib = 1024 * 1024 * 1024;
  const mib = 1024 * 1024;
  if (bytes >= gib) return '${(bytes / gib).toStringAsFixed(1)} GiB';
  if (bytes >= mib) return '${(bytes / mib).toStringAsFixed(1)} MiB';
  if (bytes >= 1024) return '${(bytes / 1024).toStringAsFixed(1)} KiB';
  return '$bytes B';
}

String formatMemoryCapacity(int bytes) {
  const gib = 1024 * 1024 * 1024;
  if (bytes > 0 && bytes % gib == 0) return '${bytes ~/ gib} GiB';
  return formatBytes(bytes);
}
