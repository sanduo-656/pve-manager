import 'package:flutter/material.dart';

import '../theme/pve_theme.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/host_switcher.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';
import '../widgets/status_badge.dart';

export '../widgets/inventory_widgets.dart'
    show formatPercent, formatMemory, formatBytes;

class ResourceListPane extends StatefulWidget {
  const ResourceListPane({
    super.key,
    required this.resources,
    required this.connections,
    required this.filter,
    required this.onFilterChanged,
    required this.onResourceSelected,
    this.hosts = const [],
    this.physical = false,
    this.selectedResourceId,
    this.state = const PaneStateViewModel(),
    this.partialErrors = const [],
    this.onStateAction,
    this.onRetryPartialErrors,
    this.onRefresh,
    this.lastUpdatedAt,
    this.connectionOnline,
    this.onReconnectConnection,
  });

  final List<ResourceViewModel> resources;
  final List<ConnectionOptionViewModel> connections;
  final List<HostViewModel> hosts;
  final bool physical;
  final ResourceFilterViewModel filter;
  final ValueChanged<ResourceFilterViewModel> onFilterChanged;
  final ValueChanged<ResourceViewModel> onResourceSelected;
  final String? selectedResourceId;
  final PaneStateViewModel state;
  final List<ScopedErrorViewModel> partialErrors;
  final UiAction? onStateAction;
  final UiAction? onRetryPartialErrors;
  final UiAction? onRefresh;
  final DateTime? lastUpdatedAt;
  final bool? connectionOnline;
  final Future<void> Function(String connectionId)? onReconnectConnection;

  @override
  State<ResourceListPane> createState() => _ResourceListPaneState();
}

class _ResourceListPaneState extends State<ResourceListPane> {
  late final TextEditingController _searchController;
  final Set<String> _collapsedHostIds = {};

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController(text: widget.filter.query);
  }

  @override
  void didUpdateWidget(ResourceListPane oldWidget) {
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

  List<ResourceViewModel> get _visibleResources {
    final query = widget.filter.query.trim().toLowerCase();
    return widget.resources
        .where((resource) {
          if (widget.filter.kind != null &&
              resource.kind != widget.filter.kind) {
            return false;
          }
          if (widget.filter.status != null &&
              resource.status != widget.filter.status) {
            return false;
          }
          if (widget.filter.connectionId != null &&
              resource.groupId != widget.filter.connectionId) {
            return false;
          }
          if (query.isEmpty) return true;
          return resource.name.toLowerCase().contains(query) ||
              resource.guestId.toLowerCase().contains(query) ||
              resource.nodeName.toLowerCase().contains(query) ||
              resource.connectionName.toLowerCase().contains(query);
        })
        .toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visibleResources;
    final scoped = widget.resources
        .where(
          (r) =>
              widget.filter.connectionId == null ||
              r.groupId == widget.filter.connectionId,
        )
        .toList();
    final connectionValue =
        widget.filter.connectionId ??
        (widget.connections.length == 1 ? widget.connections.first.id : 'all');
    final online =
        widget.connectionOnline ??
        (widget.state.showsContent &&
            widget.connections.isNotEmpty &&
            !widget.partialErrors.any(
              (e) =>
                  connectionValue == 'all' || e.connectionId == connectionValue,
            ));
    final hostById = {for (final h in widget.hosts) h.id: h};
    final aggregate = aggregateHostSnapshotMetrics(
      widget.hosts,
      widget.filter.connectionId,
    );
    final groupedMode =
        widget.physical ||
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
                    resourceCount: widget.physical
                        ? widget.resources.length
                        : null,
                    menuKey: ValueKey(
                      'connection-${widget.filter.connectionId ?? 'all'}',
                    ),
                    connections: widget.connections,
                    hosts: widget.hosts,
                    selectedConnectionId: widget.filter.connectionId,
                    online: online,
                    lastUpdatedAt: widget.lastUpdatedAt,
                    countLabelForHost: (id) =>
                        '${widget.resources.where((r) => r.groupId == id).length} 台资源',
                    onChanged: (v) => widget.onFilterChanged(
                      v == null
                          ? widget.filter.copyWith(clearConnection: true)
                          : widget.filter.copyWith(connectionId: v),
                    ),
                  ),
                  const SizedBox(height: 14),
                  InventoryOverview(
                    title: widget.physical && widget.filter.connectionId == null
                        ? '${widget.connections.length} 台物理机'
                        : widget.filter.connectionId == null
                        ? (widget.connections.length > 1
                              ? '全部主机 · ${widget.connections.length} 台'
                              : widget.connections.firstOrNull?.name ?? '全部资源')
                        : '${widget.connections.where((c) => c.id == widget.filter.connectionId).map((c) => c.name).firstOrNull ?? '主机'} · 资源',
                    total: scoped.length,
                    unit:
                        widget.physical &&
                            scoped.isNotEmpty &&
                            scoped.every((r) => r.kind == ResourceKind.qemu)
                        ? '台虚拟机'
                        : '台资源',
                    showMetrics: widget.hosts.isNotEmpty,
                    cpuUsage: aggregate.cpu,
                    memoryUsage: aggregate.memory,
                    counts: {
                      '运行中': scoped.where((r) => r.isRunning).length,
                      '已关机': scoped
                          .where((r) => r.status == ResourceStatus.stopped)
                          .length,
                      if (scoped.any((r) => r.status == ResourceStatus.paused))
                        '已暂停': scoped
                            .where((r) => r.status == ResourceStatus.paused)
                            .length,
                      if (scoped.any((r) => r.status == ResourceStatus.unknown))
                        '待确认': scoped
                            .where((r) => r.status == ResourceStatus.unknown)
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
                    hintText: '搜索名称、VMID 或主机别名',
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
                    onChanged: (v) => widget.onFilterChanged(
                      widget.filter.copyWith(query: v),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    key: ValueKey('kind-${widget.filter.kind?.name ?? 'all'}'),
                    children: [
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: [
                              InventoryTypeButton(
                                label: '全部',
                                width: 54,
                                selected: widget.filter.kind == null,
                                onPressed: () => widget.onFilterChanged(
                                  widget.filter.copyWith(clearKind: true),
                                ),
                              ),
                              const SizedBox(width: 6),
                              InventoryTypeButton(
                                label: '虚拟机',
                                width: 64,
                                selected:
                                    widget.filter.kind == ResourceKind.qemu,
                                onPressed: () => widget.onFilterChanged(
                                  widget.filter.copyWith(
                                    kind: ResourceKind.qemu,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              InventoryTypeButton(
                                label: '容器',
                                width: 54,
                                selected:
                                    widget.filter.kind == ResourceKind.lxc,
                                onPressed: () => widget.onFilterChanged(
                                  widget.filter.copyWith(
                                    kind: ResourceKind.lxc,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      InventoryFilterMenu(
                        key: ValueKey(
                          'status-${widget.filter.status?.name ?? 'all'}',
                        ),
                        label: '状态筛选',
                        value: widget.filter.status?.name ?? 'all',
                        icon: PveIconName.slidersHorizontal,
                        items: const {
                          'all': '状态',
                          'running': '运行中',
                          'stopped': '已关机',
                          'paused': '已暂停',
                          'unknown': '待确认',
                        },
                        onChanged: (v) => widget.onFilterChanged(
                          v == 'all'
                              ? widget.filter.copyWith(clearStatus: true)
                              : widget.filter.copyWith(
                                  status: ResourceStatus.values.byName(v),
                                ),
                        ),
                      ),
                    ],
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
          if (!widget.state.showsContent ||
              (visible.isEmpty &&
                  !(widget.physical &&
                      widget.connections.isNotEmpty &&
                      widget.filter.query.isEmpty &&
                      widget.filter.kind == null &&
                      widget.filter.status == null)))
            SliverFillRemaining(
              hasScrollBody: false,
              child: PaneStateView(
                state: widget.state.showsContent
                    ? _emptyState(scoped)
                    : widget.state,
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
            if (widget.filter.connectionId == null &&
                groupedMode &&
                widget.connections.length > inlineHostChipLimit)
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
                          for (final host in widget.connections.where(
                            (h) =>
                                widget.filter.connectionId == null ||
                                h.id == widget.filter.connectionId,
                          ))
                            _ResourceHostGroup(
                              host: host,
                              idle:
                                  widget.physical &&
                                  !widget.resources.any(
                                    (r) => r.groupId == host.id,
                                  ),
                              hostModel: hostById[host.id],
                              resources: visible
                                  .where((r) => r.groupId == host.id)
                                  .toList(),
                              collapsed: _collapsedHostIds.contains(host.id),
                              onToggleCollapse: () => setState(() {
                                if (!_collapsedHostIds.add(host.id)) {
                                  _collapsedHostIds.remove(host.id);
                                }
                              }),
                              selectedId: widget.selectedResourceId,
                              onSelect: widget.onResourceSelected,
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
                                _ResourceRow(
                                  resource: visible[index],
                                  showHostName:
                                      widget.connections.length > 1 &&
                                      widget.filter.connectionId == null,
                                  selected:
                                      visible[index].id ==
                                      widget.selectedResourceId,
                                  onTap: () =>
                                      widget.onResourceSelected(visible[index]),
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
                  '显示 ${visible.length} / ${scoped.length} 台资源',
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

  PaneStateViewModel _emptyState(List<ResourceViewModel> scoped) {
    if (widget.filter.connectionId != null) {
      final selected = widget.connections
          .where((c) => c.id == widget.filter.connectionId)
          .firstOrNull;
      if (selected != null &&
          selected.status == ConnectionStatus.networkUnavailable) {
        return const PaneStateViewModel.error(
          title: '主机离线',
          message: '此主机暂时无法连接，可单独重试。',
        );
      }
      if (selected != null &&
          selected.status == ConnectionStatus.reconnecting) {
        return const PaneStateViewModel.loading(message: '正在重连此主机…');
      }
      if (selected != null &&
          selected.status == ConnectionStatus.authenticationRequired) {
        return const PaneStateViewModel.authenticationRequired(
          message: '此主机需要登录后才能加载资源。',
        );
      }
    }
    return PaneStateViewModel.empty(
      title: widget.resources.isEmpty ? '暂无资源' : '没有匹配项',
      message: widget.resources.isEmpty
          ? '连接 PVE 后，QEMU 虚拟机与 LXC 容器会显示在这里。'
          : '请调整搜索内容或筛选条件。',
    );
  }
}

class _ResourceHostGroup extends StatelessWidget {
  const _ResourceHostGroup({
    required this.host,
    required this.idle,
    required this.resources,
    required this.selectedId,
    required this.onSelect,
    required this.collapsed,
    required this.onToggleCollapse,
    this.hostModel,
    this.onRetry,
  });

  final ConnectionOptionViewModel host;
  final bool idle;
  final HostViewModel? hostModel;
  final List<ResourceViewModel> resources;
  final String? selectedId;
  final ValueChanged<ResourceViewModel> onSelect;
  final bool collapsed;
  final VoidCallback onToggleCollapse;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final endpoint = shortHostEndpoint(hostModel?.endpoint);
    final subtitle = [
      if (endpoint.isNotEmpty && endpoint != host.name) endpoint,
      '${resources.length} 台资源',
    ].join(' · ');
    final strip = _hostStrip(host.status, hostModel?.lastUpdatedAt);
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
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: inventoryText(
                                  16,
                                  weight: FontWeight.w700,
                                  color: PveTheme.textColor,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                subtitle,
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: inventoryText(
                                  11,
                                  color: PveTheme.secondaryText,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (MediaQuery.textScalerOf(context).scale(12) < 20)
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
                              color:
                                  host.status == ConnectionStatus.reconnecting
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
              if (strip != null)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 7,
                  ),
                  color: strip.bg,
                  child: Row(
                    children: [
                      Container(
                        width: 5,
                        height: 5,
                        decoration: BoxDecoration(
                          color: strip.dot,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          strip.text,
                          style: inventoryText(11, color: strip.fg),
                        ),
                      ),
                    ],
                  ),
                ),
              if (!collapsed) ...[
                for (var i = 0; i < resources.length; i++) ...[
                  const Divider(height: 1, color: PveTheme.dividerColor),
                  _ResourceRow(
                    resource: resources[i],
                    showHostName: false,
                    dimmed: host.status != ConnectionStatus.connected,
                    selected: resources[i].id == selectedId,
                    onTap: () => onSelect(resources[i]),
                  ),
                ],
                if (resources.isEmpty) ...[
                  const Divider(height: 1, color: PveTheme.dividerColor),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Text(
                      host.status == ConnectionStatus.networkUnavailable
                          ? '主机离线，暂无缓存资源'
                          : host.status == ConnectionStatus.reconnecting
                          ? '正在重连，请稍候…'
                          : idle
                          ? '暂无虚拟机或容器 · 当前空闲'
                          : '暂无匹配资源',
                      style: inventoryText(12, color: PveTheme.secondaryText),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );
  }

  ({String text, Color bg, Color fg, Color dot})? _hostStrip(
    ConnectionStatus status,
    DateTime? updatedAt,
  ) {
    final time = updatedAt == null
        ? ''
        : ' · 显示 ${updatedAt.hour.toString().padLeft(2, '0')}:${updatedAt.minute.toString().padLeft(2, '0')} 缓存';
    return switch (status) {
      ConnectionStatus.reconnecting => (
        text: '正在自动重连…$time',
        bg: PveTheme.infoSoft,
        fg: PveTheme.infoText,
        dot: PveTheme.infoDot,
      ),
      ConnectionStatus.networkUnavailable => (
        text: '暂时无法连接，不影响其他主机$time',
        bg: PveTheme.offlineSoft,
        fg: PveTheme.offlineText,
        dot: PveTheme.offlineDot,
      ),
      ConnectionStatus.authenticationRequired => (
        text: '需要重新登录才能同步此主机',
        bg: PveTheme.warnSoft,
        fg: PveTheme.warnText,
        dot: PveTheme.warnDot,
      ),
      ConnectionStatus.certificateRequired => (
        text: '服务器证书待确认',
        bg: PveTheme.warnSoft,
        fg: PveTheme.warnText,
        dot: PveTheme.warnDot,
      ),
      ConnectionStatus.error => (
        text: '同步异常，可点击右上角重试',
        bg: PveTheme.offlineSoft,
        fg: PveTheme.offlineText,
        dot: PveTheme.offlineDot,
      ),
      _ => null,
    };
  }
}

class _ResourceRow extends StatelessWidget {
  const _ResourceRow({
    required this.resource,
    required this.selected,
    required this.onTap,
    this.showHostName = true,
    this.dimmed = false,
  });
  final ResourceViewModel resource;
  final bool selected;
  final VoidCallback onTap;
  final bool showHostName;
  final bool dimmed;

  @override
  Widget build(BuildContext context) {
    final kindLabel = resource.kind == ResourceKind.qemu ? '虚拟机' : '容器';
    final meta = showHostName
        ? '${resource.connectionName} · ${resource.guestId} · ${resource.nodeName} · $kindLabel'
        : '${resource.guestId} · ${resource.nodeName} · $kindLabel';
    return Opacity(
      opacity: dimmed ? 0.72 : 1,
      child: Material(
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
                    InventoryIcon(
                      icon: resource.kind == ResourceKind.qemu
                          ? PveIconName.monitor
                          : PveIconName.box,
                      secondary: resource.kind == ResourceKind.lxc,
                      size: 36,
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            resource.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: inventoryText(
                              13.5,
                              color: PveTheme.textColor,
                              weight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            meta,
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
                    ResourceStatusBadge(resource.status, compact: true),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: InventoryUsage(
                        label: 'CPU',
                        value: formatPercent(resource.cpuUsage),
                        progress: resource.cpuUsage,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: InventoryUsage(
                        label: '内存',
                        value: formatPercent(
                          memoryFraction(
                            resource.memoryUsedBytes,
                            resource.memoryTotalBytes,
                          ),
                        ),
                        progress: memoryFraction(
                          resource.memoryUsedBytes,
                          resource.memoryTotalBytes,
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
      ),
    );
  }
}
