import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import 'inventory_widgets.dart';
import 'pve_icon.dart';
import 'status_badge.dart';

/// Threshold above which inline host chips collapse into a searchable picker
/// sheet so open-source users managing 4–20+ PVE hosts keep a clean header.
const inlineHostChipLimit = 3;

String? hostStatusSummaryText(List<ConnectionOptionViewModel> connections) {
  if (connections.length <= 1) return null;
  final online = connections
      .where((c) => c.status == ConnectionStatus.connected)
      .length;
  final reconnecting = connections
      .where(
        (c) =>
            c.status == ConnectionStatus.reconnecting ||
            c.status == ConnectionStatus.checking,
      )
      .length;
  final auth = connections
      .where(
        (c) =>
            c.status == ConnectionStatus.authenticationRequired ||
            c.status == ConnectionStatus.certificateRequired,
      )
      .length;
  final offline = connections
      .where(
        (c) =>
            c.status == ConnectionStatus.networkUnavailable ||
            c.status == ConnectionStatus.error,
      )
      .length;
  final parts = <String>[
    if (online > 0) '$online 台在线',
    if (reconnecting > 0) '$reconnecting 台重连中',
    if (auth > 0) '$auth 台待验证',
    if (offline > 0) '$offline 台离线',
  ];
  return parts.isEmpty ? '${connections.length} 台主机' : parts.join(' · ');
}

/// Computes aggregate CPU (mean across fresh online hosts) & Memory
/// (total used / total capacity across fresh online hosts). Never fabricates 0%
/// when any scoped live host lacks a valid sample.
({double? cpu, double? memory}) aggregateHostSnapshotMetrics(
  List<HostViewModel> hosts,
  String? selectedConnectionId,
) {
  final scoped = hosts
      .where(
        (h) => selectedConnectionId == null || h.id == selectedConnectionId,
      )
      .toList();
  final live = scoped
      .map((h) => h.live)
      .whereType<HostSnapshot>()
      .where((s) => s.onlineNodeCount > 0)
      .toList();
  if (live.isEmpty) return (cpu: null, memory: null);

  final allHaveCpu = live.every((s) => s.cpuUsage != null);
  final cpu = allHaveCpu
      ? live.map((s) => s.cpuUsage!).reduce((a, b) => a + b) / live.length
      : null;

  final allHaveMem = live.every(
    (s) => s.memoryBytes != null && s.maxMemoryBytes != null,
  );
  double? memory;
  if (allHaveMem) {
    final used = live.fold<int>(0, (sum, s) => sum + s.memoryBytes!);
    final total = live.fold<int>(0, (sum, s) => sum + s.maxMemoryBytes!);
    if (total > 0) memory = used / total;
  }
  return (cpu: cpu, memory: memory);
}

String shortHostEndpoint(String? endpoint) {
  if (endpoint == null || endpoint.isEmpty) return '';
  final uri = Uri.tryParse(endpoint);
  if (uri == null || uri.host.isEmpty) return endpoint;
  return uri.port == 8006 || uri.port == 0
      ? uri.host
      : '${uri.host}:${uri.port}';
}

/// Adaptive host switcher:
/// - 1–3 hosts: inline pill chips for instant 1-tap switching.
/// - 4+ hosts: compact "全部 · N" + searchable host picker button so the bar
///   never degrades into an endless horizontal scroll strip.
class HostSwitcherLine extends StatelessWidget {
  const HostSwitcherLine({
    super.key,
    required this.menuKey,
    required this.connections,
    required this.selectedConnectionId,
    required this.onChanged,
    required this.online,
    this.hosts = const [],
    this.lastUpdatedAt,
    this.countLabelForHost,
    this.resourceCount,
  });

  final Key menuKey;
  final int? resourceCount;
  final List<ConnectionOptionViewModel> connections;
  final List<HostViewModel> hosts;
  final String? selectedConnectionId;
  final ValueChanged<String?> onChanged;
  final bool online;
  final DateTime? lastUpdatedAt;
  final String Function(String connectionId)? countLabelForHost;

  @override
  Widget build(BuildContext context) {
    final summary = hostStatusSummaryText(connections);
    if (connections.length <= inlineHostChipLimit) {
      return InventoryConnectionLine(
        menuKey: menuKey,
        value:
            selectedConnectionId ??
            (connections.length == 1 ? connections.first.id : 'all'),
        items: {
          if (connections.length > 1) 'all': '全部(${connections.length})',
          for (final c in connections)
            c.id: resourceCount == null
                ? c.name
                : '${c.name} · ${countLabelForHost!(c.id).split(' ').first}',
        },
        statuses: {for (final c in connections) c.id: c.status.name},
        allLabel: '全部 · ${resourceCount ?? connections.length}',
        online: online,
        lastUpdatedAt: lastUpdatedAt,
        summaryText: summary,
        onChanged: (value) => onChanged(value == 'all' ? null : value),
      );
    }

    final selectedHost = connections
        .where((c) => c.id == selectedConnectionId)
        .firstOrNull;
    final updatedLabel = _updatedLabel(online, lastUpdatedAt);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          key: menuKey,
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            _SwitcherPill(
              label: '全部 · ${resourceCount ?? connections.length}',
              selected: selectedConnectionId == null,
              onTap: () => onChanged(null),
            ),
            _SwitcherPill(
              key: const ValueKey('host-picker-trigger'),
              label:
                  selectedHost?.name ??
                  (resourceCount == null ? '选择主机' : '选择物理机'),
              selected: selectedHost != null,
              dotColor: selectedHost == null
                  ? null
                  : hostStatusDotColor(selectedHost.status.name),
              trailingIcon: PveIconName.chevronDown,
              onTap: () => showHostPickerSheet(
                context,
                connections: connections,
                hosts: hosts,
                selectedConnectionId: selectedConnectionId,
                onSelected: onChanged,
                countLabelForHost: countLabelForHost,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (summary != null)
              Expanded(
                child: Text(
                  summary,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inventoryText(11, color: PveTheme.secondaryText),
                ),
              )
            else
              const Spacer(),
            const SizedBox(width: 8),
            Text(
              updatedLabel,
              style: inventoryText(11, color: PveTheme.secondaryText),
            ),
          ],
        ),
      ],
    );
  }

  String _updatedLabel(bool online, DateTime? timestamp) {
    if (timestamp == null) return '尚未更新';
    if (!online) return '上次数据 · 待确认';
    final minutes = DateTime.now().difference(timestamp).inMinutes;
    if (minutes < 1) return '刚刚更新';
    if (minutes < 60) return '$minutes 分钟前更新';
    return '${minutes ~/ 60} 小时前更新';
  }
}

class _SwitcherPill extends StatelessWidget {
  const _SwitcherPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.dotColor,
    this.trailingIcon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Color? dotColor;
  final PveIconName? trailingIcon;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Material(
      color: selected ? PveTheme.textColor : Colors.white,
      borderRadius: BorderRadius.circular(999),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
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
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: inventoryText(
                    12,
                    color: selected ? Colors.white : PveTheme.bodyText,
                    weight: selected ? FontWeight.w600 : FontWeight.w500,
                  ),
                ),
              ),
              if (trailingIcon != null) ...[
                const SizedBox(width: 4),
                PveIcon(
                  trailingIcon!,
                  size: 14,
                  color: selected ? Colors.white : PveTheme.secondaryText,
                ),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

Future<void> showHostPickerSheet(
  BuildContext context, {
  required List<ConnectionOptionViewModel> connections,
  required List<HostViewModel> hosts,
  required String? selectedConnectionId,
  required ValueChanged<String?> onSelected,
  String Function(String connectionId)? countLabelForHost,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (sheetContext) => _HostPickerSheet(
      connections: connections,
      hosts: hosts,
      selectedConnectionId: selectedConnectionId,
      countLabelForHost: countLabelForHost,
      onSelected: (id) {
        Navigator.pop(sheetContext);
        onSelected(id);
      },
    ),
  );
}

class _HostPickerSheet extends StatefulWidget {
  const _HostPickerSheet({
    required this.connections,
    required this.hosts,
    required this.selectedConnectionId,
    required this.onSelected,
    this.countLabelForHost,
  });

  final List<ConnectionOptionViewModel> connections;
  final List<HostViewModel> hosts;
  final String? selectedConnectionId;
  final ValueChanged<String?> onSelected;
  final String Function(String connectionId)? countLabelForHost;

  @override
  State<_HostPickerSheet> createState() => _HostPickerSheetState();
}

class _HostPickerSheetState extends State<_HostPickerSheet> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final hostById = {for (final h in widget.hosts) h.id: h};
    final q = _query.trim().toLowerCase();
    final filtered = widget.connections
        .where((c) {
          if (q.isEmpty) return true;
          final endpoint = hostById[c.id]?.endpoint.toLowerCase() ?? '';
          return c.name.toLowerCase().contains(q) || endpoint.contains(q);
        })
        .toList(growable: false);
    final maxHeight = MediaQuery.sizeOf(context).height * 0.72;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: maxHeight),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          12,
          20,
          20 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: PveTheme.cardBorder,
                  borderRadius: BorderRadius.circular(99),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '切换主机（${widget.connections.length}）',
                    style: inventoryText(
                      18,
                      weight: FontWeight.w700,
                      letterSpacing: -0.2,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '关闭',
                  onPressed: () => Navigator.pop(context),
                  icon: const PveIcon(
                    PveIconName.x,
                    size: 18,
                    color: PveTheme.secondaryText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SearchBar(
              controller: _search,
              constraints: const BoxConstraints(minHeight: 44, maxHeight: 44),
              padding: const WidgetStatePropertyAll(
                EdgeInsets.symmetric(horizontal: 10),
              ),
              hintText: '搜索别名、节点名或地址',
              leading: const PveIcon(
                PveIconName.search,
                size: 16,
                color: PveTheme.hintText,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 12),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  _PickerRow(
                    title: '全部主机',
                    subtitle: hostStatusSummaryText(widget.connections) ?? '',
                    selected: widget.selectedConnectionId == null,
                    dotColor: PveTheme.primaryBlue,
                    onTap: () => widget.onSelected(null),
                  ),
                  const Divider(height: 1, color: PveTheme.dividerColor),
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0)
                      const Divider(height: 1, color: PveTheme.dividerColor),
                    _PickerRow(
                      title: filtered[i].name,
                      subtitle: [
                        shortHostEndpoint(hostById[filtered[i].id]?.endpoint),
                        widget.countLabelForHost?.call(filtered[i].id) ?? '',
                      ].where((s) => s.isNotEmpty).join(' · '),
                      selected: widget.selectedConnectionId == filtered[i].id,
                      dotColor: hostStatusDotColor(filtered[i].status.name),
                      trailing: ConnectionStatusBadge(filtered[i].status),
                      onTap: () => widget.onSelected(filtered[i].id),
                    ),
                  ],
                  if (filtered.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 28),
                      child: Text(
                        '没有匹配的主机',
                        textAlign: TextAlign.center,
                        style: inventoryText(13, color: PveTheme.secondaryText),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PickerRow extends StatelessWidget {
  const _PickerRow({
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.dotColor,
    required this.onTap,
    this.trailing,
  });
  final String title;
  final String subtitle;
  final bool selected;
  final Color dotColor;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? PveTheme.primarySoft : Colors.transparent,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: dotColor,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: inventoryText(
                      13.5,
                      weight: FontWeight.w600,
                      color: selected
                          ? PveTheme.primaryBlue
                          : PveTheme.textColor,
                    ),
                  ),
                  if (subtitle.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: inventoryText(
                        11,
                        color: PveTheme.secondaryText,
                        numeric: true,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!],
            if (selected) ...[
              const SizedBox(width: 8),
              const PveIcon(
                PveIconName.check,
                size: 16,
                color: PveTheme.primaryBlue,
              ),
            ],
          ],
        ),
      ),
    ),
  );
}
