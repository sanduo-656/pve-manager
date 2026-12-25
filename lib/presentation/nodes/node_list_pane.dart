import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/host_switcher.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';
import '../widgets/status_badge.dart';

class NodeListPane extends StatefulWidget {
  const NodeListPane({
    super.key,
    required this.nodes,
    required this.connections,
    required this.filter,
    required this.onFilterChanged,
    required this.onNodeSelected,
    this.hosts = const [],
    this.selectedNodeId,
    this.state = const PaneStateViewModel(),
    this.partialErrors = const [],
    this.onStateAction,
    this.onRetryPartialErrors,
    this.onRefresh,
    this.lastUpdatedAt,
    this.connectionOnline,
    this.onReconnectConnection,
  });

  final List<NodeViewModel> nodes;
  final List<ConnectionOptionViewModel> connections;
  final List<HostViewModel> hosts;
  final NodeFilterViewModel filter;
  final ValueChanged<NodeFilterViewModel> onFilterChanged;
  final ValueChanged<NodeViewModel> onNodeSelected;
  final String? selectedNodeId;
  final PaneStateViewModel state;
  final List<ScopedErrorViewModel> partialErrors;
  final UiAction? onStateAction;
  final UiAction? onRetryPartialErrors;
  final UiAction? onRefresh;
  final DateTime? lastUpdatedAt;
  final bool? connectionOnline;
  final Future<void> Function(String connectionId)? onReconnectConnection;

  @override
  State<NodeListPane> createState() => _NodeListPaneState();
}

class _NodeListPaneState extends State<NodeListPane> {
  late final TextEditingController _searchController;
  final Set<String> _collapsedHostIds = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.filter.query);
  }

  @override
  void didUpdateWidget(NodeListPane oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.filter.query != widget.filter.query &&
        _searchController.text != widget.filter.query) {
      _searchController.value = TextEditingValue(
        text: widget.filter.query,
        selection: TextSelection.collapsed(offset: widget.filter.query.length),
      );
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<NodeViewModel> get _visibleNodes {
    final query = widget.filter.query.trim().toLowerCase();
    return widget.nodes
        .where((node) {
          if (widget.filter.connectionId != null &&
              widget.filter.connectionId != node.connectionId) {
            return false;
          }
          if (query.isEmpty) return true;
          return node.name.toLowerCase().contains(query) ||
              node.connectionName.toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleNodes;
    final scoped = widget.nodes
        .where(
          (n) =>
              widget.filter.connectionId == null ||
              n.connectionId == widget.filter.connectionId,
        )
        .toList();
    final value =
        widget.filter.connectionId ??
        (widget.connections.length == 1 ? widget.connections.first.id : 'all');
    final online =
        widget.connectionOnline ??
        (widget.state.showsContent &&
            widget.connections.isNotEmpty &&
            !widget.partialErrors.any(
              (e) => value == 'all' || e.connectionId == value,
            ));
    final hostById = {for (final h in widget.hosts) h.id: h};
    final aggregate = aggregateHostSnapshotMetrics(
      widget.hosts,
      widget.filter.connectionId,
    );
    final groupedMode =
        widget.filter.connectionId == null && widget.connections.length > 1;
    final allCollapsed =
        widget.connections.isNotEmpty &&
        widget.connections.every((c) => _collapsedHostIds.contains(c.id));

    return RefreshIndicator(
      onRefresh: () async => widget.onRefresh?.call(),
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  HostSwitcherLine(
                    menuKey: ValueKey(
                      'node-connection-${widget.filter.connectionId ?? 'all'}',
                    ),
                    connections: widget.connections,
                    hosts: widget.hosts,
                    selectedConnectionId: widget.filter.connectionId,
                    online: online,
                    lastUpdatedAt: widget.lastUpdatedAt,
                    countLabelForHost: (id) =>
                        '${widget.nodes.where((n) => n.connectionId == id).length} 个节点',
                    onChanged: (v) => widget.onFilterChanged(
                      v == null
                          ? widget.filter.copyWith(clearConnection: true)
                          : widget.filter.copyWith(connectionId: v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InventoryOverview(
                    title: widget.filter.connectionId == null
                        ? (widget.connections.length > 1
                              ? '全部主机 · ${widget.connections.length} 台'
                              : widget.connections.firstOrNull?.name ?? '宿主节点')
                        : '${widget.connections.where((c) => c.id == widget.filter.connectionId).map((c) => c.name).firstOrNull ?? '主机'} · 节点',
                    unit: '个节点',
                    total: scoped.length,
                    showMetrics: widget.hosts.isNotEmpty,
                    cpuUsage: aggregate.cpu,
                    memoryUsage: aggregate.memory,
                    counts: {
                      '在线': scoped.where((n) => n.isOnline).length,
                      '离线': scoped
                          .where((n) => n.status == NodeStatus.offline)
                          .length,
                      if (scoped.any((n) => n.status == NodeStatus.unknown))
                        '待确认': scoped
                            .where((n) => n.status == NodeStatus.unknown)
                            .length,
                    },
                  ),
                  const SizedBox(height: 14),
                  SearchBar(
                    controller: _searchController,
                    constraints: const BoxConstraints(
                      minHeight: 44,
                      maxHeight: 44,
                    ),
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 10),
                    ),
                    textStyle: WidgetStatePropertyAll(inventoryText(13)),
                    hintStyle: WidgetStatePropertyAll(
                      inventoryText(13, color: PveTheme.hintText),
                    ),
                    hintText: '搜索节点名或主机别名',
                    leading: const Padding(
                      padding: EdgeInsets.only(left: 4),
                      child: PveIcon(
                        PveIconName.search,
                        size: 17,
                        color: PveTheme.hintText,
                      ),
                    ),
                    trailing: [
                      if (widget.filter.query.isNotEmpty)
                        IconButton(
                          tooltip: '清除搜索',
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints.tightFor(
                            width: 28,
                            height: 32,
                          ),
                          onPressed: () {
                            _searchController.clear();
                            widget.onFilterChanged(
                              widget.filter.copyWith(query: ''),
                            );
                          },
                          icon: const PveIcon(
                            PveIconName.x,
                            size: 16,
                            color: PveTheme.secondaryText,
                          ),
                        ),
                    ],
                    onChanged: (q) => widget.onFilterChanged(
                      widget.filter.copyWith(query: q),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (widget.partialErrors.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: PartialErrorBanner(
                  errors: widget.partialErrors,
                  onRetry: widget.onRetryPartialErrors,
                ),
              ),
            ),
          if (!widget.state.showsContent || visible.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: PaneStateView(
                state: _emptyState(),
                onAction:
                    widget.state.showsContent &&
                        widget.filter.connectionId != null
                    ? () => widget.onReconnectConnection?.call(
                        widget.filter.connectionId!,
                      )
                    : widget.onStateAction,
              ),
            )
          else ...[
            if (groupedMode && widget.connections.length > inlineHostChipLimit)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                  child: Row(
                    children: [
                      Text(
                        '${widget.connections.length} 台主机分组',
                        style: inventoryText(
                          11.5,
                          color: PveTheme.secondaryText,
                          weight: FontWeight.w500,
                        ),
                      ),
                      const Spacer(),
                      TextButton(
                        style: TextButton.styleFrom(
                          minimumSize: const Size(0, 32),
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                        ),
                        onPressed: () => setState(() {
                          if (allCollapsed) {
                            _collapsedHostIds.clear();
                          } else {
                            _collapsedHostIds.addAll(
                              widget.connections.map((c) => c.id),
                            );
                          }
                        }),
                        child: Text(
                          allCollapsed ? '全部展开' : '全部折叠',
                          style: inventoryText(
                            11.5,
                            color: PveTheme.primaryBlue,
                            weight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: groupedMode
                    ? Column(
                        children: [
                          for (final host in widget.connections)
                            _NodeHostGroup(
                              host: host,
                              hostModel: hostById[host.id],
                              nodes: visible
                                  .where((n) => n.connectionId == host.id)
                                  .toList(),
                              collapsed: _collapsedHostIds.contains(host.id),
                              onToggleCollapse: () => setState(() {
                                if (!_collapsedHostIds.add(host.id)) {
                                  _collapsedHostIds.remove(host.id);
                                }
                              }),
                              selectedId: widget.selectedNodeId,
                              onSelect: widget.onNodeSelected,
                              onRetry: widget.onReconnectConnection == null
                                  ? null
                                  : () =>
                                        widget.onReconnectConnection!(host.id),
                            ),
                        ],
                      )
                    : InventorySurface(
                        padding: EdgeInsets.zero,
                        radius: 16,
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: Column(
                            children: [
                              for (
                                var index = 0;
                                index < visible.length;
                                index++
                              ) ...[
                                if (index > 0)
                                  const Divider(
                                    height: 1,
                                    thickness: 1,
                                    color: PveTheme.dividerColor,
                                  ),
                                _NodeRow(
                                  node: visible[index],
                                  selected:
                                      visible[index].id ==
                                      widget.selectedNodeId,
                                  onTap: () =>
                                      widget.onNodeSelected(visible[index]),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Text(
                  '显示 ${visible.length} / ${scoped.length} 个节点',
                  textAlign: TextAlign.center,
                  style: inventoryText(11, color: PveTheme.secondaryText),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  PaneStateViewModel _emptyState() {
    if (!widget.state.showsContent) return widget.state;
    final selected = widget.connections
        .where((c) => c.id == widget.filter.connectionId)
        .firstOrNull;
    if (selected?.status == ConnectionStatus.networkUnavailable) {
      return const PaneStateViewModel.error(
        title: '主机离线',
        message: '此主机暂时无法连接，可单独重试。',
      );
    }
    if (selected?.status == ConnectionStatus.reconnecting) {
      return const PaneStateViewModel.loading(message: '正在重连此主机…');
    }
    if (selected?.status == ConnectionStatus.authenticationRequired) {
      return const PaneStateViewModel.authenticationRequired(
        message: '此主机需要登录后才能加载节点。',
      );
    }
    return PaneStateViewModel.empty(
      title: widget.nodes.isEmpty ? '暂无节点' : '没有匹配项',
      message: widget.nodes.isEmpty ? '连接 PVE 后，宿主节点会显示在这里。' : '请调整搜索内容或连接筛选。',
    );
  }
}

class _NodeHostGroup extends StatelessWidget {
  const _NodeHostGroup({
    required this.host,
    required this.nodes,
    required this.selectedId,
    required this.onSelect,
    required this.collapsed,
    required this.onToggleCollapse,
    this.hostModel,
    this.onRetry,
  });

  final ConnectionOptionViewModel host;
  final HostViewModel? hostModel;
  final List<NodeViewModel> nodes;
  final String? selectedId;
  final ValueChanged<NodeViewModel> onSelect;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final endpoint = shortHostEndpoint(hostModel?.endpoint);
    final subtitle = [
      if (endpoint.isNotEmpty && endpoint != host.name) endpoint,
      '${nodes.length} 个节点',
    ].join(' · ');
    final isOffline = host.status == ConnectionStatus.networkUnavailable;
    final isReconnecting = host.status == ConnectionStatus.reconnecting;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InventorySurface(
        padding: EdgeInsets.zero,
        radius: 16,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Column(
            children: [
              Material(
                color: const Color(0xFFFAFBFD),
                child: InkWell(
                  onTap: onToggleCollapse,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 8, 11),
                    child: Row(
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            color: hostStatusDotColor(host.status.name),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 9),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                host.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inventoryText(
                                  13,
                                  weight: FontWeight.w700,
                                  color: PveTheme.textColor,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                subtitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inventoryText(
                                  11,
                                  numeric: true,
                                  color: PveTheme.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        ConnectionStatusBadge(host.status),
                        if (onRetry != null)
                          IconButton(
                            tooltip: '重试 ${host.name}',
                            constraints: const BoxConstraints.tightFor(
                              width: 32,
                              height: 32,
                            ),
                            padding: EdgeInsets.zero,
                            onPressed: onRetry,
                            icon: PveIcon(
                              PveIconName.refreshCw,
                              size: 15,
                              color: isReconnecting
                                  ? PveTheme.primaryBlue
                                  : PveTheme.secondaryText,
                            ),
                          ),
                        RotatedBox(
                          quarterTurns: collapsed ? 3 : 0,
                          child: const PveIcon(
                            PveIconName.chevronDown,
                            size: 16,
                            color: PveTheme.hintText,
                          ),
                        ),
                        const SizedBox(width: 4),
                      ],
                    ),
                  ),
                ),
              ),
              if (!collapsed) ...[
                if (nodes.isEmpty && (isOffline || isReconnecting))
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    color: isOffline
                        ? PveTheme.offlineSoft
                        : PveTheme.infoSoft,
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isOffline ? '暂时无法连接此主机' : '正在自动重连此主机…',
                                style: inventoryText(
                                  12,
                                  weight: FontWeight.w600,
                                  color: isOffline
                                      ? PveTheme.offlineText
                                      : PveTheme.infoText,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                isOffline
                                    ? '请检查局域网或 VPN，不影响其他主机'
                                    : '网络恢复后将自动刷新节点数据',
                                style: inventoryText(
                                  11,
                                  color: isOffline
                                      ? PveTheme.offlineText
                                      : PveTheme.infoText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (onRetry != null && isOffline) ...[
                          const SizedBox(width: 10),
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 34),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                              ),
                              backgroundColor: Colors.white,
                              foregroundColor: PveTheme.offlineText,
                              side: const BorderSide(color: Color(0xFFFECACA)),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            onPressed: onRetry,
                            icon: const PveIcon(
                              PveIconName.refreshCw,
                              size: 13,
                              color: PveTheme.offlineText,
                            ),
                            label: Text(
                              '重试',
                              style: inventoryText(
                                11.5,
                                weight: FontWeight.w600,
                                color: PveTheme.offlineText,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  )
                else ...[
                  for (var i = 0; i < nodes.length; i++) ...[
                    const Divider(height: 1, color: PveTheme.dividerColor),
                    _NodeRow(
                      node: nodes[i],
                      selected: nodes[i].id == selectedId,
                      onTap: () => onSelect(nodes[i]),
                    ),
                  ],
                  if (nodes.isEmpty) ...[
                    const Divider(height: 1, color: PveTheme.dividerColor),
                    Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        '暂无匹配节点',
                        style: inventoryText(12, color: PveTheme.secondaryText),
                      ),
                    ),
                  ],
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _NodeRow extends StatelessWidget {
  const _NodeRow({
    required this.node,
    required this.selected,
    required this.onTap,
  });
  final NodeViewModel node;
  final bool selected;
  final VoidCallback onTap;

  String _uptimeText(Duration? uptime) {
    if (uptime == null) return '';
    final days = uptime.inDays;
    final hours = uptime.inHours.remainder(24);
    if (days > 0) return ' · 已运行 $days 天';
    if (hours > 0) return ' · 已运行 $hours 小时';
    return ' · 已运行 ${uptime.inMinutes} 分钟';
  }

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? PveTheme.primarySoft : Colors.white,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const InventoryIcon(icon: PveIconName.server, size: 36),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        node.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inventoryText(
                          13.5,
                          numeric: true,
                          color: PveTheme.textColor,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${node.connectionName}${_uptimeText(node.uptime)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: inventoryText(
                          11,
                          color: PveTheme.secondaryText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                NodeStatusBadge(node.status, compact: true),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: InventoryUsage(
                    label: 'CPU',
                    value: formatPercent(node.cpuUsage),
                    progress: node.cpuUsage,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: InventoryUsage(
                    label: '内存',
                    value: formatPercent(
                      memoryFraction(
                        node.memoryUsedBytes,
                        node.memoryTotalBytes,
                      ),
                    ),
                    progress: memoryFraction(
                      node.memoryUsedBytes,
                      node.memoryTotalBytes,
                    ),
                    secondary: true,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}
