import 'package:pve_manager/app/l10n.dart';
import '../../app/preferences.dart';
import '../widgets/workbench_controls.dart';
import 'package:flutter/material.dart';

import '../../features/nodes/domain/pve_node_metrics.dart';
import 'node_monitoring_pane.dart';
import 'node_monitoring_state.dart';
import '../theme/pve_theme.dart';
import '../widgets/inventory_widgets.dart';
import '../widgets/pve_icon.dart';
import '../view_models.dart';
import '../widgets/feedback_views.dart';
import '../widgets/status_badge.dart';

class NodeDetailPane extends StatelessWidget {
  const NodeDetailPane({
    super.key,
    required this.node,
    this.wakeId,
    this.guests = const [],
    this.onGuestSelected,
    this.onBack,
    this.onShutdown,
    this.onReboot,
    this.monitoring,
    this.onMonitoringTimeframeChanged,
    this.onRefreshMonitoring,
  });

  final NodeViewModel? node;
  final String? wakeId;
  final List<ResourceViewModel> guests;
  final ValueChanged<ResourceViewModel>? onGuestSelected;
  final VoidCallback? onBack;
  final NodeAction? onShutdown;
  final NodeAction? onReboot;
  final NodeMonitoringState? monitoring;
  final ValueChanged<PveNodeTimeframe>? onMonitoringTimeframeChanged;
  final VoidCallback? onRefreshMonitoring;

  @override
  Widget build(BuildContext context) {
    final current = node;
    if (current == null) {
      return const PaneStateView(
        state: PaneStateViewModel.empty(
          title: '选择节点',
          message: '从列表中选择一个 PVE 宿主节点查看详情。',
        ),
      );
    }
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(22, 12, 22, 24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 960),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InventoryDetailHeading(
                title: '节点详情',
                backLabel: '返回节点列表',
                onBack: onBack,
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  const InventoryIcon(
                    icon: PveIconName.server,
                    size: 54,
                    detail: true,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          current.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: inventoryText(
                            22,
                            weight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            NodeStatusBadge(current.status),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                tr(
                                  current.hasAlias
                                      ? current.name
                                      : 'Proxmox VE 宿主节点',
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: inventoryText(
                                  12,
                                  color: PveTheme.secondaryText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              if (wakeId != null && current.status != NodeStatus.online)
                _WakePanel(key: ValueKey(wakeId), id: wakeId!, offline: true),
              if (onGuestSelected != null &&
                  current.status == NodeStatus.online) ...[
                _NodeMetrics(node: current),
                if (wakeId != null)
                  _WakePanel(
                    key: ValueKey(wakeId),
                    id: wakeId!,
                    offline: false,
                  ),
                const SizedBox(height: 12),
                InventorySurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr('本机上的虚拟机 / 容器（${guests.length}）'),
                        style: inventoryText(14, weight: FontWeight.w600),
                      ),
                      if (guests.isEmpty) Text(tr('暂无虚拟机或容器')),
                      for (final guest in guests)
                        InkWell(
                          onTap: () => onGuestSelected!(guest),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Row(
                              children: [
                                if (MediaQuery.textScalerOf(context).scale(12) <
                                    20) ...[
                                  InventoryIcon(
                                    icon: guest.kind == ResourceKind.qemu
                                        ? PveIconName.monitor
                                        : PveIconName.box,
                                    size: 32,
                                  ),
                                  const SizedBox(width: 10),
                                ],
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        guest.name,
                                        style: inventoryText(14),
                                      ),
                                      Text(
                                        tr(
                                          '${guest.kind == ResourceKind.qemu ? 'VM' : 'CT'} ${guest.guestId} · CPU ${formatPercent(guest.cpuUsage)} · 内存 ${formatPercent(memoryFraction(guest.memoryUsedBytes, guest.memoryTotalBytes))}',
                                        ),
                                        style: inventoryText(
                                          11,
                                          color: PveTheme.secondaryText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                ResourceStatusBadge(
                                  guest.status,
                                  compact: true,
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (wakeId == null || current.isOnline) ...[
                if (monitoring != null) ...[
                  if (!current.capabilities.canAudit || !current.isOnline) ...[
                    _MonitoringAvailability(node: current),
                    const SizedBox(height: 12),
                  ],
                  NodeMonitoringPane(
                    state: monitoring!,
                    onTimeframeChanged:
                        current.capabilities.canAudit && current.isOnline
                        ? onMonitoringTimeframeChanged
                        : null,
                    onRefresh: current.capabilities.canAudit && current.isOnline
                        ? onRefreshMonitoring
                        : null,
                  ),
                ] else if (onGuestSelected == null)
                  _NodeMetrics(node: current),

                const SizedBox(height: 22),
                InventorySurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        tr('基本信息'),
                        style: inventoryText(
                          14,
                          color: PveTheme.textColor,
                          weight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 15),
                      InventoryMetadataRow(label: '节点', value: current.name),
                      const SizedBox(height: 15),
                      if (current.hasAlias) ...[
                        InventoryMetadataRow(
                          label: '所属连接',
                          value: current.connectionName,
                        ),
                        const SizedBox(height: 15),
                      ],
                      InventoryMetadataRow(
                        label: '运行时间',
                        value: _formatDuration(current.uptime),
                      ),
                    ],
                  ),
                ),
                if (current.operationMessage case final message?) ...[
                  const SizedBox(height: 16),
                  OperationNotice(message: message),
                ],
                const SizedBox(height: 22),
                InventorySurface(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          PveIcon(
                            PveIconName.power,
                            size: 17,
                            color: PveTheme.offlineText,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            tr('节点电源管理'),
                            style: inventoryText(
                              14,
                              color: PveTheme.textColor,
                              weight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      Text(
                        tr('节点关机或重启会影响其上运行的全部虚拟机与容器。'),
                        style: inventoryText(11),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: inventorySecondaryButtonStyle(
                                danger: true,
                              ),
                              onPressed:
                                  _canOperate(current) && onShutdown != null
                                  ? () => showNodeNameConfirmation(
                                      context,
                                      node: current,
                                      action: NodePowerAction.shutdown,
                                      onConfirmed: () => onShutdown!(current),
                                    )
                                  : null,
                              child: InventoryButtonContent(
                                icon:
                                    current.activeAction ==
                                        NodePowerAction.shutdown
                                    ? const _NodeActionSpinner()
                                    : const PveIcon(
                                        PveIconName.power,
                                        size: 17,
                                      ),
                                label: '关闭节点',
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: OutlinedButton(
                              style: inventorySecondaryButtonStyle(),
                              onPressed:
                                  _canOperate(current) && onReboot != null
                                  ? () => showNodeNameConfirmation(
                                      context,
                                      node: current,
                                      action: NodePowerAction.reboot,
                                      onConfirmed: () => onReboot!(current),
                                    )
                                  : null,
                              child: InventoryButtonContent(
                                icon:
                                    current.activeAction ==
                                        NodePowerAction.reboot
                                    ? const _NodeActionSpinner()
                                    : const PveIcon(
                                        PveIconName.rotateCw,
                                        size: 17,
                                      ),
                                label: '重启节点',
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  bool _canOperate(NodeViewModel node) =>
      node.isOnline && node.capabilities.canPower && !node.isBusy;
}

class _MonitoringAvailability extends StatelessWidget {
  const _MonitoringAvailability({required this.node});

  final NodeViewModel node;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Text(
        tr(
          !node.capabilities.canAudit
              ? '当前账号没有节点监控权限，需要 Sys.Audit 权限。'
              : node.status == NodeStatus.offline
              ? '节点当前离线，监控暂停更新；已有数据仅供参考。'
              : '节点状态未知，监控暂停更新；已有数据仅供参考。',
        ),
        style: inventoryText(12, color: colors.onSurfaceVariant),
      ),
    );
  }
}

class _NodeMetrics extends StatelessWidget {
  const _NodeMetrics({required this.node});
  final NodeViewModel node;
  @override
  Widget build(BuildContext context) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: InventoryMetric(
            label: 'CPU',
            value: normalizedProgress(node.cpuUsage) == null
                ? '—'
                : '${(normalizedProgress(node.cpuUsage)! * 100).toStringAsFixed(1)}%',
            description: '实时使用率',
            progress: node.cpuUsage,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: InventoryMetric(
            label: '内存',
            value: node.memoryUsedBytes == null || node.memoryUsedBytes! < 0
                ? '—'
                : formatBytes(node.memoryUsedBytes!),
            description:
                node.memoryTotalBytes == null || node.memoryTotalBytes! <= 0
                ? '总容量未知'
                : '共 ${formatMemoryCapacity(node.memoryTotalBytes!)}',
            progress: memoryFraction(
              node.memoryUsedBytes,
              node.memoryTotalBytes,
            ),
            secondary: true,
          ),
        ),
        if (MediaQuery.sizeOf(context).width >= 840) ...[
          const SizedBox(width: 12),
          Expanded(
            child: InventoryMetric(
              label: '根分区',
              value: node.rootBytes == null || (node.rootCapacity ?? 0) <= 0
                  ? '—'
                  : formatBytes(node.rootBytes!),
              description: (node.rootCapacity ?? 0) <= 0
                  ? '—'
                  : '共 ${formatBytes(node.rootCapacity!)}',
              progress: memoryFraction(node.rootBytes, node.rootCapacity),
            ),
          ),
        ],
      ],
    ),
  );
}

String _formatDuration(Duration? duration) {
  if (duration == null) return '—';
  final days = duration.inDays;
  final hours = duration.inHours.remainder(24);
  if (days > 0) return '$days 天 $hours 小时';
  final minutes = duration.inMinutes.remainder(60);
  return '$hours 小时 $minutes 分钟';
}

class _NodeActionSpinner extends StatelessWidget {
  const _NodeActionSpinner();

  @override
  Widget build(BuildContext context) {
    return const SizedBox.square(
      dimension: 18,
      child: CircularProgressIndicator(strokeWidth: 2),
    );
  }
}

Future<void> showNodeNameConfirmation(
  BuildContext context, {
  required NodeViewModel node,
  required NodePowerAction action,
  required UiAction onConfirmed,
}) async {
  final confirmed = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => NodeNameConfirmationDialog(
      nodeName: node.name,
      connectionName: node.connectionName,
      action: action,
    ),
  );
  if (confirmed == true) await onConfirmed();
}

class NodeNameConfirmationDialog extends StatefulWidget {
  const NodeNameConfirmationDialog({
    super.key,
    required this.nodeName,
    this.connectionName = '',
    required this.action,
  });

  final String nodeName;
  final String connectionName;
  final NodePowerAction action;

  @override
  State<NodeNameConfirmationDialog> createState() =>
      _NodeNameConfirmationDialogState();
}

class _NodeNameConfirmationDialogState
    extends State<NodeNameConfirmationDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController()..addListener(_onChanged);
  }

  void _onChanged() => setState(() {});

  @override
  void dispose() {
    _controller
      ..removeListener(_onChanged)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isShutdown = widget.action == NodePowerAction.shutdown;
    final label = isShutdown ? '关闭节点' : '重启节点';
    final matches = _controller.text == widget.nodeName;
    final colors = Theme.of(context).colorScheme;

    return AlertDialog(
      scrollable: true,
      icon: PveIcon(PveIconName.power, color: colors.error),
      title: Text(tr('$label？')),
      content: SizedBox(
        width: 420,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              tr(
                '所属主机：${widget.connectionName.isEmpty ? '未知主机' : widget.connectionName} · 节点：${widget.nodeName}。将先正常关闭节点上的虚拟机和容器，全部确认停止后再${isShutdown ? '关闭' : '重启'}物理机。'
                '任一来宾关闭失败将中止操作，不会自动强制停止。',
              ),
            ),
            const SizedBox(height: 16),
            Text(tr('输入节点名 ${widget.nodeName} 以确认：')),
            const SizedBox(height: 8),
            TextField(
              key: const ValueKey('node-name-confirmation-field'),
              controller: _controller,
              autofocus: true,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(labelText: tr('节点名')),
              onSubmitted: matches ? (_) => Navigator.pop(context, true) : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(tr('取消')),
        ),
        FilledButton.icon(
          key: const ValueKey('confirm-node-power-action'),
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
          ),
          onPressed: matches ? () => Navigator.pop(context, true) : null,
          icon: PveIcon(
            isShutdown ? PveIconName.power : PveIconName.rotateCw,
            size: 17,
          ),
          label: Text(tr(label)),
        ),
      ],
    );
  }
}

class _WakePanel extends StatefulWidget {
  const _WakePanel({super.key, required this.id, required this.offline});
  final String id;
  final bool offline;
  @override
  State<_WakePanel> createState() => _WakePanelState();
}

class _WakePanelState extends State<_WakePanel> {
  String? mac;
  bool sending = false;
  @override
  void initState() {
    super.initState();
    WakeOnLan.read(widget.id)
        .then((v) {
          if (mounted) setState(() => mac = v);
        })
        .catchError((Object _) {});
  }

  void message(String s) {
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(tr(s))));
    }
  }

  Future<void> edit() async {
    final id = widget.id;
    var value = mac ?? '';
    final form = GlobalKey<FormState>();
    final next = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(tr('编辑 MAC 地址')),
        content: Form(
          key: form,
          child: TextFormField(
            initialValue: value,
            decoration: const InputDecoration(hintText: '02:00:5E:10:20:30'),
            onChanged: (v) => value = v.trim(),
            validator: (v) => WakeOnLan.valid(value) ? null : '请输入有效 MAC 地址',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(tr('取消')),
          ),
          FilledButton(
            onPressed: () {
              if (form.currentState!.validate()) Navigator.pop(ctx, value);
            },
            child: Text(tr('保存')),
          ),
        ],
      ),
    );
    if (next == null || !mounted) return;
    try {
      await WakeOnLan.save(id, next);
      if (mounted) {
        setState(() => mac = next.toUpperCase().replaceAll('-', ':'));
      }
    } on Object {
      message('无法保存 MAC 地址，请检查本地存储');
    }
  }

  Future<void> wake() async {
    if (sending || mac == null) return;
    setState(() => sending = true);
    try {
      await WakeOnLan.send(mac!);
      message('唤醒包已发送，请稍后刷新节点状态');
    } on Object {
      message('发送失败，请检查网络权限及局域网广播设置');
    } finally {
      if (mounted) setState(() => sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.offline) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: edit,
          icon: const Icon(Icons.bolt_outlined, size: 16),
          label: Text(tr('设置网络唤醒 (WOL)')),
        ),
      );
    }
    return InventorySurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            tr('网络唤醒 (WOL)'),
            style: inventoryText(16, weight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Text(tr('请连接同一局域网或支持广播的 VPN，并确认主机已开启网络唤醒。')),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: PveTheme.fieldFill,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      tr('宿主机网卡 MAC'),
                      style: inventoryText(11, color: PveTheme.secondaryText),
                    ),
                    Text(tr(mac ?? '尚未设置')),
                  ],
                ),
                TextButton(onPressed: edit, child: Text(tr('编辑'))),
              ],
            ),
          ),
          const SizedBox(height: 12),
          DeskButton.submit(
            '唤醒开机 (WOL)',
            Icons.bolt_outlined,
            sending || mac == null ? null : wake,
          ),
          const SizedBox(height: 10),
          Text(
            tr('发送后不会自动登录，主机启动后请刷新连接。'),
            style: inventoryText(11, color: PveTheme.secondaryText),
          ),
        ],
      ),
    );
  }
}
