import 'package:pve_manager/app/l10n.dart';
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
    final aggregate = aggregateHostSnapshotMetrics(
      widget.hosts,
      widget.filter.connectionId,
    );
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
                  InventoryOverview(
                    title: '物理机总数',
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
                    hintText: tr('搜索节点名或主机别名'),
                    leading: Padding(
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
                          tooltip: tr('清除搜索'),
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
                          icon: PveIcon(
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
            SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverList.list(
                children: [
                  for (final node in visible)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: _NodeRow(
                          node: node,
                          selected: node.id == widget.selectedNodeId,
                          onTap: () => widget.onNodeSelected(node),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 24),
                child: Text(
                  tr('显示 ${visible.length} / ${scoped.length} 个节点'),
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
    if (days > 0) return '已运行 $days 天';
    if (hours > 0) return '已运行 $hours 小时';
    return '已运行 ${uptime.inMinutes} 分钟';
  }

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? PveTheme.selected : PveTheme.card,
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
                      Wrap(
                        spacing: 6,
                        runSpacing: 3,
                        children: [
                          Text(
                            node.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inventoryText(
                              16,
                              color: PveTheme.textColor,
                              weight: FontWeight.w700,
                            ),
                          ),
                          if (node.guestCount != null)
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: PveTheme.primarySoft,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 5,
                                  vertical: 2,
                                ),
                                child: Text(
                                  tr(
                                    node.guestCount == 0
                                        ? '空闲 · 0 台'
                                        : '${node.guestCount} 台${node.hasContainers ? '虚拟机 / 容器' : '虚拟机'}',
                                  ),
                                  style: inventoryText(
                                    11,
                                    color: PveTheme.primaryBlue,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        tr(
                          [
                            if (node.hasAlias) node.name,
                            if (node.status == NodeStatus.offline)
                              '点击查看 WOL 唤醒'
                            else
                              _uptimeText(node.uptime),
                          ].where((s) => s.isNotEmpty).join(' · '),
                        ),
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: inventoryText(11, color: PveTheme.secondaryText),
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
